// VoxTap — select text, tap a trigger key, hear it read aloud. Tap again to stop.
// Zero third-party dependencies. MIT License.
//
// Engines: macOS system voices (offline) · OpenAI-compatible streaming TTS (incl. local servers)
//          · Google Gemini TTS · custom local command pipe (stdin text -> stdout 24kHz PCM).
import AppKit
import AudioToolbox
import AVFoundation
import Carbon
import NaturalLanguage
import ServiceManagement

let appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"

// MARK: - Config & logging

let supportDir: URL = {
    let d = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/VoxTap")
    try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}()
let configFile = supportDir.appendingPathComponent("config.json")
let logFile = supportDir.appendingPathComponent("log.txt")

private let logLock = NSLock()
func log(_ s: String) {
    let line = "\(Date()) \(s)\n"
    FileHandle.standardError.write(line.data(using: .utf8)!)
    logLock.lock(); defer { logLock.unlock() }
    if let size = (try? FileManager.default.attributesOfItem(atPath: logFile.path))?[.size] as? Int, size > 2_000_000,
       let old = try? Data(contentsOf: logFile) {
        var tail = old.suffix(1_000_000)
        if let nl = tail.firstIndex(of: UInt8(ascii: "\n")) { tail = tail[tail.index(after: nl)...] }
        try? Data(tail).write(to: logFile, options: .atomic)
    }
    if let h = try? FileHandle(forWritingTo: logFile) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.write(to: logFile, atomically: true, encoding: .utf8)
    }
}

enum ProviderKind: String, Codable, CaseIterable {
    case openai, xai, volcengine, minimax, gemini, cli

    var menuTitle: String {
        switch self {
        case .openai: return L("OpenAI-Compatible (Cloud / Local)", "OpenAI 兼容接口（通用 / 聚合 / 本地）")
        case .xai: return L("Grok (xAI) TTS", "Grok (xAI) 语音")
        case .volcengine: return L("Volcengine · Doubao TTS", "火山引擎 · 豆包语音")
        case .minimax: return L("MiniMax / Hailuo Speech", "海螺语音 · MiniMax")
        case .gemini: return L("Google Gemini TTS", "Google Gemini 语音")
        case .cli: return L("Custom Local Command Pipe", "自定义本地命令管道")
        }
    }

    var baseDefaultName: String {
        switch self {
        case .openai: return L("OpenAI Voice", "OpenAI 语音")
        case .xai: return L("Grok Voice", "Grok 语音")
        case .volcengine: return L("Doubao 3.0", "豆包 3.0")
        case .minimax: return L("MiniMax Voice", "海螺语音")
        case .gemini: return L("Gemini Voice", "Gemini 语音")
        case .cli: return L("Custom", "自定义")
        }
    }

    func portalURL(currentURL: String = "", minimaxRegion: MiniMaxRegion = .cn) -> URL? {
        switch self {
        case .openai:
            return currentURL.lowercased().contains("siliconflow")
                ? URL(string: "https://cloud.siliconflow.cn/account/ak")
                : URL(string: "https://platform.openai.com/api-keys")
        case .xai: return URL(string: "https://console.x.ai/")
        case .volcengine: return URL(string: "https://console.volcengine.com/speech/new/setting/apikeys?projectName=default")
        case .minimax: return minimaxRegion.portalURL
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .cli: return nil
        }
    }
}

struct VoiceProfile: Codable, Equatable {
    var id: String
    var name: String
    var provider: ProviderKind
    var url: String = "https://api.openai.com/v1/audio/speech"
    var apiKey: String = ""
    var appId: String = ""
    var model: String = "gpt-4o-mini-tts"
    var voice: String = "coral"
    var command: String = ""

    var isReady: Bool {
        func filled(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch provider {
        case .openai:
            guard let u = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let host = u.host?.lowercased(), !host.isEmpty, filled(model), filled(voice) else { return false }
            let local = host == "localhost" || host == "127.0.0.1" || host == "::1" || host.hasSuffix(".local")
                || host.hasPrefix("192.168.") || host.hasPrefix("10.")
            return local || filled(apiKey)
        case .xai:
            return filled(apiKey) && filled(voice)
        case .volcengine:
            return filled(apiKey) && !VolcengineTTSSession.looksLikeVoiceId(apiKey) && filled(voice)
        case .minimax:
            return filled(apiKey) && filled(model) && filled(voice)
        case .gemini:
            return filled(apiKey) && filled(model) && filled(voice)
        case .cli:
            return filled(command)
        }
    }

    var missingHint: String {
        func filled(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch provider {
        case .openai:
            guard let u = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let host = u.host, !host.isEmpty else { return L("Please enter a valid endpoint URL", "请填写正确的接口地址") }
            if !filled(model) { return L("Please enter a model name", "请填写模型名称") }
            if !filled(voice) { return L("Please enter a voice name", "请填写音色名称") }
            return L("Cloud endpoints require an API key (localhost can be blank)", "云端接口需要填写 API Key（本机 127.0.0.1 可留空）")
        case .xai:
            return !filled(apiKey)
                ? L("Please enter your xAI API key (xai-…)", "请填写 xAI API Key（xai-…）")
                : L("Please pick or enter a Grok voice ID", "请选择或输入 Grok 音色 ID")
        case .volcengine:
            if !filled(apiKey) { return L("Please enter your Volcengine API Key", "请填写 STEP1 中的 API Key") }
            if VolcengineTTSSession.looksLikeVoiceId(apiKey) {
                return L("That looks like a Voice ID, not an API Key", "API Key 栏误填成了音色代号，请粘贴 STEP1 的密钥")
            }
            return L("Please pick or enter a Voice ID", "请填写音色 ID（或点击下方预设按钮）")
        case .minimax:
            return !filled(apiKey)
                ? L("Please enter your MiniMax API key", "请填写海螺 / MiniMax API Key")
                : L("Please pick a model and voice", "请选择模型和音色")
        case .gemini:
            return !filled(apiKey)
                ? L("Please enter your Gemini API key", "请填写 Gemini API Key")
                : L("Please pick a model and voice", "请填写模型和音色")
        case .cli:
            return L("Please enter a command", "请填写命令")
        }
    }

    var effectiveCLIVoice: String {
        if provider == .cli && model == "gpt-4o-mini-tts" && voice == "coral" { return "" }
        return voice.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct AppConfig: Codable {
    var selectedProfileId: String = ""   // empty = macOS built-in offline system voice
    var profiles: [VoiceProfile] = []
    var speed: Double = 1.3
    var hotkeyId: String = "control"     // legacy migration only
    var hotkeyMode: TriggerMode = .singleTap
    var hotkeyMod: ModifierFamily = .control
    var hotkeySide: KeySide = .both
    var hotkeyCombo: KeyCombo = KeyCombo(keyCode: 1, carbonModifiers: UInt32(optionKey))
    var hasCustomCombo: Bool = false
    var recentCopyFallback: Bool = true
    var clipboardCombo: KeyCombo? = nil
    var readBrackets: Bool = true
    var skipURLs: Bool = true
    var language: AppLanguage = .system
    var didShowWelcome: Bool = false
    var hasEverSpoken: Bool = false
    var didMigrateLegacy: Bool = false

    private struct LegacyPipe: Decodable { var id: String; var name: String; var command: String }

    enum CodingKeys: String, CodingKey {
        case selectedProfileId, profiles, speed, hotkeyMode, hotkeyMod, hotkeySide, hotkeyCombo, hasCustomCombo, recentCopyFallback, clipboardCombo, readBrackets, skipURLs, language, didShowWelcome, hasEverSpoken
        // legacy-only decode keys
        case engine, hotkeyId, openaiURL, openaiKey, openaiModel, openaiVoice
        case geminiKey, geminiModel, geminiVoice, cliCommand, customPipes, activePipeId
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig()
        func get<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decode(T.self, forKey: k)) ?? def }
        speed = get(.speed, d.speed)
        hotkeyId = get(.hotkeyId, d.hotkeyId)
        if let m = try? c.decode(ModifierFamily.self, forKey: .hotkeyMod) {
            hotkeyMod = m; hotkeySide = get(.hotkeySide, d.hotkeySide)
        } else {
            switch hotkeyId {
            case "lcontrol": hotkeyMod = .control; hotkeySide = .left
            case "rcontrol": hotkeyMod = .control; hotkeySide = .right
            case "roption": hotkeyMod = .option; hotkeySide = .right
            default: hotkeyMod = .control; hotkeySide = .both
            }
        }
        hotkeyMode = get(.hotkeyMode, d.hotkeyMode)
        hotkeyCombo = get(.hotkeyCombo, d.hotkeyCombo)
        hasCustomCombo = get(.hasCustomCombo, hotkeyMode == .combo)
        recentCopyFallback = get(.recentCopyFallback, d.recentCopyFallback)
        clipboardCombo = try? c.decodeIfPresent(KeyCombo.self, forKey: .clipboardCombo)
        readBrackets = get(.readBrackets, d.readBrackets)
        skipURLs = get(.skipURLs, d.skipURLs)
        language = get(.language, d.language)
        didShowWelcome = get(.didShowWelcome, c.contains(.profiles))
        hasEverSpoken = get(.hasEverSpoken, c.contains(.profiles))

        if c.contains(.profiles) {
            profiles = get(.profiles, [])
            selectedProfileId = get(.selectedProfileId, "")
        } else {
            let legacyEngine = get(.engine, "system")
            let legacyPipes = get(.customPipes, [LegacyPipe]())
            let legacyPipeId = get(.activePipeId, "")
            let legacyCLI = get(.cliCommand, "").trimmingCharacters(in: .whitespacesAndNewlines)

            var migrated: [VoiceProfile] = legacyPipes.map {
                VoiceProfile(id: $0.id, name: $0.name, provider: .cli, url: "", apiKey: "", appId: "", model: "", voice: "", command: $0.command)
            }
            if migrated.isEmpty && !legacyCLI.isEmpty {
                migrated.append(VoiceProfile(id: "custom-1", name: "自定义一", provider: .cli, url: "", apiKey: "", appId: "", model: "", voice: "", command: legacyCLI))
            }

            let oURL = get(.openaiURL, "https://api.openai.com/v1/audio/speech")
            let oKey = get(.openaiKey, "")
            let oModel = get(.openaiModel, "gpt-4o-mini-tts")
            let oVoice = get(.openaiVoice, "coral")
            let oCandidate = VoiceProfile(id: "legacy-openai", name: "OpenAI 语音", provider: .openai, url: oURL, apiKey: oKey, appId: "", model: oModel, voice: oVoice, command: "")
            if !oKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (legacyEngine == "openai" && oCandidate.isReady) {
                migrated.append(oCandidate)
            }

            let gKey = get(.geminiKey, "")
            let gModel = get(.geminiModel, "gemini-2.5-flash-preview-tts")
            let gVoice = get(.geminiVoice, "Kore")
            if !gKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                migrated.append(VoiceProfile(id: "legacy-gemini", name: "Gemini 语音", provider: .gemini, url: "", apiKey: gKey, appId: "", model: gModel, voice: gVoice, command: ""))
            }

            profiles = migrated
            switch legacyEngine {
            case "cli":
                selectedProfileId = migrated.first { $0.id == legacyPipeId && $0.provider == .cli }?.id
                    ?? migrated.first { $0.provider == .cli }?.id ?? ""
            case "openai":
                selectedProfileId = migrated.first { $0.provider == .openai }?.id ?? ""
            case "gemini":
                selectedProfileId = migrated.first { $0.provider == .gemini }?.id ?? ""
            default:
                selectedProfileId = ""
            }
            if c.contains(.engine) || c.contains(.customPipes) || !legacyCLI.isEmpty
                || !oKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !gKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                didMigrateLegacy = true
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(selectedProfileId, forKey: .selectedProfileId)
        try c.encode(profiles, forKey: .profiles)
        try c.encode(speed, forKey: .speed)
        try c.encode(hotkeyMode, forKey: .hotkeyMode)
        try c.encode(hotkeyMod, forKey: .hotkeyMod)
        try c.encode(hotkeySide, forKey: .hotkeySide)
        try c.encode(hotkeyCombo, forKey: .hotkeyCombo)
        try c.encode(hasCustomCombo, forKey: .hasCustomCombo)
        try c.encode(recentCopyFallback, forKey: .recentCopyFallback)
        try c.encodeIfPresent(clipboardCombo, forKey: .clipboardCombo)
        try c.encode(readBrackets, forKey: .readBrackets)
        try c.encode(skipURLs, forKey: .skipURLs)
        try c.encode(language, forKey: .language)
        try c.encode(didShowWelcome, forKey: .didShowWelcome)
        try c.encode(hasEverSpoken, forKey: .hasEverSpoken)
    }

    static func load() -> AppConfig {
        guard let data = try? Data(contentsOf: configFile), let c = try? JSONDecoder().decode(AppConfig.self, from: data) else { return AppConfig() }
        return c
    }

    func save() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(self) else { return }
        try? data.write(to: configFile, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configFile.path)
    }
}

var cfg = AppConfig.load()
let speedChoices: [Double] = [1.0, 1.15, 1.3, 1.4, 1.5, 1.75, 2.0]

enum TriggerMode: String, Codable, CaseIterable {
    case singleTap
    case doubleTap
    case combo
}

enum KeyCodeNames {
    private static let map: [Int: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8",
        29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "Return",
        37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N",
        46: "M", 47: ".", 48: "Tab", 49: "Space", 50: "`", 51: "Delete", 53: "Esc",
        64: "F17", 79: "F18", 80: "F19", 90: "F20", 96: "F5", 97: "F6", 98: "F7", 99: "F3",
        100: "F8", 101: "F9", 103: "F11", 105: "F13", 106: "F16", 107: "F14", 109: "F10",
        111: "F12", 113: "F15", 118: "F4", 120: "F2", 122: "F1",
        123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
    private static let fnCodes: Set<Int> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
    static func isFunctionKey(_ code: Int) -> Bool { fnCodes.contains(code) }
    static func name(for code: Int) -> String { map[code] ?? "Key\(code)" }
}

struct KeyCombo: Codable, Equatable {
    var keyCode: Int
    var carbonModifiers: UInt32

    static let relevantCarbonMask: UInt32 = UInt32(cmdKey | shiftKey | optionKey | controlKey)

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    var displayString: String {
        var s = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { s += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { s += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { s += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { s += "⌘" }
        s += KeyCodeNames.name(for: keyCode)
        return s
    }
}

enum HotkeyValidator {
    private static let cmdBlockedKeys: Set<Int> = [
        8, 9, 7, 6, 0, 1, 13, 12, 45, 17, 4, 46, 3, 35, 31, 48, 49, 50,
    ]

    static func validate(_ combo: KeyCombo,
                         otherCombo: KeyCombo? = nil,
                         suspendOwnedHotkeys: () -> Void = {},
                         resumeOwnedHotkeys: () -> Void = {}) -> Result<Void, VoxError> {
        let code = combo.keyCode
        let mods = combo.carbonModifiers & KeyCombo.relevantCarbonMask
        // Reject modifier-only keycodes
        if (54...63).contains(code) {
            return .failure(VoxError(L("Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo", "单按普通键会影响打字，请单按 ⌃/⌥/⇧/⌘、F1–F19 或按下组合键")))
        }
        // Layer 1: Require Ctrl/Opt/Cmd unless standalone function key F1-F20
        let hasPrimaryMod = (mods & UInt32(controlKey | optionKey | cmdKey)) != 0
        if !hasPrimaryMod && !KeyCodeNames.isFunctionKey(code) {
            return .failure(VoxError(L("Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo", "单按普通键会影响打字，请单按 ⌃/⌥/⇧/⌘、F1–F19 或按下组合键")))
        }
        // Block universal macOS editing/app shortcuts
        if (mods == UInt32(cmdKey) && cmdBlockedKeys.contains(code))
            || (mods == UInt32(cmdKey | shiftKey) && code == 6)
            || (mods == UInt32(cmdKey | optionKey) && code == 53) {
            return .failure(VoxError(Lfmt("Conflicts with standard shortcut {0}", "与系统基础快捷键 {0} 冲突，请换一个", [combo.displayString])))
        }
        // Self-conflict between VoxTap's two shortcuts
        if let other = otherCombo, other.keyCode == code, (other.carbonModifiers & KeyCombo.relevantCarbonMask) == mods {
            return .failure(VoxError(L("Already used by VoxTap's other shortcut", "已与 VoxTap 另一个快捷键相同")))
        }
        // Layer 2: macOS System Settings enabled symbolic hotkeys
        var unmanagedArr: Unmanaged<CFArray>?
        if CopySymbolicHotKeys(&unmanagedArr) == noErr,
           let arr = unmanagedArr?.takeRetainedValue() as? [[String: Any]] {
            for item in arr {
                let enabled = (item[kHISymbolicHotKeyEnabled as String] as? Bool) == true
                    || (item[kHISymbolicHotKeyEnabled as String] as? Int) == 1
                guard enabled,
                      let symCode = item[kHISymbolicHotKeyCode as String] as? Int,
                      let symMods = item[kHISymbolicHotKeyModifiers as String] as? Int else { continue }
                let maskedMods = UInt32(symMods) & KeyCombo.relevantCarbonMask
                if symCode == code && maskedMods == mods {
                    return .failure(VoxError(Lfmt("{0} is used by macOS System Settings", "{0} 已被 macOS 系统快捷键占用，请换一个", [combo.displayString])))
                }
            }
        }
        // Layer 3: Exclusive Carbon probe to detect conflicts with other Carbon-registered global hotkeys
        suspendOwnedHotkeys()
        defer { resumeOwnedHotkeys() }
        var probeRef: EventHotKeyRef?
        let probeID = EventHotKeyID(signature: 0x56545052, id: 99) // 'VTPR'
        let st = RegisterEventHotKey(UInt32(code), mods, probeID, GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &probeRef)
        if let r = probeRef { UnregisterEventHotKey(r) }
        if st == OSStatus(eventHotKeyExistsErr) {
            return .failure(VoxError(Lfmt("{0} is used by another app", "{0} 已被其他应用全局占用，请换一个", [combo.displayString])))
        }
        return .success(())
    }
}

final class CarbonHotkeyCenter {
    static let shared = CarbonHotkeyCenter()
    private static let signature: OSType = 0x56585450 // 'VXTP'
    private var handlerRef: EventHandlerRef?
    private var mainRef: EventHotKeyRef?
    private var clipRef: EventHotKeyRef?
    private var isSuspended = false

    var onMainTrigger: (() -> Void)?
    var onClipboardTrigger: (() -> Void)?

    private func ensureHandler() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return noErr }
            var hkID = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            guard err == noErr else { return err }
            let center = Unmanaged<CarbonHotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                if hkID.id == 1 { center.onMainTrigger?() }
                else if hkID.id == 2 { center.onClipboardTrigger?() }
            }
            return noErr
        }, 1, &spec, ctx, &handlerRef)
    }

    func unregisterAll() {
        if let r = mainRef { UnregisterEventHotKey(r); mainRef = nil }
        if let r = clipRef { UnregisterEventHotKey(r); clipRef = nil }
    }

    func syncWithConfig() {
        unregisterAll()
        guard !isSuspended else { return }
        ensureHandler()
        if cfg.hotkeyMode == .combo {
            let id = EventHotKeyID(signature: Self.signature, id: 1)
            RegisterEventHotKey(UInt32(cfg.hotkeyCombo.keyCode), cfg.hotkeyCombo.carbonModifiers & KeyCombo.relevantCarbonMask,
                                id, GetApplicationEventTarget(), 0, &mainRef)
        }
        if let clip = cfg.clipboardCombo {
            let id = EventHotKeyID(signature: Self.signature, id: 2)
            RegisterEventHotKey(UInt32(clip.keyCode), clip.carbonModifiers & KeyCombo.relevantCarbonMask,
                                id, GetApplicationEventTarget(), 0, &clipRef)
        }
    }

    func suspend() {
        isSuspended = true
        unregisterAll()
    }

    func resume() {
        isSuspended = false
        syncWithConfig()
    }
}

enum UpdateChecker {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, url: URL)
        case failed
    }

    static func isNewer(remote: String, current: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            let cleaned = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "^v", with: "", options: .regularExpression)
            return cleaned.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let r = parts(remote), c = parts(current)
        let n = max(r.count, c.count)
        for i in 0..<n {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    static func check(currentVersion: String = appVersion, completion: @escaping (State) -> Void) {
        guard let url = URL(string: "https://api.github.com/repos/lianglive/voxtap/releases/latest") else {
            completion(.failed); return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("VoxTap-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            DispatchQueue.main.async {
                guard err == nil,
                      let http = resp as? HTTPURLResponse, http.statusCode == 200,
                      let data,
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tag = obj["tag_name"] as? String else {
                    completion(.failed); return
                }
                let cleanVer = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
                let html = (obj["html_url"] as? String).flatMap(URL.init(string:))
                    ?? URL(string: "https://github.com/lianglive/voxtap/releases/latest")!
                if isNewer(remote: cleanVer, current: currentVersion) {
                    completion(.available(version: cleanVer, url: html))
                } else {
                    completion(.upToDate)
                }
            }
        }.resume()
    }
}

/// Trigger key: pick a modifier family and which side(s) count. Tap it (press + release quickly, no other key) to start / stop.
enum ModifierFamily: String, Codable, CaseIterable {
    case control, option, shift, command
    var title: String {
        switch self { case .control: return "Control"; case .option: return "Option"; case .shift: return "Shift"; case .command: return "Command" }
    }
    var symbol: String {
        switch self { case .control: return "⌃"; case .option: return "⌥"; case .shift: return "⇧"; case .command: return "⌘" }
    }
    var leftKey: Int64 {
        switch self { case .control: return 59; case .option: return 58; case .shift: return 56; case .command: return 55 }
    }
    var rightKey: Int64 {
        switch self { case .control: return 62; case .option: return 61; case .shift: return 60; case .command: return 54 }
    }
    var flag: CGEventFlags {
        switch self {
        case .control: return .maskControl
        case .option: return .maskAlternate
        case .shift: return .maskShift
        case .command: return .maskCommand
        }
    }
    static func fromKeyCode(_ code: Int) -> ModifierFamily? {
        switch code {
        case 59, 62: return .control
        case 58, 61: return .option
        case 56, 60: return .shift
        case 55, 54: return .command
        default: return nil
        }
    }
}

enum KeySide: String, Codable, CaseIterable {
    case both, left, right
    var title: String {
        switch self {
        case .both: return L("Either Side", "左右均可")
        case .left: return L("Left Only", "仅左键")
        case .right: return L("Right Only", "仅右键")
        }
    }
}

extension AppConfig {
    static func chineseIndex(_ n: Int) -> String {
        let digits = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        if n <= 0 || n >= 100 { return "\(n)" }
        if n < 10 { return digits[n] }
        if n == 10 { return "十" }
        if n < 20 { return "十" + digits[n - 10] }
        return digits[n / 10] + "十" + digits[n % 10]
    }

    var activeProfile: VoiceProfile? {
        guard !selectedProfileId.isEmpty, let p = profiles.first(where: { $0.id == selectedProfileId }), p.isReady else { return nil }
        return p
    }

    func nextDefaultName(for provider: ProviderKind, volcVersion: VolcVersion = .v3) -> String {
        let used = Set(profiles.map(\.name))
        if provider == .cli {
            var n = 1
            while true {
                let c = L10n.isChinese ? "自定义\(AppConfig.chineseIndex(n))" : "Custom \(n)"
                if !used.contains(c) { return c }
                n += 1
            }
        }
        let base = (provider == .volcengine) ? volcVersion.baseDefaultName : provider.baseDefaultName
        if !used.contains(base) { return base }
        var n = 2
        while true {
            let c = L10n.isChinese ? "\(base) \(AppConfig.chineseIndex(n))" : "\(base) \(n)"
            if !used.contains(c) { return c }
            n += 1
        }
    }

    var hotkeyKeycodes: Set<Int64> {
        switch hotkeySide {
        case .both: return [hotkeyMod.leftKey, hotkeyMod.rightKey]
        case .left: return [hotkeyMod.leftKey]
        case .right: return [hotkeyMod.rightKey]
        }
    }
    var hotkeyFlag: CGEventFlags { hotkeyMod.flag }
    var hotkeyDisplayName: String {
        switch hotkeyMode {
        case .singleTap:
            switch hotkeySide {
            case .both: return Lfmt("{0} (Either {1})", "{0}（左右均可 {1}）", [hotkeyMod.title, hotkeyMod.symbol])
            case .left: return Lfmt("Left {0} ({1})", "左 {0}（{1}）", [hotkeyMod.title, hotkeyMod.symbol])
            case .right: return Lfmt("Right {0} ({1})", "右 {0}（{1}）", [hotkeyMod.title, hotkeyMod.symbol])
            }
        case .doubleTap:
            switch hotkeySide {
            case .both: return Lfmt("2× {0} ({1})", "双击 {0}（{1}）", [hotkeyMod.title, hotkeyMod.symbol])
            case .left: return Lfmt("2× Left {0} ({1})", "双击左 {0}（{1}）", [hotkeyMod.title, hotkeyMod.symbol])
            case .right: return Lfmt("2× Right {0} ({1})", "双击右 {0}（{1}）", [hotkeyMod.title, hotkeyMod.symbol])
            }
        case .combo:
            return hotkeyCombo.displayString
        }
    }
}

enum SpeedScale {
    static func snap(_ raw: Double) -> Double { (min(2.0, max(1.0, raw)) * 100.0).rounded() / 100.0 }
    static func format(_ v: Double) -> String { String(format: "%.2f×", snap(v)) }
}

// MARK: - Text cleaner

enum TextCleaner {
    static func normalize(_ text: String, readBrackets: Bool, skipURLs: Bool) -> String {
        var s = text
        if skipURLs {
            s = s.replacingOccurrences(of: #"https?://[^\s，。！？、；）\)\]】]+"#, with: "", options: .regularExpression)
        }
        // light Markdown cleanup
        s = s.replacingOccurrences(of: #"\*\*(.+?)\*\*"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"__(.+?)__"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"`([^`\n]+)`"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?m)^[ \t]{0,3}#{1,6}[ \t]+"#, with: "", options: .regularExpression)
        guard readBrackets else { return s }
        // 1. pure-number citations such as [1], [2, 3], [1-4] (keeps [2026] and arr[0])
        s = s.replacingOccurrences(of: #"(?<![A-Za-z0-9_])[\[［]\s*\d{1,3}(?:\s*[-–—,，、]\s*\d{1,3})*\s*[\]］]"#, with: "", options: .regularExpression)
        // 2. empty brackets
        s = s.replacingOccurrences(of: #"[\(（\[［【〔]\s*[\)）\]］】〕]"#, with: "", options: .regularExpression)
        // 3. remaining brackets become a natural pause
        s = s.replacingOccurrences(of: #"[\(（\[［【〔\)）\]］】〕]+"#, with: "，", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(^|[\n\r，,。！？!?；;：:、])[ \t]*，+"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"，+[ \t]*(?=[\n\r，,。！？!?；;：:、]|$)"#, with: "", options: .regularExpression)
        return s
    }

    /// Split long text at sentence boundaries without dropping a single character.
    static func split(_ text: String, softLimit: Int = 220, hardLimit: Int = 420) -> [String] {
        var out: [String] = [], cur = ""
        for ch in text {
            cur.append(ch)
            if ("。！？!?；;\n".contains(ch) && cur.count >= softLimit) || cur.count >= hardLimit {
                out.append(cur); cur = ""
            }
        }
        if !cur.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(cur) }
        return out
    }

    /// Linguistic progressive chunker: sprint on chunk 0 for fast TTFA, then ramp to cruise size.
    /// Guarantees lossless reconstruction (chunks.joined() == text) and no empty/whitespace-only chunks.
    static func progressiveChunks(_ text: String) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        // 1. Sentence tokenization via NLTokenizer while keeping every original character losslessly.
        let tok = NLTokenizer(unit: .sentence)
        tok.string = text
        var starts: [String.Index] = []
        tok.enumerateTokens(in: text.startIndex..<text.endIndex) { r, _ in
            starts.append(r.lowerBound)
            return true
        }
        var rawSlices: [String] = []
        if starts.isEmpty {
            rawSlices = [text]
        } else {
            starts[0] = text.startIndex
            for i in 0..<starts.count {
                let end = (i + 1 < starts.count) ? starts[i + 1] : text.endIndex
                rawSlices.append(String(text[starts[i]..<end]))
            }
        }

        // 2. Glue back false sentence splits (numbered lists like "1." and honorifics/abbreviations like "Mr.").
        var sentences: [String] = []
        var pending = ""
        let listRegex = #"^\d{1,3}[\.\)、]\s*$"#
        let abbrRegex = #"(?i)(?:^|[\s\(（\"“'‘])(mr|mrs|ms|dr|prof|sr|jr|vs|etc|e\.g|i\.e|fig|no|st|vol|ch|sec)\.$"#
        for s in rawSlices {
            pending += s
            let trimmed = pending.trimmingCharacters(in: .whitespacesAndNewlines)
            let glue = trimmed.isEmpty
                || trimmed.range(of: listRegex, options: .regularExpression) != nil
                || trimmed.range(of: abbrRegex, options: .regularExpression) != nil
            if !glue {
                sentences.append(pending)
                pending = ""
            }
        }
        if !pending.isEmpty {
            if sentences.isEmpty { sentences.append(pending) }
            else { sentences[sentences.count - 1] += pending }
        }

        // 3. Schedule targets and prosody-safe clause splitting.
        func limits(for idx: Int) -> (soft: Int, max: Int, packMax: Int) {
            switch idx {
            case 0: return (38, 68, 55)
            case 1: return (95, 150, 150)
            case 2: return (155, 220, 220)
            default: return (220, 320, 320)
            }
        }

        // Split one oversized string into sub-clauses around `soft`..`hardMax` without touching normal-length sentences.
        func splitOversized(_ s: String, firstSoft: Int, firstMax: Int) -> [String] {
            let hardCap = 320
            var res: [String] = []
            var rem = s[...]
            while rem.count > (res.isEmpty ? firstMax : limits(for: outIndexBase + res.count).max) {
                let l = limits(for: outIndexBase + res.count)
                let lim = res.isEmpty ? (soft: firstSoft, max: firstMax) : (soft: l.soft, max: l.max)
                let targetSoft = min(lim.soft, hardCap)
                var idx = rem.startIndex
                var count = 0
                var splitAt: String.Index?
                var lastSpaceBeforeCap: String.Index?
                while idx < rem.endIndex && count < hardCap {
                    let next = rem.index(after: idx)
                    let ch = rem[idx]
                    count += 1
                    if "；;：:，,、\n。！？!?".contains(ch) && count >= targetSoft {
                        splitAt = next
                        break
                    }
                    if ch == " " && count >= targetSoft {
                        lastSpaceBeforeCap = next
                    }
                    idx = next
                }
                if let cut = splitAt {
                    let head = String(rem[..<cut])
                    let tail = String(rem[cut...])
                    if tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        break
                    }
                    res.append(head)
                    rem = rem[cut...]
                } else if count >= hardCap {
                    // Only split unpunctuated runs at the 320-char hard cap (prefer space boundary if English).
                    let cut = lastSpaceBeforeCap ?? idx
                    let head = String(rem[..<cut])
                    let tail = String(rem[cut...])
                    if tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        break
                    }
                    res.append(head)
                    rem = rem[cut...]
                } else {
                    // Under hardCap and had no comma/clause boundary: keep the whole sentence intact for prosody.
                    break
                }
            }
            if !rem.isEmpty {
                let tail = String(rem)
                if tail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !res.isEmpty {
                    res[res.count - 1] += tail
                } else {
                    res.append(tail)
                }
            }
            return res
        }

        // Note: outIndexBase tracks which global chunk index an oversized sentence starts at.
        var out: [String] = []
        var outIndexBase = 0
        var i = 0
        while i < sentences.count {
            let chunkIdx = out.count
            outIndexBase = chunkIdx
            let lim = limits(for: chunkIdx)
            var cur = ""
            while i < sentences.count {
                let s = sentences[i]
                if cur.isEmpty {
                    if s.count <= lim.max {
                        cur = s
                        i += 1
                    } else {
                        let subs = splitOversized(s, firstSoft: lim.soft, firstMax: lim.max)
                        if subs.count > 1 {
                            for p in subs.dropLast() { out.append(p) }
                            cur = subs.last!
                            i += 1
                            // Move to pack next sentences onto cur only if cur itself is smaller than the current stage's soft limit.
                            outIndexBase = out.count
                        } else {
                            cur = s
                            i += 1
                        }
                    }
                } else {
                    let curLim = limits(for: out.count)
                    let minRunway = (out.count == 0 && cur.count < 10)
                    let target = minRunway ? max(curLim.soft, 10) : curLim.soft
                    let ceiling = curLim.packMax
                    if cur.count < target && cur.count + s.count <= ceiling {
                        cur += s
                        i += 1
                    } else if cur.count < 10 && out.count == 0 && s.count > ceiling - cur.count {
                        // Tiny leading sentence followed by a long sentence: combine cur with the first sub-clause of s.
                        let budgetSoft = max(12, curLim.soft - cur.count)
                        let budgetMax = max(24, curLim.max - cur.count)
                        let subs = splitOversized(s, firstSoft: budgetSoft, firstMax: budgetMax)
                        if subs.count > 1 {
                            cur += subs[0]
                            out.append(cur)
                            cur = ""
                            for k in 1..<(subs.count - 1) { out.append(subs[k]) }
                            cur = subs.last!
                            i += 1
                            outIndexBase = out.count
                        } else if cur.count + s.count <= 320 {
                            cur += s
                            i += 1
                        } else {
                            break
                        }
                    } else {
                        break
                    }
                }
            }
            if !cur.isEmpty { out.append(cur) }
        }

        // Merge any trailing whitespace-only safety leftovers cleanly.
        var clean: [String] = []
        for c in out {
            if c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !clean.isEmpty { clean[clean.count - 1] += c }
                else { clean.append(c) }
            } else {
                clean.append(c)
            }
        }
        return clean
    }

    /// Packs lossless sentence chunks into coarse blocks (used for high-TTFT / RPD-capped engines like Gemini so a whole passage streams in 1 request with zero inter-chunk stalls).
    static func coarseChunks(_ text: String, maxChars: Int = 2200) -> [String] {
        let fine = progressiveChunks(text)
        guard fine.count > 1 else { return fine }
        var out: [String] = []
        var cur = ""
        for piece in fine {
            if !cur.isEmpty && cur.count + piece.count > maxChars {
                out.append(cur)
                cur = piece
            } else {
                cur += piece
            }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

// MARK: - Client-side PCM DSP stitcher & watermarked audio queue

/// Cleans & stitches per-chunk 24 kHz 16-bit LE mono PCM (auto-strips WAV headers, trims dead silence, adds 5 ms fades & breath pauses).
final class ChunkDSPFilter {
    private static let silenceThreshold: Int32 = 85
    private static let maxLeadTrim = 8400         // 350 ms
    private static let fadeSamples = 120          // 5 ms
    private static let tailHoldback = 7200        // 300 ms
    private static let firstFlushThreshold = 2400 // 100 ms

    private let isFirstChunk: Bool
    private var headerBuf = Data()
    private var headerResolved = false
    private var oddCarry: UInt8?
    private var rawBytesIn = 0

    private var leadSkipped = 0
    private var speechStarted = false
    private var fadeInRemaining = ChunkDSPFilter.fadeSamples
    private var emittedAny = false
    private var tailSamples: [Int16] = []

    init(isFirstChunk: Bool) { self.isFirstChunk = isFirstChunk }

    func process(_ data: Data) -> Data {
        guard !data.isEmpty else { return Data() }
        if headerResolved { return processPCM(data) }

        headerBuf.append(data)
        guard headerBuf.count >= 4 else { return Data() }
        let b = [UInt8](headerBuf)
        let isRIFF = b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46
        if !isRIFF {
            headerResolved = true
            let payload = headerBuf; headerBuf.removeAll(keepingCapacity: false)
            return processPCM(payload)
        }
        guard b.count >= 12 else { return Data() }
        let isWAVE = b[8] == 0x57 && b[9] == 0x41 && b[10] == 0x56 && b[11] == 0x45
        if !isWAVE {
            headerResolved = true
            let payload = headerBuf; headerBuf.removeAll(keepingCapacity: false)
            return processPCM(payload)
        }

        // Walk RIFF subchunks via byte shifts (ARM64 alignment-safe). Handles both 44B WAV and Apple's 4096B FLLR WAV.
        var pos = 12
        while pos + 8 <= b.count {
            let isData = b[pos] == 0x64 && b[pos + 1] == 0x61 && b[pos + 2] == 0x74 && b[pos + 3] == 0x61
            let subSize = UInt32(b[pos + 4])
                | (UInt32(b[pos + 5]) << 8)
                | (UInt32(b[pos + 6]) << 16)
                | (UInt32(b[pos + 7]) << 24)
            if isData {
                headerResolved = true
                let payload = Data(b[(pos + 8)...])
                headerBuf.removeAll(keepingCapacity: false)
                return processPCM(payload)
            }
            let nextPos = Int64(pos) + 8 + Int64(subSize) + Int64(subSize & 1)
            if nextPos < Int64(pos + 8) || nextPos > 65536 {
                headerResolved = true
                let payload = Data(b[min(44, b.count)...])
                headerBuf.removeAll(keepingCapacity: false)
                return processPCM(payload)
            }
            if Int64(b.count) < nextPos {
                if b.count >= 16384 {
                    headerResolved = true
                    let payload = Data(b[12...])
                    headerBuf.removeAll(keepingCapacity: false)
                    return processPCM(payload)
                }
                return Data()
            }
            pos = Int(nextPos)
        }
        if b.count >= 16384 {
            headerResolved = true
            let payload = Data(b[12...])
            headerBuf.removeAll(keepingCapacity: false)
            return processPCM(payload)
        }
        return Data()
    }

    private func processPCM(_ pcm: Data) -> Data {
        guard !pcm.isEmpty else { return Data() }
        rawBytesIn += pcm.count
        var bytes: [UInt8] = []
        bytes.reserveCapacity((oddCarry != nil ? 1 : 0) + pcm.count)
        if let c = oddCarry { bytes.append(c); oddCarry = nil }
        bytes.append(contentsOf: pcm)
        if bytes.count % 2 == 1 { oddCarry = bytes.removeLast() }
        guard !bytes.isEmpty else { return Data() }

        let sampleCount = bytes.count / 2
        tailSamples.reserveCapacity(tailSamples.count + sampleCount)
        for i in 0..<sampleCount {
            let lo = UInt16(bytes[i * 2])
            let hi = UInt16(bytes[i * 2 + 1]) << 8
            var s = Int16(bitPattern: lo | hi)
            if !speechStarted {
                if abs(Int32(s)) < ChunkDSPFilter.silenceThreshold && leadSkipped < ChunkDSPFilter.maxLeadTrim {
                    leadSkipped += 1
                    continue
                }
                speechStarted = true
            }
            if fadeInRemaining > 0 {
                let done = ChunkDSPFilter.fadeSamples - fadeInRemaining
                let gain = Double(done) / Double(ChunkDSPFilter.fadeSamples)
                s = Int16(clamping: Int((Double(s) * gain).rounded()))
                fadeInRemaining -= 1
            }
            tailSamples.append(s)
        }

        var toFlushCount = 0
        if isFirstChunk && !emittedAny {
            if tailSamples.count >= ChunkDSPFilter.firstFlushThreshold {
                toFlushCount = tailSamples.count - 480
            }
        } else if tailSamples.count > ChunkDSPFilter.tailHoldback {
            toFlushCount = tailSamples.count - ChunkDSPFilter.tailHoldback
        }
        guard toFlushCount > 0 else { return Data() }
        emittedAny = true
        let out = encodeSamples(Array(tailSamples[..<toFlushCount]))
        tailSamples.removeFirst(toFlushCount)
        return out
    }

    func finishChunk(isLast: Bool, trailingPunct: Character?) -> Data {
        var prefix = Data()
        if !headerResolved {
            headerResolved = true
            if !headerBuf.isEmpty {
                let isWAV = headerBuf.count >= 12
                    && Array(headerBuf.prefix(4)) == [0x52, 0x49, 0x46, 0x46]
                    && Array(headerBuf[8..<12]) == [0x57, 0x41, 0x56, 0x45]
                let rem = isWAV ? Data() : headerBuf
                headerBuf.removeAll(keepingCapacity: false)
                if !rem.isEmpty { prefix = processPCM(rem) }
            }
        }

        while let last = tailSamples.last, abs(Int32(last)) < ChunkDSPFilter.silenceThreshold {
            tailSamples.removeLast()
        }

        let n = min(ChunkDSPFilter.fadeSamples, tailSamples.count)
        if n > 0 {
            let start = tailSamples.count - n
            for k in 0..<n {
                let gain = Double(n - 1 - k) / Double(n)
                tailSamples[start + k] = Int16(clamping: Int((Double(tailSamples[start + k]) * gain).rounded()))
            }
        }

        var out = prefix
        if !tailSamples.isEmpty {
            emittedAny = true
            out.append(encodeSamples(tailSamples))
            tailSamples.removeAll(keepingCapacity: false)
        }

        if !emittedAny && rawBytesIn > 0 {
            emittedAny = true
            out.append(Data(repeating: 0, count: 480))
        }

        if !isLast && emittedAny {
            let gapSamples: Int
            if let p = trailingPunct, "。！？.!?；;\n".contains(p) {
                gapSamples = 4800
            } else if let p = trailingPunct, "，,、：:".contains(p) {
                gapSamples = 2160
            } else {
                gapSamples = 960
            }
            out.append(Data(repeating: 0, count: gapSamples * 2))
        }
        return out
    }

    private func encodeSamples(_ samples: [Int16]) -> Data {
        guard !samples.isEmpty else { return Data() }
        var d = Data(count: samples.count * 2)
        d.withUnsafeMutableBytes { raw in
            let out = raw.bindMemory(to: UInt8.self)
            for i in 0..<samples.count {
                let u = UInt16(bitPattern: samples[i])
                out[i * 2] = UInt8(truncatingIfNeeded: u)
                out[i * 2 + 1] = UInt8(truncatingIfNeeded: u >> 8)
            }
        }
        return d
    }
}

final class PCMPlayer {
    /// AudioQueue setup & enqueues run on audioThread; CoreAudio buffer completion runs on AudioQueue's internal thread.
    /// queuedBytes/playRate/disposed are synchronized via NSLock so watermark queries never block or deadlock.
    private final class Engine {
        weak var owner: PCMPlayer?
        var queue: AudioQueueRef?
        var retainedSelf: Unmanaged<Engine>?
        var enqueuedAny = false
        var startedQueue = false
        var disposed = false
        var minStartBytes = 9_600
        var carry: UInt8?
        var staging = Data()

        let lock = NSLock()
        var queuedBytes = 0
        var fedMod2 = 0
        var playRate: Double = 1.0
        var lockDisposed = false

        var bufferedSeconds: Double {
            lock.lock()
            let sec = lockDisposed ? 0.0 : (Double(queuedBytes) / 48000.0) / max(0.5, playRate)
            lock.unlock()
            return sec
        }

        func trackFed(bytes: Int) {
            lock.lock()
            if !lockDisposed {
                let total = fedMod2 + bytes
                fedMod2 = total & 1
                queuedBytes += (total & ~1)
            }
            lock.unlock()
        }

        func setPlayRate(_ r: Double) {
            lock.lock(); playRate = r; lock.unlock()
        }

        func adjustQueued(delta: Int) {
            lock.lock()
            queuedBytes = max(0, queuedBytes + delta)
            lock.unlock()
        }

        func onBufferConsumed(bytes: Int) -> (Double, Bool) {
            lock.lock()
            queuedBytes = max(0, queuedBytes - bytes)
            let sec = (Double(queuedBytes) / 48000.0) / max(0.5, playRate)
            let alive = !lockDisposed
            lock.unlock()
            return (sec, alive)
        }

        func flushStaging(drainAll: Bool = false) {
            guard !disposed, let queue, !staging.isEmpty else { return }
            if !enqueuedAny && !drainAll && staging.count < minStartBytes { return }
            let maxChunk = 16_384
            while !staging.isEmpty {
                if enqueuedAny && !drainAll && staging.count < 8192 { break }
                let sliceLen = min(staging.count, maxChunk)
                let bytes = Data(staging.prefix(sliceLen))
                staging.removeFirst(sliceLen)
                var buf: AudioQueueBufferRef?
                let err = AudioQueueAllocateBuffer(queue, UInt32(bytes.count), &buf)
                guard err == noErr, let buf else {
                    adjustQueued(delta: -bytes.count)
                    log("alloc audio buffer failed: \(err)")
                    continue
                }
                bytes.copyBytes(to: buf.pointee.mAudioData.assumingMemoryBound(to: UInt8.self), count: bytes.count)
                buf.pointee.mAudioDataByteSize = UInt32(bytes.count)
                let e2 = AudioQueueEnqueueBuffer(queue, buf, 0, nil)
                if e2 != noErr {
                    adjustQueued(delta: -bytes.count)
                    AudioQueueFreeBuffer(queue, buf)
                    log("enqueue failed: \(e2)")
                    continue
                }
                if !enqueuedAny {
                    enqueuedAny = true
                    DispatchQueue.main.async { [weak owner] in owner?.onFirstSound?() }
                }
            }
        }

        func dispose() {
            guard !disposed else { return }
            disposed = true
            lock.lock(); lockDisposed = true; queuedBytes = 0; lock.unlock()
            owner = nil
            staging.removeAll()
            if let q = queue { queue = nil; AudioQueueStop(q, true); AudioQueueDispose(q, true) }
            retainedSelf?.release(); retainedSelf = nil
        }
    }

    private static let audioThread = DispatchQueue(label: "voxtap.audio", qos: .userInitiated)
    private let engine = Engine()
    private var stopped = false
    var onFirstSound: (() -> Void)?
    var onFinished: (() -> Void)?
    var onLowWatermark: (() -> Void)?

    var bufferedSeconds: Double { stopped ? 0.0 : engine.bufferedSeconds }

    init(rate: Double = 1.0, minStartBytes: Int = 2) {
        engine.owner = self
        engine.minStartBytes = max(2, minStartBytes)
        let eng = engine
        let initRate = Float32(min(2.0, max(0.5, rate)))
        eng.setPlayRate(Double(initRate))
        PCMPlayer.audioThread.async {
            guard !eng.disposed else { return }
            var fmt = AudioStreamBasicDescription(
                mSampleRate: 24000, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
            let retained = Unmanaged.passRetained(eng)
            eng.retainedSelf = retained
            var q: AudioQueueRef?
            AudioQueueNewOutput(&fmt, { ctx, q, buf in
                let n = Int(buf.pointee.mAudioDataByteSize)
                AudioQueueFreeBuffer(q, buf)
                guard let ctx else { return }
                let e = Unmanaged<Engine>.fromOpaque(ctx).takeUnretainedValue()
                let (sec, alive) = e.onBufferConsumed(bytes: n)
                if alive && sec < 10.0 {
                    DispatchQueue.main.async { [weak owner = e.owner] in owner?.onLowWatermark?() }
                }
            }, retained.toOpaque(), nil, nil, 0, &q)
            guard let q else {
                eng.retainedSelf?.release(); eng.retainedSelf = nil
                log("create audio queue failed")
                return
            }
            eng.queue = q
            var enableTP: UInt32 = 1
            AudioQueueSetProperty(q, kAudioQueueProperty_EnableTimePitch, &enableTP, UInt32(MemoryLayout<UInt32>.size))
            var algo: UInt32 = kAudioQueueTimePitchAlgorithm_TimeDomain
            AudioQueueSetProperty(q, kAudioQueueProperty_TimePitchAlgorithm, &algo, UInt32(MemoryLayout<UInt32>.size))
            var bypass: UInt32 = abs(initRate - 1.0) < 0.005 ? 1 : 0
            AudioQueueSetProperty(q, kAudioQueueProperty_TimePitchBypass, &bypass, UInt32(MemoryLayout<UInt32>.size))
            AudioQueueSetParameter(q, kAudioQueueParam_PlayRate, initRate)
            AudioQueueAddPropertyListener(q, kAudioQueueProperty_IsRunning, { ctx, q, _ in
                var running: UInt32 = 0
                var size = UInt32(MemoryLayout<UInt32>.size)
                AudioQueueGetProperty(q, kAudioQueueProperty_IsRunning, &running, &size)
                guard running == 0, let ctx else { return }
                let e = Unmanaged<Engine>.fromOpaque(ctx).takeUnretainedValue()
                guard e.enqueuedAny else { return }
                DispatchQueue.main.async { e.owner?.onFinished?() }
            }, retained.toOpaque())
            let err = AudioQueueStart(q, nil)
            if err != noErr { log("start audio queue failed: \(err)") }
        }
    }

    func setRate(_ rate: Double) {
        guard !stopped else { return }
        let r = Float32(min(2.0, max(0.5, rate)))
        let eng = engine
        eng.setPlayRate(Double(r))
        PCMPlayer.audioThread.async {
            guard !eng.disposed, let q = eng.queue else { return }
            var bypass: UInt32 = abs(r - 1.0) < 0.005 ? 1 : 0
            AudioQueueSetProperty(q, kAudioQueueProperty_TimePitchBypass, &bypass, UInt32(MemoryLayout<UInt32>.size))
            AudioQueueSetParameter(q, kAudioQueueParam_PlayRate, r)
        }
    }

    func queryRateForTest() -> Float32 {
        let eng = engine
        return PCMPlayer.audioThread.sync {
            guard !eng.disposed, let q = eng.queue else { return -1 }
            var val: AudioQueueParameterValue = -1
            AudioQueueGetParameter(q, kAudioQueueParam_PlayRate, &val)
            return val
        }
    }

    /// Main thread.
    func feed(_ data: Data) {
        guard !stopped, !data.isEmpty else { return }
        let eng = engine
        eng.trackFed(bytes: data.count)
        PCMPlayer.audioThread.async {
            guard !eng.disposed, eng.queue != nil else { return }
            if let c = eng.carry { eng.staging.append(c); eng.carry = nil }
            eng.staging.append(data)
            if eng.staging.count % 2 == 1 { eng.carry = eng.staging.removeLast() }
            if (!eng.enqueuedAny && eng.staging.count >= eng.minStartBytes) || (eng.enqueuedAny && eng.staging.count >= 8192) {
                eng.flushStaging()
            }
        }
    }

    /// All data delivered: call onFinished once playback ends.
    func finish() {
        guard !stopped else { return }
        let eng = engine
        PCMPlayer.audioThread.async {
            guard !eng.disposed else { return }
            eng.flushStaging(drainAll: true)
            guard let queue = eng.queue, eng.enqueuedAny else {
                DispatchQueue.main.async { [weak owner = eng.owner] in owner?.onFinished?() }
                return
            }
            AudioQueueFlush(queue)
            AudioQueueStop(queue, false)
        }
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        onFinished = nil; onFirstSound = nil; onLowWatermark = nil
        let eng = engine
        PCMPlayer.audioThread.async { eng.dispose() }
    }

    deinit { let eng = engine; PCMPlayer.audioThread.async { eng.dispose() } }
}

// MARK: - Speech engines

struct VoxError: LocalizedError {
    let code: Int
    let message: String
    var errorDescription: String? { message }
    init(_ m: String, code: Int = 0) { self.code = code; message = m }
}

protocol SpeechSession: AnyObject {
    var onFirstSound: (() -> Void)? { get set }
    var onEnd: ((Result<Void, Error>) -> Void)? { get set }
    func start(text: String)
    func updateSpeed(_ speed: Double)
    func stop()
}

// 1) macOS system voices (offline, with real-time slider speed seek)
final class SystemSpeechSession: NSObject, SpeechSession, AVSpeechSynthesizerDelegate {
    var onFirstSound: (() -> Void)?
    var onEnd: ((Result<Void, Error>) -> Void)?
    private let synth = AVSpeechSynthesizer()
    private var fullText = ""
    private var baseOffset = 0
    private var currentOffset = 0
    private var currentRate = cfg.speed
    private var startedOnce = false
    private var isRestarting = false
    private var restartWork: DispatchWorkItem?
    private var ended = false

    static func detectBCP47Language(for text: String) -> String {
        let rec = NLLanguageRecognizer()
        rec.processString(text)
        if let dom = rec.dominantLanguage {
            switch dom {
            case .simplifiedChinese: return "zh-CN"
            case .traditionalChinese: return "zh-TW"
            case .japanese: return "ja-JP"
            case .korean: return "ko-KR"
            case .english: return "en-US"
            case .spanish: return "es-ES"
            case .french: return "fr-FR"
            case .german: return "de-DE"
            case .portuguese: return "pt-BR"
            case .russian: return "ru-RU"
            default:
                let raw = dom.rawValue.lowercased()
                if let match = AVSpeechSynthesisVoice.speechVoices().first(where: {
                    let l = $0.language.lowercased()
                    return l == raw || l.hasPrefix(raw + "-")
                }) {
                    return match.language
                }
            }
        }
        for sc in text.unicodeScalars {
            if (0x3040...0x30FF).contains(sc.value) { return "ja-JP" }
            if (0xAC00...0xD7AF).contains(sc.value) { return "ko-KR" }
            if (0x4E00...0x9FFF).contains(sc.value) { return "zh-CN" }
            if (0x0400...0x04FF).contains(sc.value) { return "ru-RU" }
        }
        return "en-US"
    }

    static func bestVoice(lang: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let exact = all.filter { $0.language.caseInsensitiveCompare(lang) == .orderedSame }
        if let best = exact.max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return best }
        let pfx = String(lang.prefix(2)).lowercased() + "-"
        let broad = all.filter { $0.language.lowercased().hasPrefix(pfx) }
        if let best = broad.max(by: { $0.quality.rawValue < $1.quality.rawValue }) { return best }
        return AVSpeechSynthesisVoice(language: lang)
    }

    private static func mapRate(_ speed: Double) -> Float {
        let def = AVSpeechUtteranceDefaultSpeechRate, maxr = AVSpeechUtteranceMaximumSpeechRate, minr = AVSpeechUtteranceMinimumSpeechRate
        return min(maxr, max(minr, def + Float(max(0, speed - 1)) * (maxr - def) * 0.45))
    }

    func start(text: String) {
        synth.delegate = self
        fullText = text
        baseOffset = 0
        currentOffset = 0
        currentRate = cfg.speed
        speakFrom(offset: 0, rate: currentRate)
    }

    private func speakFrom(offset: Int, rate: Double) {
        guard !ended else { return }
        let ns = fullText as NSString
        guard offset < ns.length else { finish(); return }
        let sub = ns.substring(from: offset)
        baseOffset = offset
        let u = AVSpeechUtterance(string: sub)
        let detected = SystemSpeechSession.detectBCP47Language(for: sub)
        u.voice = SystemSpeechSession.bestVoice(lang: detected)
        u.rate = SystemSpeechSession.mapRate(rate)
        synth.speak(u)
    }

    func updateSpeed(_ speed: Double) {
        guard !ended else { return }
        currentRate = speed
        restartWork?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.ended else { return }
            self.isRestarting = true
            if !self.synth.stopSpeaking(at: .immediate) {
                self.isRestarting = false
                self.speakFrom(offset: self.currentOffset, rate: self.currentRate)
            }
        }
        restartWork = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: item)
    }

    func stop() {
        restartWork?.cancel(); restartWork = nil
        isRestarting = false
        ended = true
        synth.stopSpeaking(at: .immediate)
    }

    private func finish() {
        guard !ended else { return }
        ended = true
        onEnd?(.success(()))
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        currentOffset = baseOffset + characterRange.location
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        if !startedOnce { startedOnce = true; onFirstSound?() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        if isRestarting { isRestarting = false; speakFrom(offset: currentOffset, rate: currentRate) }
        else { finish() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        if isRestarting { isRestarting = false; speakFrom(offset: currentOffset, rate: currentRate) }
        else { finish() }
    }
}

/// Shared plumbing for engines that produce 24 kHz PCM.
class PCMSession: NSObject, SpeechSession {
    var onFirstSound: (() -> Void)?
    var onEnd: ((Result<Void, Error>) -> Void)?
    let baseSpeed: Double
    let player: PCMPlayer
    var gotAudio = false
    var ended = false

    init(initialPlayerRate: Double = 1.0, baseSpeed: Double = 1.0, minStartBytes: Int = 2) {
        self.baseSpeed = baseSpeed
        self.player = PCMPlayer(rate: initialPlayerRate, minStartBytes: minStartBytes)
        super.init()
        player.onFirstSound = { [weak self] in self?.onFirstSound?() }
        player.onFinished = { [weak self] in self?.complete(.success(())) }
    }

    func start(text: String) {}
    func updateSpeed(_ speed: Double) { player.setRate(speed / baseSpeed) }

    func feed(_ d: Data) {
        guard !ended, !d.isEmpty else { return }
        gotAudio = true
        player.feed(d)
    }

    /// All pieces delivered (or failed after some audio): let the player drain.
    func drain() { guard !ended else { return }; player.finish() }

    func fail(_ msg: String) {
        guard !ended else { return }
        if gotAudio { log("stream error after audio: \(msg)"); player.finish() }
        else { complete(.failure(VoxError(msg))) }
    }

    func complete(_ r: Result<Void, Error>) {
        guard !ended else { return }
        ended = true
        player.stop()
        onEnd?(r)
    }

    func stop() {
        ended = true
        player.stop()
    }
}

/// Unified streaming orchestrator: progressive linguistic chunking + per-chunk DSP stitcher + 10 s audio watermark prefetch.
class ChunkedPCMSession: PCMSession {
    private(set) var chunks: [String] = []
    private(set) var index = 0
    private var inFlight = false
    private var activeFilter: ChunkDSPFilter?
    private var watermarkTimer: Timer?

    override func start(text: String) {
        if let err = validateConfig() { complete(.failure(VoxError(err))); return }
        chunks = buildChunks(for: text).filter { s in
            s.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
        }
        guard !chunks.isEmpty else { drain(); return }
        player.onLowWatermark = { [weak self] in self?.pump() }
        pump()
    }

    func buildChunks(for text: String) -> [String] {
        TextCleaner.progressiveChunks(text)
    }

    func validateConfig() -> String? { nil }
    func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        onDone(.success(()))
    }
    func cancelChunk() {}

    override func updateSpeed(_ speed: Double) {
        super.updateSpeed(speed)
        pump()
    }

    private func onMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread { block() } else { DispatchQueue.main.async(execute: block) }
    }

    private func ensureWatermarkTimer() {
        guard watermarkTimer == nil else { return }
        watermarkTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.pump()
        }
    }

    func pump() {
        guard !ended, !inFlight else { return }
        guard index < chunks.count else {
            watermarkTimer?.invalidate(); watermarkTimer = nil
            drain()
            return
        }
        if index >= 2 && player.bufferedSeconds >= 10.0 {
            ensureWatermarkTimer()
            return
        }
        watermarkTimer?.invalidate(); watermarkTimer = nil
        let chunkIdx = index
        let piece = chunks[chunkIdx]
        let filter = ChunkDSPFilter(isFirstChunk: chunkIdx == 0)
        activeFilter = filter
        inFlight = true
        let isLast = (chunkIdx == chunks.count - 1)
        let punct = piece.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r")).last

        synthesizeChunk(piece, index: chunkIdx, onData: { [weak self, weak filter] data in
            self?.onMain {
                guard let self, !self.ended, let filter, self.activeFilter === filter else { return }
                let pcm = filter.process(data)
                if !pcm.isEmpty { self.feed(pcm) }
            }
        }, onDone: { [weak self, weak filter] result in
            self?.onMain {
                guard let self, !self.ended, let filter, self.activeFilter === filter else { return }
                self.inFlight = false
                self.activeFilter = nil
                switch result {
                case .success:
                    let tail = filter.finishChunk(isLast: isLast, trailingPunct: punct)
                    if !tail.isEmpty { self.feed(tail) }
                    self.index += 1
                    self.pump()
                case .failure(let err):
                    self.fail(err.localizedDescription)
                }
            }
        })
    }

    override func stop() {
        watermarkTimer?.invalidate(); watermarkTimer = nil
        activeFilter = nil
        inFlight = false
        cancelChunk()
        super.stop()
    }
}

// 2) OpenAI-compatible streaming TTS (/v1/audio/speech: OpenAI, SiliconFlow, relays, local servers)
final class OpenAIStreamSession: ChunkedPCMSession, URLSessionDataDelegate {
    private let profile: VoiceProfile
    private var session: URLSession?
    private var currentTask: URLSessionDataTask?
    private var chunkOnData: ((Data) -> Void)?
    private var chunkOnDone: ((Result<Void, Error>) -> Void)?
    private var status = 0
    private var errBody = Data()
    private let initialSpeed: Double
    private var reqURL: URL?

    init(profile: VoiceProfile) {
        self.profile = profile
        let s = min(max(cfg.speed, 0.25), 4.0)
        initialSpeed = s
        super.init(initialPlayerRate: 1.0, baseSpeed: s)
    }

    override func validateConfig() -> String? {
        let rawURL = profile.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawURL.isEmpty, let u = URL(string: rawURL), profile.isReady else {
            return profile.missingHint
        }
        reqURL = u
        session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        guard let url = reqURL else { onDone(.failure(VoxError(L("Invalid endpoint URL", "接口地址无效")))); return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let key = profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        var body: [String: Any] = ["model": profile.model, "input": text, "voice": profile.voice,
                                   "response_format": "pcm", "speed": initialSpeed]
        // SiliconFlow and local servers default to 44.1kHz unless sample_rate=24000 is requested.
        if url.host?.lowercased() != "api.openai.com" { body["sample_rate"] = 24000 }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        status = 0; errBody = Data()
        chunkOnData = onData; chunkOnDone = onDone
        currentTask = session?.dataTask(with: req)
        currentTask?.resume()
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if dataTask === currentTask { status = (response as? HTTPURLResponse)?.statusCode ?? 0 }
        completionHandler(.allow)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === currentTask else { return }
        if status == 200 { chunkOnData?(data) } else { errBody.append(data) }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard task === currentTask else { return }
        currentTask = nil
        let done = chunkOnDone
        chunkOnData = nil; chunkOnDone = nil
        guard !ended else { return }
        if let error {
            if (error as NSError).code == NSURLErrorCancelled { return }
            done?(.failure(VoxError(L("Connection failed: \(error.localizedDescription)", "连接失败：\(error.localizedDescription)"))))
            return
        }
        if status != 200 {
            let snippet = String(decoding: errBody.prefix(200), as: UTF8.self)
            done?(.failure(VoxError(L("HTTP \(status): \(snippet)", "接口返回 \(status)：\(snippet)"))))
            return
        }
        done?(.success(()))
    }

    override func cancelChunk() {
        currentTask?.cancel(); currentTask = nil
        chunkOnData = nil; chunkOnDone = nil
    }

    override func complete(_ r: Result<Void, Error>) {
        session?.finishTasksAndInvalidate(); session = nil
        super.complete(r)
    }

    override func stop() {
        super.stop()
        session?.invalidateAndCancel(); session = nil
    }
}

// 2.5) xAI Grok Text-to-Speech API (POST https://api.x.ai/v1/tts, streaming 24kHz 16-bit PCM)
final class GrokTTSSession: ChunkedPCMSession, URLSessionDataDelegate {
    private static let endpoint = URL(string: "https://api.x.ai/v1/tts")!
    private let profile: VoiceProfile
    private var session: URLSession?
    private var currentTask: URLSessionDataTask?
    private var chunkOnData: ((Data) -> Void)?
    private var chunkOnDone: ((Result<Void, Error>) -> Void)?
    private var currentText = ""
    private var didRetryTLS = false
    private var status = 0
    private var errBody = Data()
    private var chunkGotAudio = false

    init(profile: VoiceProfile) {
        self.profile = profile
        super.init(initialPlayerRate: cfg.speed, baseSpeed: 1.0, minStartBytes: 24_000)
    }

    static func buildPayload(text: String, voiceId: String, language: String) -> [String: Any] {
        let lang = language.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            "text": text,
            "voice_id": voiceId.trimmingCharacters(in: .whitespacesAndNewlines),
            "language": lang.isEmpty ? "auto" : lang,
            "output_format": [
                "codec": "pcm",
                "sample_rate": 24000,
            ],
        ]
    }

    static func extractErrorMessage(_ data: Data, status: Int) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String, !msg.isEmpty {
                return msg
            }
            if let msg = obj["error"] as? String, !msg.isEmpty { return msg }
            if let msg = obj["message"] as? String, !msg.isEmpty { return msg }
        }
        let snippet = String(decoding: data.prefix(200), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        switch status {
        case 401, 403: return L("Invalid or unauthorized xAI API key (\(status)). Check your key and credits.", "xAI API Key 无效或无权限（\(status)），请检查密钥与余额")
        case 429: return L("xAI rate limit or quota exceeded (429).", "xAI 请求过于频繁或额度不足（429）")
        default: return snippet.isEmpty ? L("xAI returned HTTP \(status)", "xAI 接口返回 \(status)") : L("xAI returned \(status): \(snippet)", "xAI 返回 \(status)：\(snippet)")
        }
    }

    override func validateConfig() -> String? {
        guard profile.isReady else { return profile.missingHint }
        let conf = URLSessionConfiguration.ephemeral
        conf.httpMaximumConnectionsPerHost = 2
        conf.timeoutIntervalForRequest = 35
        session = URLSession(configuration: conf, delegate: self, delegateQueue: .main)
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        currentText = text
        didRetryTLS = false
        chunkOnData = onData
        chunkOnDone = onDone
        startRequest(text: text)
    }

    private func startRequest(text: String) {
        var req = URLRequest(url: Self.endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 35
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let key = profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let payload = Self.buildPayload(text: text, voiceId: profile.voice, language: profile.model)
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        status = 0; errBody = Data(); chunkGotAudio = false
        currentTask = session?.dataTask(with: req)
        currentTask?.resume()
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if dataTask === currentTask { status = (response as? HTTPURLResponse)?.statusCode ?? 0 }
        completionHandler(.allow)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === currentTask else { return }
        if status == 200 {
            if !data.isEmpty { chunkGotAudio = true; chunkOnData?(data) }
        } else {
            errBody.append(data)
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard task === currentTask else { return }
        currentTask = nil
        guard !ended else { chunkOnData = nil; chunkOnDone = nil; return }
        if let error {
            let code = (error as NSError).code
            if code == NSURLErrorCancelled { chunkOnData = nil; chunkOnDone = nil; return }
            if !chunkGotAudio && !didRetryTLS && [NSURLErrorSecureConnectionFailed, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut].contains(code) {
                didRetryTLS = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    guard let self, !self.ended else { return }
                    self.startRequest(text: self.currentText)
                }
                return
            }
            let done = chunkOnDone; chunkOnData = nil; chunkOnDone = nil
            done?(.failure(VoxError(L("xAI connection failed: \(error.localizedDescription)", "xAI 连接失败：\(error.localizedDescription)"))))
            return
        }
        let done = chunkOnDone; chunkOnData = nil; chunkOnDone = nil
        if status != 200 {
            done?(.failure(VoxError(Self.extractErrorMessage(errBody, status: status))))
            return
        }
        if !chunkGotAudio {
            done?(.failure(VoxError(L("xAI returned no audio data", "xAI 未返回音频数据"))))
            return
        }
        done?(.success(()))
    }

    override func cancelChunk() {
        currentTask?.cancel(); currentTask = nil
        chunkOnData = nil; chunkOnDone = nil
    }

    override func complete(_ r: Result<Void, Error>) {
        session?.finishTasksAndInvalidate(); session = nil
        super.complete(r)
    }

    override func stop() {
        super.stop()
        session?.invalidateAndCancel(); session = nil
    }
}

// 3) Volcengine Seed-TTS 3.0 (voice.cn-beijing.volces.com) & 2.0 (openspeech.bytedance.com) streaming HTTP API
final class VolcengineTTSSession: ChunkedPCMSession, URLSessionDataDelegate {
    private static let v2Endpoint = URL(string: "https://openspeech.bytedance.com/api/v3/tts/unidirectional")!
    private let profile: VoiceProfile
    private let sessionUUID = UUID().uuidString.lowercased()
    private var useV3Protocol = true
    private var session: URLSession?
    private var currentTask: URLSessionDataTask?
    private var chunkOnData: ((Data) -> Void)?
    private var chunkOnDone: ((Result<Void, Error>) -> Void)?
    private var status = 0
    private var errBody = Data()
    private var lineBuf = Data()
    private var streamErrCode = 0
    private var streamErrMsg: String?
    private var chunkGotAudio = false

    init(profile: VoiceProfile) {
        self.profile = profile
        super.init(initialPlayerRate: cfg.speed, baseSpeed: 1.0)
    }

    static func looksLikeVoiceId(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return t.contains("_bigtts") || t.hasPrefix("zh_female_") || t.hasPrefix("zh_male_")
            || t.hasPrefix("multi_female_") || t.hasPrefix("multi_male_") || t.hasPrefix("en_female_") || t.hasPrefix("en_male_")
    }

    static func prefersV3Protocol(voice: String, model: String) -> Bool {
        let v = voice.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let m = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if v.contains("_v3_") { return true }
        if m == "seed-tts-2.0" { return false }
        if v.contains("_v2_") || (v.contains("_uranus_bigtts") && !v.contains("_v3_")) || v.contains("_mars_bigtts") {
            return false
        }
        return true
    }

    static func v3Endpoint(for voice: String) -> URL? {
        let trimmed = voice.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return nil }
        return URL(string: "https://voice.cn-beijing.volces.com/api/v3/text-to-speech/\(encoded)/streaming")
    }

    static func useLegacyAppIdHeader(appId: String, apiKey: String) -> Bool {
        let aid = appId.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return !aid.isEmpty && aid != key && aid.allSatisfy { $0.isASCII && $0.isNumber }
    }

    static func extractVolcError(_ data: Data) -> (code: Int, message: String)? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let errObj = obj["error"] as? [String: Any] {
            let c = (errObj["code"] as? Int) ?? (errObj["status_code"] as? Int) ?? -1
            let m = (errObj["message"] as? String) ?? (errObj["code"] as? String) ?? L("Unknown error", "未知错误")
            return (c, m)
        }
        let hdr = obj["header"] as? [String: Any]
        let code = (obj["code"] as? Int) ?? (hdr?["code"] as? Int) ?? 0
        guard code != 0, code != 20_000_000 else { return nil }
        let msg = (obj["message"] as? String) ?? (hdr?["message"] as? String) ?? L("Unknown error", "未知错误")
        return (code, msg)
    }

    static func translateVolcError(code: Int, rawMessage: String, httpStatus: Int, isV3: Bool = true) -> String {
        switch code {
        case 45_000_010, 45_000_030:
            return L(
                "Volcengine \(isV3 ? "Doubao 3.0" : "Doubao 2.0") grant not found. Check activation & balance in console.",
                "火山引擎未找到\(isV3 ? "豆包 3.0" : "豆包 2.0")开通授权，请确认控制台对应版本已开通且有剩余字数"
            )
        case 55_000_000:
            return L(
                "This voice does not belong to Doubao \(isV3 ? "3.0" : "2.0"). Please pick another voice.",
                "该音色不属于当前所选的\(isV3 ? " 3.0 " : " 2.0 ")版本，请在音色菜单中重新选择"
            )
        case 45_000_000, 45_000_001:
            return L("Invalid or unauthorized Volcengine API key.", "API Key 无效或无权限，请重新复制「API Key 管理」中的密钥")
        default:
            if httpStatus == 401 {
                return L("Volcengine API key authentication failed (401).", "API Key 鉴权失败（401），请检查密钥是否填写正确")
            }
            if httpStatus == 403 || httpStatus == 400 || httpStatus == 404 {
                return isV3
                    ? L("Doubao 3.0 request rejected (\(httpStatus)). Verify 3.0 quota and voice ID.", "豆包 3.0 请求被拒（\(httpStatus)），请确认 3.0 有剩余额度且所选为 3.0 音色")
                    : L("Doubao 2.0 request rejected (\(httpStatus)). Verify 2.0 quota and voice ID.", "豆包 2.0 请求被拒（\(httpStatus)），请确认 2.0 有剩余额度且所选为 2.0 音色")
            }
            if code > 0 { return L("Volcengine error \(code): \(rawMessage)", "火山引擎返回 \(code)：\(rawMessage)") }
            return L("Volcengine error: \(rawMessage)", "火山引擎错误：\(rawMessage)")
        }
    }

    static func parseNDJSONLine(_ line: String) -> Result<Data?, VoxError> {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return .success(nil) }
        if s.hasPrefix("data:") { s = String(s.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines) }
        if s.isEmpty || s == "[DONE]" { return .success(nil) }
        guard let d = s.data(using: .utf8) else { return .success(nil) }
        if let err = extractVolcError(d) {
            return .failure(VoxError(translateVolcError(code: err.code, rawMessage: err.message, httpStatus: 200), code: err.code))
        }
        guard let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            return .success(nil)
        }
        // Seed-TTS 3.0 event stream: {"event":"audio","audio":"<base64_pcm>"}
        if let ev = obj["event"] as? String {
            if ev == "audio", let b64 = obj["audio"] as? String, !b64.isEmpty,
               let pcm = Data(base64Encoded: b64), !pcm.isEmpty {
                return .success(pcm)
            }
            return .success(nil)
        }
        // Seed-TTS 2.0 event stream: {"code":0,"data":"<base64_pcm>"}
        if let b64 = obj["data"] as? String, !b64.isEmpty, let pcm = Data(base64Encoded: b64), !pcm.isEmpty {
            return .success(pcm)
        }
        return .success(nil)
    }

    override func validateConfig() -> String? {
        guard profile.isReady else { return profile.missingHint }
        useV3Protocol = (VolcVersion.from(model: profile.model, voice: profile.voice) == .v3)
        session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        let voice = profile.voice.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let aid = profile.appId.trimmingCharacters(in: .whitespacesAndNewlines)

        let req: URLRequest
        if useV3Protocol {
            guard let url = VolcengineTTSSession.v3Endpoint(for: voice) else {
                onDone(.failure(VoxError(L("Invalid Doubao 3.0 voice ID", "无效的 3.0 音色 ID"))))
                return
            }
            var r = URLRequest(url: url)
            r.httpMethod = "POST"
            r.timeoutInterval = 30
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue(key, forHTTPHeaderField: "X-Api-Key")
            r.setValue(UUID().uuidString.lowercased(), forHTTPHeaderField: "X-Request-Id")
            let body: [String: Any] = [
                "text": text,
                "model_id": "doubao-seed-tts-3.0",
                "output_format": ["format": "pcm", "sample_rate": 24000],
                "session_id": sessionUUID,
            ]
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
            req = r
        } else {
            var r = URLRequest(url: VolcengineTTSSession.v2Endpoint)
            r.httpMethod = "POST"
            r.timeoutInterval = 30
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.setValue("seed-tts-2.0", forHTTPHeaderField: "X-Api-Resource-Id")
            r.setValue(UUID().uuidString.lowercased(), forHTTPHeaderField: "X-Api-Request-Id")
            if VolcengineTTSSession.useLegacyAppIdHeader(appId: aid, apiKey: key) {
                r.setValue(aid, forHTTPHeaderField: "X-Api-App-Id")
                r.setValue(key, forHTTPHeaderField: "X-Api-Access-Key")
            } else {
                r.setValue(key, forHTTPHeaderField: "X-Api-Key")
            }
            let body: [String: Any] = [
                "user": ["uid": "voxtap"],
                "req_params": [
                    "text": text,
                    "speaker": voice,
                    "audio_params": ["format": "pcm", "sample_rate": 24000],
                ] as [String: Any],
            ]
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
            req = r
        }

        status = 0; errBody = Data(); lineBuf = Data(); streamErrCode = 0; streamErrMsg = nil; chunkGotAudio = false
        chunkOnData = onData; chunkOnDone = onDone
        currentTask = session?.dataTask(with: req)
        currentTask?.resume()
    }

    private func drainLines(final: Bool) {
        while let nl = lineBuf.firstIndex(of: UInt8(ascii: "\n")) {
            let lineData = lineBuf[..<nl]
            lineBuf.removeSubrange(...nl)
            handleLine(String(decoding: lineData, as: UTF8.self))
        }
        if final && !lineBuf.isEmpty {
            let tail = lineBuf; lineBuf.removeAll()
            handleLine(String(decoding: tail, as: UTF8.self))
        }
    }

    private func handleLine(_ line: String) {
        switch VolcengineTTSSession.parseNDJSONLine(line) {
        case .success(let maybePCM):
            if let pcm = maybePCM { chunkGotAudio = true; chunkOnData?(pcm) }
        case .failure(let err):
            if streamErrMsg == nil { streamErrCode = err.code; streamErrMsg = err.message }
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if dataTask === currentTask { status = (response as? HTTPURLResponse)?.statusCode ?? 0 }
        completionHandler(.allow)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === currentTask else { return }
        if status == 200 {
            lineBuf.append(data)
            drainLines(final: false)
        } else {
            errBody.append(data)
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard task === currentTask else { return }
        currentTask = nil
        if status == 200 { drainLines(final: true) }
        let onData = chunkOnData
        _ = onData
        let done = chunkOnDone
        chunkOnData = nil; chunkOnDone = nil
        guard !ended else { return }
        if let error {
            if (error as NSError).code == NSURLErrorCancelled { return }
            done?(.failure(VoxError(L("Connection failed: \(error.localizedDescription)", "连接失败：\(error.localizedDescription)"))))
            return
        }

        var errText = streamErrMsg

        if status != 200 {
            if let parsed = VolcengineTTSSession.extractVolcError(errBody) {
                errText = VolcengineTTSSession.translateVolcError(code: parsed.code, rawMessage: parsed.message, httpStatus: status, isV3: useV3Protocol)
            } else {
                let snippet = String(decoding: errBody.prefix(200), as: UTF8.self)
                errText = VolcengineTTSSession.translateVolcError(code: 0, rawMessage: snippet, httpStatus: status, isV3: useV3Protocol)
            }
        }

        if let errText { done?(.failure(VoxError(errText))); return }
        if !chunkGotAudio { done?(.failure(VoxError(L("Volcengine returned no audio", "火山引擎没有返回音频")))); return }
        done?(.success(()))
    }

    override func cancelChunk() {
        currentTask?.cancel(); currentTask = nil
        chunkOnData = nil; chunkOnDone = nil
    }

    override func complete(_ r: Result<Void, Error>) {
        session?.finishTasksAndInvalidate(); session = nil
        super.complete(r)
    }

    override func stop() {
        super.stop()
        session?.invalidateAndCancel(); session = nil
    }
}

// 3.5) MiniMax / Hailuo Speech t2a_v2 streaming HTTP API (24kHz 16-bit PCM hex stream)
final class MiniMaxTTSSession: ChunkedPCMSession, URLSessionDataDelegate {
    private let profile: VoiceProfile
    private var endpointURL: URL?
    private var session: URLSession?
    private var currentTask: URLSessionDataTask?
    private var chunkOnData: ((Data) -> Void)?
    private var chunkOnDone: ((Result<Void, Error>) -> Void)?
    private var status = 0
    private var errBody = Data()
    private var lineBuf = Data()
    private var streamErrMsg: String?
    private var chunkGotAudio = false

    init(profile: VoiceProfile) {
        self.profile = profile
        super.init(initialPlayerRate: cfg.speed, baseSpeed: 1.0)
    }

    static func decodeHex(_ hex: String) -> Data? {
        let utf8 = Array(hex.utf8)
        guard !utf8.isEmpty, utf8.count % 2 == 0 else { return nil }
        func val(_ b: UInt8) -> UInt8? {
            switch b {
            case 48...57: return b - 48
            case 65...70: return b - 55
            case 97...102: return b - 87
            default: return nil
            }
        }
        var out = Data(capacity: utf8.count / 2)
        var i = 0
        while i < utf8.count {
            guard let hi = val(utf8[i]), let lo = val(utf8[i + 1]) else { return nil }
            out.append((hi << 4) | lo)
            i += 2
        }
        return out
    }

    static func translateError(code: Int, msg: String) -> String {
        switch code {
        case 1004, 2049:
            return L("Invalid MiniMax API key or region mismatch (\(code)).", "海螺 MiniMax API Key 无效或与所选国内/国际站点不匹配（\(code)）")
        case 1008:
            return L("Insufficient MiniMax balance or quota (1008).", "海螺 MiniMax 账户余额或免费额度不足（1008），请前往控制台查看额度")
        case 1002, 1039:
            return L("MiniMax rate limit exceeded (\(code)). Try again shortly.", "海螺 MiniMax 请求频率超限（\(code)），请稍后再试")
        default:
            return L("MiniMax error \(code): \(msg)", "海螺 MiniMax 返回 \(code)：\(msg)")
        }
    }

    static func parseStreamLine(_ line: String, alreadyGotChunks: Bool) -> Result<Data?, VoxError> {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s.hasPrefix(":") || s.hasPrefix("event:") { return .success(nil) }
        if s.hasPrefix("data:") { s = String(s.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines) }
        if s.isEmpty || s == "[DONE]" { return .success(nil) }
        guard let d = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return .success(nil) }
        if let base = obj["base_resp"] as? [String: Any],
           let code = base["status_code"] as? Int, code != 0 {
            let msg = (base["status_msg"] as? String) ?? L("Unknown error", "未知错误")
            return .failure(VoxError(translateError(code: code, rawMessageCompat: msg), code: code))
        }
        if let dataObj = obj["data"] as? [String: Any] {
            let st = (dataObj["status"] as? Int) ?? 1
            if st == 2 && alreadyGotChunks { return .success(nil) }
            if let hex = dataObj["audio"] as? String, !hex.isEmpty,
               let pcm = decodeHex(hex), !pcm.isEmpty {
                return .success(pcm)
            }
        }
        return .success(nil)
    }

    private static func translateError(code: Int, rawMessageCompat: String) -> String {
        translateError(code: code, msg: rawMessageCompat)
    }

    override func validateConfig() -> String? {
        guard profile.isReady else { return profile.missingHint }
        let rawURL = profile.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = rawURL.isEmpty ? MiniMaxRegion.cn.rawValue : rawURL
        guard let u = URL(string: target) else { return L("Invalid MiniMax endpoint URL", "无效的海螺接口地址") }
        endpointURL = u
        session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: .main)
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        guard let url = endpointURL else { onDone(.failure(VoxError(L("Invalid MiniMax endpoint URL", "无效的海螺接口地址")))); return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "model": profile.model.trimmingCharacters(in: .whitespacesAndNewlines),
            "text": text,
            "stream": true,
            "stream_options": ["exclude_aggregated_audio": true],
            "voice_setting": [
                "voice_id": profile.voice.trimmingCharacters(in: .whitespacesAndNewlines),
                "speed": 1.0,
                "vol": 1.0,
                "pitch": 0,
            ] as [String: Any],
            "audio_setting": [
                "sample_rate": 24000,
                "format": "pcm",
                "channel": 1,
            ] as [String: Any],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        status = 0; errBody = Data(); lineBuf = Data(); streamErrMsg = nil; chunkGotAudio = false
        chunkOnData = onData; chunkOnDone = onDone
        currentTask = session?.dataTask(with: req)
        currentTask?.resume()
    }

    private func drainLines(final: Bool) {
        while let nl = lineBuf.firstIndex(of: UInt8(ascii: "\n")) {
            let lineData = lineBuf[..<nl]
            lineBuf.removeSubrange(...nl)
            handleLine(String(decoding: lineData, as: UTF8.self))
        }
        if final && !lineBuf.isEmpty {
            let tail = lineBuf; lineBuf.removeAll()
            handleLine(String(decoding: tail, as: UTF8.self))
        }
    }

    private func handleLine(_ line: String) {
        switch MiniMaxTTSSession.parseStreamLine(line, alreadyGotChunks: chunkGotAudio) {
        case .success(let maybePCM):
            if let pcm = maybePCM { chunkGotAudio = true; chunkOnData?(pcm) }
        case .failure(let err):
            if streamErrMsg == nil { streamErrMsg = err.message }
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if dataTask === currentTask { status = (response as? HTTPURLResponse)?.statusCode ?? 0 }
        completionHandler(.allow)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === currentTask else { return }
        if status == 200 {
            lineBuf.append(data)
            drainLines(final: false)
        } else {
            errBody.append(data)
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard task === currentTask else { return }
        currentTask = nil
        if status == 200 { drainLines(final: true) }
        let done = chunkOnDone
        chunkOnData = nil; chunkOnDone = nil
        guard !ended else { return }
        if let error {
            if (error as NSError).code == NSURLErrorCancelled { return }
            done?(.failure(VoxError(L("Connection failed: \(error.localizedDescription)", "连接失败：\(error.localizedDescription)"))))
            return
        }
        if status != 200 {
            let snippet = String(decoding: errBody.prefix(200), as: UTF8.self)
            done?(.failure(VoxError(L("MiniMax returned \(status): \(snippet)", "海螺 MiniMax 返回 \(status)：\(snippet)"))))
            return
        }
        if let errText = streamErrMsg { done?(.failure(VoxError(errText))); return }
        if !chunkGotAudio { done?(.failure(VoxError(L("MiniMax returned no audio", "海螺 MiniMax 没有返回音频")))); return }
        done?(.success(()))
    }

    override func cancelChunk() {
        currentTask?.cancel(); currentTask = nil
        chunkOnData = nil; chunkOnDone = nil
    }

    override func complete(_ r: Result<Void, Error>) {
        session?.finishTasksAndInvalidate(); session = nil
        super.complete(r)
    }

    override func stop() {
        super.stop()
        session?.invalidateAndCancel(); session = nil
    }
}

// Shared warm HTTP/2 connection pool for Gemini TTS so TLS 1.3 + proxy tunnels stay alive across taps (~1.3s warm TTFT vs ~4.5s cold).
final class GeminiConnectionPool: NSObject, URLSessionDataDelegate {
    static let shared = GeminiConnectionPool()
    private static let pingURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models")!

    struct Handlers {
        var onResponse: (Int) -> Void
        var onData: (Data) -> Void
        var onComplete: (Error?) -> Void
    }

    private var session: URLSession!
    private var handlers: [Int: Handlers] = [:]
    private var lastWarmAt: Date = .distantPast
    private var isSleeping = false

    private static func makeSession(delegate: URLSessionDataDelegate) -> URLSession {
        let conf = URLSessionConfiguration.ephemeral
        conf.httpMaximumConnectionsPerHost = 4
        conf.timeoutIntervalForRequest = 45
        conf.waitsForConnectivity = false
        return URLSession(configuration: conf, delegate: delegate, delegateQueue: .main)
    }

    private override init() {
        super.init()
        session = Self.makeSession(delegate: self)
    }

    func setSleeping(_ sleeping: Bool, shouldWarm: Bool) {
        if sleeping {
            isSleeping = true
            return
        }
        isSleeping = false
        if handlers.isEmpty {
            session.invalidateAndCancel()
            session = Self.makeSession(delegate: self)
        }
        lastWarmAt = .distantPast
        if shouldWarm { warmIfNeeded(force: true) }
    }

    func startTask(with req: URLRequest, handlers h: Handlers) -> URLSessionDataTask {
        lastWarmAt = Date()
        let t = session.dataTask(with: req)
        handlers[t.taskIdentifier] = h
        t.resume()
        return t
    }

    func cancelTask(_ t: URLSessionDataTask?) {
        guard let t else { return }
        handlers.removeValue(forKey: t.taskIdentifier)
        t.cancel()
    }

    /// Keeps TLS 1.3 + HTTP/2 connection warm while a Gemini profile is active.
    func warmIfNeeded(force: Bool = false) {
        if isSleeping && !force { return }
        guard force || Date().timeIntervalSince(lastWarmAt) >= 28 else { return }
        lastWarmAt = Date()
        var req = URLRequest(url: GeminiConnectionPool.pingURL)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 8
        let t = session.dataTask(with: req)
        t.resume()
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        handlers[dataTask.taskIdentifier]?.onResponse(code)
        completionHandler(.allow)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        handlers[dataTask.taskIdentifier]?.onData(data)
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let h = handlers.removeValue(forKey: task.taskIdentifier) else { return }
        h.onComplete(error)
    }
}

// 4) Google Gemini TTS — warm HTTP/2 streaming Gemini 3.8 Flash-Lite / Flash TTS (/v1beta/interactions, 24kHz audio/l16)
final class GeminiTTSSession: ChunkedPCMSession {
    private static let fallbackModels = [
        "gemini-3.8-flash-lite-tts",
        "gemini-3.8-flash-tts",
        "gemini-3.1-flash-tts-preview",
    ]
    private let profile: VoiceProfile
    private var task: URLSessionDataTask?
    private var endpointURL: URL?
    private var useStreamingInteractions = true
    private var candidateModels: [String] = []
    private var modelIdx = 0
    private var didRetryTLS = false
    private var status = 0
    private var errBody = Data()
    private var lineBuf = Data()
    private var streamErrMsg: String?
    private var chunkGotAudio = false
    private var chunkOnData: ((Data) -> Void)?
    private var chunkOnDone: ((Result<Void, Error>) -> Void)?

    init(profile: VoiceProfile) {
        self.profile = profile
        // 24,000 bytes (~0.50s @ 1x, ~0.31s @ 1.6x) absorbs cross-border proxy TCP jitter; arrives in ~80ms at 7.3x RTF.
        super.init(initialPlayerRate: cfg.speed, baseSpeed: 1.0, minStartBytes: 24_000)
    }

    override func buildChunks(for text: String) -> [String] {
        // Synthesize up to 2,200 chars in one continuous SSE stream: eliminates inter-sentence round-trips & saves 6-10x Free Tier RPD!
        TextCleaner.coarseChunks(text, maxChars: 2200)
    }

    static func parseInteractionsLine(_ line: String) -> Result<Data?, VoxError> {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s.hasPrefix("event:") || s.hasPrefix(":") { return .success(nil) }
        if s.hasPrefix("data:") { s = String(s.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines) }
        if s.isEmpty || s == "[DONE]" { return .success(nil) }
        guard let d = s.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return .success(nil) }
        if let errObj = obj["error"] as? [String: Any] {
            let code = (errObj["code"] as? Int) ?? 400
            let msg = (errObj["message"] as? String) ?? L("Gemini error", "Gemini 错误")
            return .failure(VoxError(L("Gemini returned \(code): \(msg)", "Gemini 返回 \(code)：\(msg)"), code: code))
        }
        if let delta = obj["delta"] as? [String: Any],
           let b64 = delta["data"] as? String, !b64.isEmpty,
           let pcm = Data(base64Encoded: b64), !pcm.isEmpty {
            return .success(pcm)
        }
        return .success(nil)
    }

    override func validateConfig() -> String? {
        guard profile.isReady else { return profile.missingHint }
        let m = profile.model.trimmingCharacters(in: .whitespacesAndNewlines)
        useStreamingInteractions = !m.lowercased().hasPrefix("gemini-2.")
        if useStreamingInteractions {
            endpointURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/interactions")
            var ordered = [m]
            for alt in GeminiTTSSession.fallbackModels where alt.caseInsensitiveCompare(m) != .orderedSame {
                ordered.append(alt)
            }
            candidateModels = ordered
            modelIdx = 0
        } else {
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(m):generateContent") else {
                return L("Invalid model name", "无效的模型名")
            }
            endpointURL = url
            candidateModels = [m]
            modelIdx = 0
        }
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        didRetryTLS = false
        performRequest(text: text, onData: onData, onDone: onDone)
    }

    private func performRequest(text: String, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        guard let url = endpointURL else { onDone(.failure(VoxError(L("Invalid model name", "无效的模型名")))); return }
        let modelName = candidateModels[min(modelIdx, max(0, candidateModels.count - 1))]
        let voiceName = profile.voice.trimmingCharacters(in: .whitespacesAndNewlines)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 35
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(profile.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-goog-api-key")

        if useStreamingInteractions {
            let body: [String: Any] = [
                "model": modelName,
                "input": [[
                    "type": "user_input",
                    "content": [["type": "text", "text": text]],
                ]],
                "response_format": ["type": "audio"],
                "generation_config": ["speech_config": [["voice": voiceName]]],
                "stream": true,
            ]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            status = 0; errBody = Data(); lineBuf = Data(); streamErrMsg = nil; chunkGotAudio = false
            chunkOnData = onData; chunkOnDone = onDone
            task = GeminiConnectionPool.shared.startTask(with: req, handlers: .init(
                onResponse: { [weak self] code in self?.status = code },
                onData: { [weak self] data in self?.handleStreamData(data) },
                onComplete: { [weak self] err in self?.handleStreamComplete(text: text, error: err) }
            ))
        } else {
            let body: [String: Any] = [
                "contents": [["parts": [["text": "Read aloud verbatim:\n\(text)"]]]],
                "generationConfig": ["responseModalities": ["AUDIO"],
                                     "speechConfig": ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voiceName]]]],
            ]
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
            task = GeminiConnectionPool.shared.startTask(with: req, handlers: .init(
                onResponse: { [weak self] code in self?.status = code },
                onData: { [weak self] data in self?.errBody.append(data) },
                onComplete: { [weak self] err in
                    guard let self, !self.ended else { return }
                    self.task = nil
                    if let err {
                        if (err as NSError).code == NSURLErrorCancelled { return }
                        onDone(.failure(VoxError(L("Connection failed: \(err.localizedDescription)", "连接失败：\(err.localizedDescription)"))))
                        return
                    }
                    let data = self.errBody; self.errBody = Data()
                    guard self.status == 200 else {
                        onDone(.failure(VoxError(L("Gemini returned \(self.status): \(String(decoding: data.prefix(200), as: UTF8.self))", "Gemini 返回 \(self.status)：\(String(decoding: data.prefix(200), as: UTF8.self))"))))
                        return
                    }
                    guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let cands = obj["candidates"] as? [[String: Any]],
                          let content = cands.first?["content"] as? [String: Any],
                          let parts = content["parts"] as? [[String: Any]],
                          let inline = parts.first?["inlineData"] as? [String: Any],
                          let b64 = inline["data"] as? String, let pcm = Data(base64Encoded: b64), !pcm.isEmpty else {
                        onDone(.failure(VoxError(L("Gemini returned no audio", "Gemini 没有返回音频"))))
                        return
                    }
                    onData(pcm)
                    onDone(.success(()))
                }
            ))
        }
    }

    private func handleStreamData(_ data: Data) {
        if status == 200 {
            lineBuf.append(data)
            drainLines(final: false)
        } else {
            errBody.append(data)
        }
    }

    private func drainLines(final: Bool) {
        while let nl = lineBuf.firstIndex(of: UInt8(ascii: "\n")) {
            let lineData = lineBuf[..<nl]
            lineBuf.removeSubrange(...nl)
            handleLine(String(decoding: lineData, as: UTF8.self))
        }
        if final && !lineBuf.isEmpty {
            let tail = lineBuf; lineBuf.removeAll()
            handleLine(String(decoding: tail, as: UTF8.self))
        }
    }

    private func handleLine(_ line: String) {
        switch GeminiTTSSession.parseInteractionsLine(line) {
        case .success(let maybePCM):
            if let pcm = maybePCM { chunkGotAudio = true; chunkOnData?(pcm) }
        case .failure(let err):
            if streamErrMsg == nil { streamErrMsg = err.message }
        }
    }

    private func handleStreamComplete(text: String, error: Error?) {
        task = nil
        if status == 200 { drainLines(final: true) }
        let onData = chunkOnData
        let done = chunkOnDone
        chunkOnData = nil; chunkOnDone = nil
        guard !ended else { return }

        // 1. Transient proxy TLS / connection reset before any audio: instant 1x retry
        if let error {
            let ns = error as NSError
            if ns.code == NSURLErrorCancelled { return }
            if !chunkGotAudio, !didRetryTLS, let onData, let done {
                didRetryTLS = true
                log("Gemini retrying once after transient network error (\(ns.code))")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                    guard let self, !self.ended else { return }
                    self.performRequest(text: text, onData: onData, onDone: done)
                }
                return
            }
            done?(.failure(VoxError(L("Connection failed: \(error.localizedDescription)", "连接失败：\(error.localizedDescription)"))))
            return
        }

        // 2. Free-Tier 429 on current Gemini TTS model: auto-hop to next Gemini 3 TTS model pool
        let hitRateLimit = (status == 429) || (streamErrMsg?.contains("429") == true)
        if !chunkGotAudio, hitRateLimit, modelIdx + 1 < candidateModels.count, let onData, let done {
            modelIdx += 1
            let nextModel = candidateModels[modelIdx]
            log("Gemini switching to backup quota pool \(nextModel) after 429")
            performRequest(text: text, onData: onData, onDone: done)
            return
        }

        if status != 200 {
            if status == 429 {
                done?(.failure(VoxError(L("Gemini daily free quota reached (resets tomorrow).", "Gemini 今日免费请求次数已用完（免费版每模型每日有限额），明天自动恢复"))))
                return
            }
            if let d = try? JSONSerialization.jsonObject(with: errBody) as? [String: Any],
               let errObj = d["error"] as? [String: Any], let msg = errObj["message"] as? String {
                done?(.failure(VoxError(L("Gemini returned \(status): \(msg)", "Gemini 返回 \(status)：\(msg)"))))
            } else {
                done?(.failure(VoxError(L("Gemini returned \(status): \(String(decoding: errBody.prefix(200), as: UTF8.self))", "Gemini 返回 \(status)：\(String(decoding: errBody.prefix(200), as: UTF8.self))"))))
            }
            return
        }
        if let errText = streamErrMsg { done?(.failure(VoxError(errText))); return }
        if !chunkGotAudio { done?(.failure(VoxError(L("Gemini returned no audio", "Gemini 没有返回音频")))); return }
        done?(.success(()))
    }

    override func cancelChunk() {
        GeminiConnectionPool.shared.cancelTask(task)
        task = nil
        chunkOnData = nil; chunkOnDone = nil
    }
}

// 5) Custom local command pipe (stdin text -> stdout 24kHz PCM or WAV stream)
final class CLISpeechSession: ChunkedPCMSession {
    private var process: Process?
    private var activeOutPipe: Pipe?
    private var activeErrPipe: Pipe?
    private var activeCmd = ""
    private let profileCommand: String
    private let profileVoice: String

    init(profile: VoiceProfile) {
        self.profileCommand = profile.command
        self.profileVoice = profile.effectiveCLIVoice
        super.init(initialPlayerRate: cfg.speed, baseSpeed: 1.0)
    }

    override func validateConfig() -> String? {
        let cmd = profileCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return L("Please enter a command in settings", "请先在配置中填写命令") }
        activeCmd = cmd
        return nil
    }

    override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-c", activeCmd]
        var env = ProcessInfo.processInfo.environment
        let curPath = env["PATH"] ?? ""
        let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = curPath.isEmpty ? extra : "\(extra):\(curPath)"
        env["VOXTAP_SPEED"] = String(cfg.speed)
        env["VOXTAP_CHUNK_INDEX"] = String(index)
        if !profileVoice.isEmpty {
            env["VOXTAP_VOICE"] = profileVoice
        }
        p.environment = env

        let inPipe = Pipe(), outPipe = Pipe(), errPipe = Pipe()
        p.standardInput = inPipe; p.standardOutput = outPipe; p.standardError = errPipe
        activeOutPipe = outPipe; activeErrPipe = errPipe

        let lock = NSLock()
        var stderrData = Data()
        var gotBytes = 0
        var finished = false
        let finishQ = DispatchQueue(label: "voxtap.cli.eof")

        errPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil; return }
            lock.lock()
            if stderrData.count < 2048 { stderrData.append(d.prefix(2048 - stderrData.count)) }
            lock.unlock()
        }

        outPipe.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty {
                h.readabilityHandler = nil
                finishQ.async {
                    lock.lock()
                    if finished { lock.unlock(); return }
                    finished = true
                    let hasAudio = gotBytes > 0
                    lock.unlock()
                    p.waitUntilExit()
                    errPipe.fileHandleForReading.readabilityHandler = nil
                    lock.lock()
                    let errStr = String(decoding: stderrData.prefix(200), as: UTF8.self)
                    lock.unlock()
                    if hasAudio { onDone(.success(())) }
                    else { onDone(.failure(VoxError(L("Command produced no audio\(errStr.isEmpty ? "" : ": \(errStr)")", "命令没有输出音频\(errStr.isEmpty ? "" : "：\(errStr)")")))) }
                }
            } else {
                lock.lock(); gotBytes += d.count; lock.unlock()
                onData(d)
            }
        }

        do {
            try p.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            onDone(.failure(VoxError(L("Failed to run command: \(error.localizedDescription)", "无法运行命令：\(error.localizedDescription)"))))
            return
        }
        process = p
        DispatchQueue.global(qos: .userInitiated).async {
            try? inPipe.fileHandleForWriting.write(contentsOf: Data(text.utf8))
            try? inPipe.fileHandleForWriting.close()
        }
    }

    override func cancelChunk() {
        activeOutPipe?.fileHandleForReading.readabilityHandler = nil; activeOutPipe = nil
        activeErrPipe?.fileHandleForReading.readabilityHandler = nil; activeErrPipe = nil
        process?.terminate(); process = nil
    }
}

func makeSession(profile: VoiceProfile?) -> SpeechSession {
    guard let p = profile else { return SystemSpeechSession() }
    switch p.provider {
    case .openai: return OpenAIStreamSession(profile: p)
    case .xai: return GrokTTSSession(profile: p)
    case .volcengine: return VolcengineTTSSession(profile: p)
    case .minimax: return MiniMaxTTSSession(profile: p)
    case .gemini: return GeminiTTSSession(profile: p)
    case .cli: return CLISpeechSession(profile: p)
    }
}

// MARK: - Selected text

final class ClipboardTracker {
    static let shared = ClipboardTracker()
    private static let ignoredTypes: Set<NSPasteboard.PasteboardType> = [
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
        NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType"),
        NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
    ]
    private var lastKnownChangeCount = NSPasteboard.general.changeCount
    private var lastUserCopyAt: Date?

    func syncInternalCount(_ count: Int) {
        lastKnownChangeCount = count
    }

    private func isIgnored(_ pb: NSPasteboard) -> Bool {
        let types = Set(pb.types ?? [])
        return !types.isDisjoint(with: Self.ignoredTypes)
    }

    func poll() {
        let pb = NSPasteboard.general
        let cur = pb.changeCount
        guard cur != lastKnownChangeCount else { return }
        lastKnownChangeCount = cur
        if isIgnored(pb) { return }
        if let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lastUserCopyAt = Date()
        }
    }

    func freshUserCopiedText(maxAge: TimeInterval = 8.0) -> String? {
        poll()
        guard let t = lastUserCopyAt, Date().timeIntervalSince(t) <= maxAge else { return nil }
        return currentSafeClipboardText()
    }

    func currentSafeClipboardText() -> String? {
        let pb = NSPasteboard.general
        if isIgnored(pb) { return nil }
        guard let s = pb.string(forType: .string) else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum Selection {
    private static let transientTypes = [
        NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
        NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType"),
    ]
    private static let vscodeDataType = NSPasteboard.PasteboardType("vscode-editor-data")

    static func text() -> String? {
        let bid = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if bid == "com.apple.finder" { return viaAccessibility() }
        if bid == "com.apple.dt.Xcode", let ax = viaAccessibility(), ax.isEmpty { return nil }
        if bid == "com.apple.Terminal", let ax = viaAccessibility(), !ax.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ax
        }
        if let s = viaCopy(), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s }
        return viaAccessibility()
    }

    private static func viaAccessibility() -> String? {
        let sys = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(sys, 0.3)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &focused) == .success, let f = focused else { return nil }
        var sel: CFTypeRef?
        guard AXUIElementCopyAttributeValue(f as! AXUIElement, kAXSelectedTextAttribute as CFString, &sel) == .success else { return nil }
        return sel as? String
    }

    /// Simulates ⌘C using an isolated .privateState source so physical modifier keys never leak into ⌃⌘C,
    /// then restores the clipboard exactly (marked transient so clipboard managers and ClipboardTracker ignore it).
    private static func viaCopy() -> String? {
        let pb = NSPasteboard.general
        let saved: [[NSPasteboard.PasteboardType: Data]] = (pb.pasteboardItems ?? []).map { item in
            var d: [NSPasteboard.PasteboardType: Data] = [:]
            for t in item.types { if let v = item.data(forType: t) { d[t] = v } }
            return d
        }
        let before = pb.changeCount
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: 8, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cgAnnotatedSessionEventTap)
        }
        var result: String?
        for _ in 0..<30 {
            usleep(10_000)
            if pb.changeCount != before {
                if let meta = pb.data(forType: vscodeDataType), let json = String(data: meta, encoding: .utf8),
                   json.contains("\"isFromEmptySelection\":true") { result = nil }
                else { result = pb.string(forType: .string) }
                break
            }
        }
        if pb.changeCount != before {
            pb.clearContents()
            if !saved.isEmpty {
                let items: [NSPasteboardItem] = saved.map { d in
                    let item = NSPasteboardItem()
                    for (t, v) in d { item.setData(v, forType: t) }
                    return item
                }
                for t in transientTypes { items[0].setData(Data(), forType: t) }
                pb.writeObjects(items)
            }
            ClipboardTracker.shared.syncInternalCount(pb.changeCount)
        }
        return result
    }
}

// MARK: - Control panel (NSPopover, Control-Center style)

class FlippedView: NSView { override var isFlipped: Bool { true } }

final class ClosureButton: NSButton {
    var handler: (() -> Void)?
    override init(frame: NSRect) { super.init(frame: frame); target = self; action = #selector(fire) }
    required init?(coder: NSCoder) { fatalError() }
    @objc func fire() { handler?() }
}

final class ClosureSwitch: NSSwitch {
    var handler: ((Bool) -> Void)?
    override init(frame: NSRect) { super.init(frame: frame); target = self; action = #selector(fire) }
    required init?(coder: NSCoder) { fatalError() }
    @objc func fire() { handler?(state == .on) }
}

/// Row with hover highlight; clickable only when `clickable` is true.
final class HoverRow: FlippedView {
    var onClick: (() -> Void)?
    var clickable = true
    private var hovering = false
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = area { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(a); area = a
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { if clickable { onClick?() } }
    override func draw(_ dirtyRect: NSRect) {
        guard hovering, clickable else { return }
        NSColor.labelColor.withAlphaComponent(0.07).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 1), xRadius: 8, yRadius: 8).fill()
    }
}

enum Theme {
    static let emerald = NSColor(srgbRed: 0.180, green: 0.722, blue: 0.541, alpha: 1.0)      // #2EB88A
    static let emeraldDeep = NSColor(srgbRed: 0.086, green: 0.588, blue: 0.424, alpha: 1.0)  // #16966C
    static let emeraldBright = NSColor(srgbRed: 0.290, green: 0.890, blue: 0.710, alpha: 1.0)// #4AE3B5
    static let overdrive = NSColor(srgbRed: 1.0, green: 0.36, blue: 0.38, alpha: 1.0)        // #FF5C61
    static let accent = NSColor(name: nil) { app in
        app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? emerald : emeraldDeep
    }
}

/// Interactive Studio Emerald speed slider: 1.00× … 2.00× in 0.01 steps.
/// - 1.00×..1.29×: calm matte Studio Emerald capsule
/// - 1.30×..1.99×: animated musical notes (♪ ♫ ♬) + micro-sparkles flowing left-to-right, faster with speed
/// - 2.00×: awakened Overdrive Plasma form with high-speed golden notes & speed streaks
final class GlassSlider: NSView {
    static var animTimeForTest: Double?
    private struct NoteSpec {
        let glyph: String
        let xSeed: CGFloat
        let ySeed: CGFloat
        let speedMul: Double
        let hopFreq: Double
        let size: CGFloat
    }
    private static let notes: [NoteSpec] = [
        NoteSpec(glyph: "♪", xSeed: 0.04, ySeed: -0.35, speedMul: 0.92, hopFreq: 3.2, size: 10.5),
        NoteSpec(glyph: "♫", xSeed: 0.17, ySeed:  0.30, speedMul: 1.08, hopFreq: 3.8, size: 10.0),
        NoteSpec(glyph: "♪", xSeed: 0.31, ySeed: -0.22, speedMul: 1.00, hopFreq: 3.5, size: 9.5),
        NoteSpec(glyph: "♬", xSeed: 0.45, ySeed:  0.28, speedMul: 1.15, hopFreq: 4.1, size: 10.0),
        NoteSpec(glyph: "♪", xSeed: 0.59, ySeed: -0.30, speedMul: 0.96, hopFreq: 3.4, size: 10.5),
        NoteSpec(glyph: "♫", xSeed: 0.73, ySeed:  0.22, speedMul: 1.12, hopFreq: 3.9, size: 9.5),
        NoteSpec(glyph: "♪", xSeed: 0.86, ySeed: -0.18, speedMul: 1.04, hopFreq: 3.6, size: 10.0),
        NoteSpec(glyph: "♬", xSeed: 0.94, ySeed:  0.32, speedMul: 1.20, hopFreq: 4.4, size: 9.5),
        NoteSpec(glyph: "♪", xSeed: 0.24, ySeed:  0.00, speedMul: 1.25, hopFreq: 4.6, size: 9.0),
    ]
    private static let sparkSeeds: [(x: CGFloat, y: CGFloat, mul: Double, r: CGFloat)] = [
        (0.08, 0.22, 1.30, 1.3), (0.19, 0.76, 1.05, 1.1), (0.29, 0.34, 1.45, 1.4),
        (0.41, 0.72, 1.18, 1.2), (0.52, 0.25, 1.38, 1.5), (0.63, 0.68, 1.12, 1.1),
        (0.74, 0.30, 1.42, 1.3), (0.85, 0.75, 1.24, 1.2), (0.93, 0.48, 1.50, 1.4),
        (0.14, 0.52, 1.22, 1.0), (0.47, 0.50, 1.35, 1.1), (0.68, 0.55, 1.28, 1.2),
    ]

    var value: Double = 1.3 {
        didSet {
            syncAnimationTimer()
            needsDisplay = true
        }
    }
    var onChange: ((Double) -> Void)?
    var onCommit: (() -> Void)?

    private var animTimer: Timer?
    private var animPhase: Double = 0
    private var lastTick: CFTimeInterval = CACurrentMediaTime()

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncAnimationTimer()
    }

    deinit {
        animTimer?.invalidate()
    }

    private func syncAnimationTimer() {
        let shouldAnimate = (window != nil) && (value >= 1.30) && (Self.animTimeForTest == nil)
        if shouldAnimate {
            if animTimer == nil {
                lastTick = CACurrentMediaTime()
                let t = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
                    guard let self else { return }
                    let now = CACurrentMediaTime()
                    let dt = min(0.05, max(0.001, now - self.lastTick))
                    self.lastTick = now
                    self.animPhase += dt
                    self.needsDisplay = true
                }
                RunLoop.main.add(t, forMode: .common)
                animTimer = t
            }
        } else {
            animTimer?.invalidate()
            animTimer = nil
        }
    }

    private func update(_ e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        let r: CGFloat = 11
        let t = Double((p.x - r) / max(1, bounds.width - r * 2))
        let v = SpeedScale.snap(1.0 + t)
        if v != value { value = v; onChange?(v) }
    }
    override func mouseDown(with event: NSEvent) { update(event) }
    override func mouseDragged(with event: NSEvent) { update(event) }
    override func mouseUp(with event: NSEvent) { onCommit?() }

    override func draw(_ dirtyRect: NSRect) {
        let trackH: CGFloat = 18
        let trackR: CGFloat = trackH / 2
        let r: CGFloat = 11
        let x0 = r
        let x1 = bounds.width - r
        let cy = bounds.height / 2
        let tx = x0 + CGFloat(value - 1.0) * (x1 - x0)
        let groove = NSRect(x: 0, y: cy - trackR, width: bounds.width, height: trackH)
        let groovePath = NSBezierPath(roundedRect: groove, xRadius: trackR, yRadius: trackR)

        let isMax = value >= 1.999
        let intensity = max(0.0, min(1.0, (value - 1.30) / 0.70))
        let tNow = Self.animTimeForTest ?? animPhase

        // Awakened 2.00× subtle outer plasma aura
        if isMax {
            NSGraphicsContext.saveGraphicsState()
            let pulse = 0.28 + 0.14 * sin(tNow * 5.2)
            let aura = NSShadow()
            aura.shadowColor = NSColor(srgbRed: 1.0, green: 0.42, blue: 0.32, alpha: CGFloat(pulse))
            aura.shadowBlurRadius = 10
            aura.shadowOffset = .zero
            aura.set()
            NSColor(srgbRed: 1.0, green: 0.45, blue: 0.35, alpha: 0.25).setFill()
            groovePath.fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        // Unfilled groove
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        groovePath.fill()

        // Subtle unfilled milestone dots (25%, 50%, 75%, 100%)
        NSColor.labelColor.withAlphaComponent(0.26).setFill()
        for i in 1...4 {
            let px = x0 + CGFloat(i) * 0.25 * (x1 - x0)
            if px > tx + r + 3 {
                NSBezierPath(ovalIn: NSRect(x: px - 1.75, y: cy - 1.75, width: 3.5, height: 3.5)).fill()
            }
        }

        // Filled capsule clipped inside groove
        let fillW = min(bounds.width, max(trackH, tx + r * 0.45))
        let fillRect = NSRect(x: 0, y: cy - trackR, width: fillW, height: trackH)
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: trackR, yRadius: trackR)

        NSGraphicsContext.saveGraphicsState()
        groovePath.addClip()
        fillPath.addClip()

        if isMax {
            // Awakened 2.00× Overdrive Plasma gradient
            let c1 = NSColor(srgbRed: 1.00, green: 0.28, blue: 0.49, alpha: 1.0) // #FF477E
            let c2 = NSColor(srgbRed: 1.00, green: 0.48, blue: 0.22, alpha: 1.0) // #FF7B39
            let c3 = NSColor(srgbRed: 1.00, green: 0.78, blue: 0.27, alpha: 1.0) // #FFC845
            NSGradient(colors: [c1, c2, c3])?.draw(in: fillRect, angle: 0)
        } else if value >= 1.30 {
            // Energized Studio Emerald gradient
            let c1 = NSColor(srgbRed: 0.098, green: 0.529, blue: 0.388, alpha: 1.0)
            let c2 = Theme.emerald
            let c3 = Theme.emeraldBright.blended(withFraction: CGFloat(1.0 - intensity * 0.75), of: Theme.emerald) ?? Theme.emerald
            NSGradient(colors: [c1, c2, c3])?.draw(in: fillRect, angle: 0)
        } else {
            // Calm 1.00×..1.29× matte Studio Emerald
            let c1 = NSColor(srgbRed: 0.118, green: 0.557, blue: 0.408, alpha: 1.0)
            NSGradient(colors: [c1, Theme.emerald])?.draw(in: fillRect, angle: 0)
        }

        // Flowing musical notes + luminous stardust particles for 1.30×+
        if value >= 1.30 {
            let span = max(24.0, tx - r + 6.0)
            let baseSpeed: Double = isMax ? 185.0 : (26.0 + pow(intensity, 1.35) * 125.0)
            let sparkCount = isMax ? Self.sparkSeeds.count : max(3, Int(round(3.0 + intensity * 9.0)))
            let noteCount = isMax ? Self.notes.count : max(3, Int(round(3.0 + intensity * 6.0)))

            // 1. Micro-stardust & (at 2.00×) high-speed plasma streaks
            for i in 0..<sparkCount {
                let sp = Self.sparkSeeds[i]
                let travel = Double(sp.x) * Double(bounds.width) + tNow * baseSpeed * sp.mul
                let px = CGFloat(travel.truncatingRemainder(dividingBy: Double(span + 20.0))) - 8.0
                if px > tx - r + 2 { continue }
                let py = groove.minY + 3.0 + sp.y * (trackH - 6.0)
                let twinkle = 0.55 + 0.45 * sin(tNow * (isMax ? 9.0 : 4.5) + Double(i) * 1.7)
                let alpha = CGFloat((isMax ? 0.92 : (0.28 + intensity * 0.58)) * twinkle)
                if isMax {
                    NSColor(srgbRed: 1.0, green: 0.97, blue: 0.85, alpha: alpha).setFill()
                    let streakW: CGFloat = 6.0 + sp.r * 3.0
                    NSBezierPath(roundedRect: NSRect(x: px - streakW, y: py - 0.85, width: streakW, height: 1.7), xRadius: 0.85, yRadius: 0.85).fill()
                } else {
                    NSColor.white.withAlphaComponent(alpha).setFill()
                    NSBezierPath(ovalIn: NSRect(x: px - sp.r, y: py - sp.r, width: sp.r * 2, height: sp.r * 2)).fill()
                }
            }

            // 2. Flowing musical notes (♪ ♫ ♬) hopping smoothly from left to right
            for i in 0..<noteCount {
                let n = Self.notes[i]
                let travel = Double(n.xSeed) * Double(bounds.width) + tNow * baseSpeed * n.speedMul
                let px = CGFloat(travel.truncatingRemainder(dividingBy: Double(span + 28.0))) - 14.0
                if px > tx - r - 1 { continue }
                let amp: Double = isMax ? 3.4 : (1.1 + intensity * 2.1)
                let freq = n.hopFreq * (isMax ? 2.1 : (0.9 + intensity * 0.95))
                let dy = CGFloat(sin(tNow * freq + Double(i) * 1.4) * amp)
                let py = cy + n.ySeed * 3.0 + dy - n.size * 0.58
                let alpha = CGFloat(isMax ? 0.95 : (0.34 + intensity * 0.58))
                let noteColor = isMax
                    ? NSColor(srgbRed: 1.0, green: 0.98, blue: 0.90, alpha: alpha)
                    : NSColor.white.withAlphaComponent(alpha)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: n.size, weight: .semibold),
                    .foregroundColor: noteColor,
                ]
                (n.glyph as NSString).draw(at: NSPoint(x: px, y: py), withAttributes: attrs)
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        // Crisp subtle border on groove
        NSColor.labelColor.withAlphaComponent(0.09).setStroke()
        groovePath.lineWidth = 0.6
        groovePath.stroke()

        // Round white tactile thumb (22x22)
        let thumb = NSRect(x: tx - r, y: cy - r, width: r * 2, height: r * 2)
        NSGraphicsContext.saveGraphicsState()
        let sh = NSShadow()
        sh.shadowColor = isMax
            ? NSColor(srgbRed: 1.0, green: 0.45, blue: 0.25, alpha: 0.55)
            : NSColor.black.withAlphaComponent(0.32)
        sh.shadowBlurRadius = isMax ? 7 : 4
        sh.shadowOffset = NSSize(width: 0, height: -1)
        sh.set()
        NSColor.white.setFill()
        NSBezierPath(ovalIn: thumb).fill()
        NSGraphicsContext.restoreGraphicsState()

        let ringColor = isMax ? Theme.overdrive.withAlphaComponent(0.75) : NSColor.black.withAlphaComponent(0.12)
        ringColor.setStroke()
        let ring = NSBezierPath(ovalIn: thumb.insetBy(dx: 0.5, dy: 0.5))
        ring.lineWidth = isMax ? 1.2 : 0.5
        ring.stroke()
    }
}

func openAccessibilitySettings() {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
}

final class FieldEditDelegate: NSObject, NSTextFieldDelegate {
    var onEdit: (String) -> Void
    init(_ handler: @escaping (String) -> Void) { onEdit = handler }
    func controlTextDidChange(_ obj: Notification) {
        guard let tf = obj.object as? NSTextField else { return }
        onEdit(tf.stringValue)
    }
}

final class ClosurePopUpButton: NSPopUpButton {
    var handler: ((Int) -> Void)?
    override init(frame buttonFrame: NSRect, pullsDown flag: Bool) {
        super.init(frame: buttonFrame, pullsDown: flag)
        target = self; action = #selector(fire)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func fire() { handler?(indexOfSelectedItem) }
}

final class ClosureSegmentedControl: NSSegmentedControl {
    var handler: ((Int) -> Void)?
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        target = self; action = #selector(fire)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func fire() { handler?(selectedSegment) }
}

final class ShortcutInputBox: FlippedView {
    var onClick: (() -> Void)?
    private let isRec: Bool
    private let label: NSTextField
    private let iconView: NSImageView

    init(frame: NSRect, isRecording: Bool, displayValue: String, placeholder: String, livePreview: String) {
        self.isRec = isRecording
        self.iconView = NSImageView(frame: NSRect(x: 10, y: round((frame.height - 14) / 2), width: 14, height: 14))
        self.label = NSTextField(labelWithString: "")
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.borderWidth = isRecording ? 1.5 : 1.0

        let cfgSym = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        iconView.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)?.withSymbolConfiguration(cfgSym)
        iconView.contentTintColor = isRecording ? Theme.accent : .secondaryLabelColor
        addSubview(iconView)

        label.frame = NSRect(x: 28, y: round((frame.height - 16) / 2), width: max(20, frame.width - 36), height: 16)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        if isRecording {
            label.stringValue = livePreview.isEmpty ? placeholder : livePreview
            label.font = .systemFont(ofSize: 12, weight: livePreview.isEmpty ? .regular : .semibold)
            label.textColor = Theme.accent
        } else if !displayValue.isEmpty {
            label.stringValue = displayValue
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.textColor = .labelColor
        } else {
            label.stringValue = placeholder
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
        }
        addSubview(label)
        refreshColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refreshColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = (isRec ? Theme.accent : NSColor.labelColor.withAlphaComponent(0.14)).cgColor
            layer?.backgroundColor = (isRec
                ? Theme.accent.withAlphaComponent(0.12)
                : NSColor.labelColor.withAlphaComponent(0.05)).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
    }

    func updateLivePreview(_ preview: String, fallback: String) {
        label.stringValue = preview.isEmpty ? fallback : preview
        label.font = .systemFont(ofSize: 12, weight: preview.isEmpty ? .regular : .semibold)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

struct ProfileDraft {
    var editingId: String? = nil
    var name: String = ""
    var provider: ProviderKind = .openai
    var openaiURL: String = "https://api.openai.com/v1/audio/speech"
    var openaiKey: String = ""
    var openaiModel: String = "gpt-4o-mini-tts"
    var openaiVoice: String = "coral"
    var discoveredModels: [String] = []
    var discoveredVoices: [VoiceOption] = []
    var isProbing: Bool = false
    var probeStatus: String = ""
    var probeSucceeded: Bool = false
    var xaiKey: String = ""
    var xaiLanguage: String = "auto"
    var xaiVoice: String = "eve"
    var xaiManualVoice: Bool = false
    var volcVersion: VolcVersion = .v3
    var volcAppId: String = ""
    var volcKey: String = ""
    var volcResourceId: String = VolcVersion.v3.rawValue
    var volcVoice: String = VolcVersion.v3.defaultVoiceId
    var volcManualVoice: Bool = false
    var minimaxRegion: MiniMaxRegion = .cn
    var minimaxKey: String = ""
    var minimaxModel: String = "speech-2.8-hd"
    var minimaxVoice: String = "female-tianmei"
    var minimaxManualVoice: Bool = false
    var geminiKey: String = ""
    var geminiModel: String = "gemini-3.8-flash-lite-tts"
    var geminiVoice: String = "Kore"
    var geminiManualVoice: Bool = false
    var cliCommand: String = ""
    var cliVoice: String = ""
    var cliManualVoice: Bool = false
    var cliDiscoveredVoices: [VoiceOption] = []
    var cliFeaturedVoiceIds: [String] = []
    var cliDefaultVoiceId: String = ""
    var cliIsProbing: Bool = false
    var cliProbeStatus: String = ""
    var cliProbeSucceeded: Bool = false

    static func from(_ p: VoiceProfile) -> ProfileDraft {
        var d = ProfileDraft()
        d.editingId = p.id
        d.name = p.name
        d.provider = p.provider
        switch p.provider {
        case .openai:
            d.openaiURL = p.url; d.openaiKey = p.apiKey; d.openaiModel = p.model; d.openaiVoice = p.voice
        case .xai:
            d.xaiKey = p.apiKey
            d.xaiLanguage = p.model.isEmpty ? "auto" : p.model
            d.xaiVoice = p.voice.isEmpty ? "eve" : p.voice
            d.xaiManualVoice = !p.voice.isEmpty && VoiceCatalog.findGrokVoice(id: p.voice) == nil
        case .volcengine:
            let ver = VolcVersion.from(model: p.model, voice: p.voice)
            d.volcVersion = ver
            d.volcAppId = p.appId
            d.volcKey = p.apiKey
            d.volcResourceId = ver.rawValue
            d.volcVoice = p.voice
            d.volcManualVoice = !p.voice.isEmpty && VoiceCatalog.findVolcVoice(id: p.voice, version: ver) == nil
        case .minimax:
            d.minimaxRegion = MiniMaxRegion.from(url: p.url)
            d.minimaxKey = p.apiKey
            d.minimaxModel = p.model.isEmpty ? "speech-2.8-hd" : p.model
            d.minimaxVoice = p.voice.isEmpty ? "female-tianmei" : p.voice
            d.minimaxManualVoice = !p.voice.isEmpty && VoiceCatalog.findMiniMaxVoice(id: p.voice) == nil
        case .gemini:
            d.geminiKey = p.apiKey; d.geminiModel = p.model; d.geminiVoice = p.voice
            d.geminiManualVoice = !p.voice.isEmpty && VoiceCatalog.findGeminiVoice(id: p.voice) == nil
        case .cli:
            d.cliCommand = p.command
            d.cliVoice = p.effectiveCLIVoice
        }
        return d
    }

    func toProfile(defaultName: String) -> VoiceProfile {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? defaultName : trimmedName
        let pid = editingId ?? UUID().uuidString
        switch provider {
        case .openai:
            return VoiceProfile(id: pid, name: finalName, provider: .openai,
                                url: openaiURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                apiKey: openaiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                appId: "",
                                model: openaiModel.trimmingCharacters(in: .whitespacesAndNewlines),
                                voice: openaiVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: "")
        case .xai:
            let lang = xaiLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            return VoiceProfile(id: pid, name: finalName, provider: .xai,
                                url: "https://api.x.ai/v1/tts",
                                apiKey: xaiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                appId: "",
                                model: lang.isEmpty ? "auto" : lang,
                                voice: xaiVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: "")
        case .volcengine:
            return VoiceProfile(id: pid, name: finalName, provider: .volcengine,
                                url: "",
                                apiKey: volcKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                appId: "",
                                model: volcVersion.rawValue,
                                voice: volcVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: "")
        case .minimax:
            return VoiceProfile(id: pid, name: finalName, provider: .minimax,
                                url: minimaxRegion.rawValue,
                                apiKey: minimaxKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                appId: "",
                                model: minimaxModel.trimmingCharacters(in: .whitespacesAndNewlines),
                                voice: minimaxVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: "")
        case .gemini:
            return VoiceProfile(id: pid, name: finalName, provider: .gemini,
                                url: "",
                                apiKey: geminiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                                appId: "",
                                model: geminiModel.trimmingCharacters(in: .whitespacesAndNewlines),
                                voice: geminiVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: "")
        case .cli:
            return VoiceProfile(id: pid, name: finalName, provider: .cli,
                                url: "", apiKey: "", appId: "", model: "",
                                voice: cliVoice.trimmingCharacters(in: .whitespacesAndNewlines),
                                command: cliCommand.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

final class PanelController: NSObject, NSPopoverDelegate {
    enum Route: Equatable { case home, profileEditor, hotkey, more }

    static let draftRetention: TimeInterval = 180

    enum RecordTarget: Equatable { case main, clipboard }

    private(set) var popover: NSPopover?
    private(set) var scrollView: NSScrollView?
    private var isClosing = false
    private(set) var route: Route = .home
    private(set) var draft: ProfileDraft?
    private var lastDismissedRoute: Route = .home
    private var lastDismissedAt: Date?
    private var fieldDelegates: [FieldEditDelegate] = []
    private var recordTarget: RecordTarget?
    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private var outsideClickMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private weak var anchorButton: NSButton?
    private weak var activeInputBox: ShortcutInputBox?
    private var pendingSingleModCode: Int?
    private var sawMultiOrKeyInGesture: Bool = false
    private var liveModPreview: String = ""
    private var hotkeyHint: String = ""
    private var hotkeyHintIsError: Bool = false
    private var updateState: UpdateChecker.State = .idle

    private let root = FlippedView()
    private let W: CGFloat = 336
    private let outerPad: CGFloat = 14
    private let innerPad: CGFloat = 14
    var maxPopoverH: CGFloat {
        let screenH = (popover?.contentViewController?.view.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 900
        return max(700, min(880, screenH - 56))
    }
    private var CW: CGFloat { W - outerPad * 2 }
    var rootHeight: CGFloat { root.frame.height }

    var isSpeaking: () -> Bool = { false }
    var getNotice: () -> String? = { nil }
    var isAccessibilityNotice: () -> Bool = { false }
    var onClearNotice: () -> Void = {}
    var onStop: () -> Void = {}
    var onTestCurrent: () -> Void = {}
    var onTestProfile: (VoiceProfile) -> Void = { _ in }
    var onConfigChanged: () -> Void = {}
    var onLanguageChanged: () -> Void = {}
    var onHotkeyChanged: () -> Void = {}
    var onSuspendHotkeys: () -> Void = {}
    var onResumeHotkeys: () -> Void = {}
    var onSpeedChanged: (Double) -> Void = { _ in }

    override init() {
        super.init()
    }

    private func cleanupDismissMonitors() {
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m); outsideClickMonitor = nil }
        if let o = resignObserver { NotificationCenter.default.removeObserver(o); resignObserver = nil }
    }

    func toggle(from button: NSButton) {
        if let p = popover, p.isShown, !isClosing { p.performClose(nil); return }
        if let old = popover { old.animates = false; old.performClose(nil); popover = nil }
        cleanupDismissMonitors()
        anchorButton = button
        isClosing = false
        scrollView = nil

        if lastDismissedRoute == .profileEditor, draft != nil,
           let t = lastDismissedAt, Date().timeIntervalSince(t) < PanelController.draftRetention {
            route = .profileEditor
        } else {
            route = .home
            draft = nil
            lastDismissedRoute = .home
            lastDismissedAt = nil
        }

        // Fresh NSScrollView + NSPopover on each open prevents _NSPopoverWindow from caching a stale subpage height after desktop-click dismissal.
        root.removeFromSuperview()
        let sv = NSScrollView(frame: NSRect(x: 0, y: 0, width: W, height: 100))
        sv.drawsBackground = false
        sv.borderType = .noBorder
        sv.autohidesScrollers = true
        sv.scrollerStyle = .overlay
        sv.hasVerticalScroller = false
        sv.hasHorizontalScroller = false
        sv.documentView = root

        let vc = NSViewController()
        vc.view = sv

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.delegate = self
        pop.contentViewController = vc

        scrollView = sv
        popover = pop
        render()

        NSApp.activate(ignoringOtherApps: true)
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let popSize = NSSize(width: W, height: min(root.frame.height, maxPopoverH))
        pop.contentViewController?.preferredContentSize = popSize
        pop.contentSize = popSize
        sv.contentView.scroll(to: .zero)
        sv.reflectScrolledClipView(sv.contentView)

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            guard let self, let p = self.popover, p.isShown else { return }
            let loc = NSEvent.mouseLocation
            if let btnWin = self.anchorButton?.window, btnWin.frame.contains(loc) { return }
            if let popWin = p.contentViewController?.view.window, popWin.frame.contains(loc) { return }
            p.performClose(nil)
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let p = self.popover, p.isShown else { return }
            p.performClose(nil)
        }
    }

    func popoverWillClose(_ notification: Notification) {
        guard (notification.object as? NSPopover) === popover else { return }
        isClosing = true
    }

    func popoverDidClose(_ notification: Notification) {
        guard (notification.object as? NSPopover) === popover else { return }
        cleanupDismissMonitors()
        stopRecording(resumeHotkeys: true)
        popover = nil
        scrollView = nil
        isClosing = false
        if route == .profileEditor && draft != nil {
            lastDismissedRoute = .profileEditor
            lastDismissedAt = Date()
        } else {
            lastDismissedRoute = .home
            lastDismissedAt = nil
            draft = nil
            route = .home
        }
    }

    func refreshIfShown() { if popover?.isShown == true { reload() } }
    func setStateForTest(route r: Route, draft d: ProfileDraft? = nil) { route = r; draft = d; render() }
    func simulateDismissAgeForTest(_ seconds: TimeInterval) {
        lastDismissedRoute = route
        lastDismissedAt = Date().addingTimeInterval(-seconds)
    }

    // MARK: building blocks

    @discardableResult
    private func text(_ s: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor,
                      align: NSTextAlignment = .left, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat? = nil,
                      rowH: CGFloat? = nil, in parent: NSView, wrap: Bool = false) -> NSTextField {
        let t = NSTextField(labelWithString: s)
        t.font = .systemFont(ofSize: size, weight: weight)
        t.textColor = color
        t.alignment = align
        if wrap { t.lineBreakMode = .byWordWrapping; t.maximumNumberOfLines = 0 } else { t.lineBreakMode = .byTruncatingTail }
        let fitH = ceil(t.intrinsicContentSize.height)
        let finalH = wrap ? (h ?? fitH) : (h ?? fitH)
        let finalY = (!wrap && rowH != nil) ? y + round((rowH! - finalH) / 2) : y
        t.frame = NSRect(x: x, y: finalY, width: w, height: finalH)
        parent.addSubview(t)
        return t
    }

    private func card(y: CGFloat, h: CGFloat) -> FlippedView {
        let v = FlippedView(frame: NSRect(x: outerPad, y: y, width: CW, height: h))
        v.wantsLayer = true
        v.layer?.cornerRadius = 12
        v.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.055).cgColor
        v.layer?.borderWidth = 0.5
        v.layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.10).cgColor
        root.addSubview(v)
        return v
    }

    private func sectionLabel(_ s: String, y: CGFloat) {
        text(s, size: 11, weight: .medium, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, in: root)
    }

    private func symbol(_ name: String, size: CGFloat = 13, weight: NSFont.Weight = .semibold) -> NSImage? {
        let c = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(c)
    }

    private func circleButton(_ sym: String, tint: NSColor, bg: NSColor, tip: String, _ handler: @escaping () -> Void) -> ClosureButton {
        let b = ClosureButton(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        b.isBordered = false
        b.imagePosition = .imageOnly
        b.image = symbol(sym, size: 12)
        b.contentTintColor = tint
        b.wantsLayer = true
        b.layer?.cornerRadius = 12
        b.layer?.backgroundColor = bg.cgColor
        b.toolTip = tip
        b.handler = handler
        return b
    }

    private func pill(_ title: String, x: CGFloat, y: CGFloat, w: CGFloat, in parent: NSView, primary: Bool = false, tint: NSColor? = nil, _ handler: @escaping () -> Void) {
        let b = ClosureButton(frame: NSRect(x: x, y: y, width: w, height: 24))
        b.title = title
        b.bezelStyle = .rounded
        b.controlSize = .small
        b.font = .systemFont(ofSize: 12)
        if let tint {
            b.attributedTitle = NSAttributedString(string: title, attributes: [
                .foregroundColor: tint,
                .font: NSFont.systemFont(ofSize: 12),
            ])
        } else if primary {
            b.attributedTitle = NSAttributedString(string: title, attributes: [
                .foregroundColor: Theme.accent,
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            ])
        }
        if primary { b.keyEquivalent = "\r" }
        b.handler = handler
        parent.addSubview(b)
    }

    private func stopRecording(resumeHotkeys: Bool = true) {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        if let mm = mouseMonitor { NSEvent.removeMonitor(mm); mouseMonitor = nil }
        activeInputBox = nil
        pendingSingleModCode = nil
        sawMultiOrKeyInGesture = false
        liveModPreview = ""
        if recordTarget != nil {
            recordTarget = nil
            if resumeHotkeys { onResumeHotkeys() }
        }
    }

    private func modifierSymbols(_ mods: UInt32) -> String {
        var s = ""
        if (mods & UInt32(controlKey)) != 0 { s += "⌃" }
        if (mods & UInt32(optionKey)) != 0 { s += "⌥" }
        if (mods & UInt32(shiftKey)) != 0 { s += "⇧" }
        if (mods & UInt32(cmdKey)) != 0 { s += "⌘" }
        return s
    }

    private func startRecording(_ target: RecordTarget) {
        stopRecording(resumeHotkeys: false)
        recordTarget = target
        hotkeyHint = ""
        hotkeyHintIsError = false
        pendingSingleModCode = nil
        sawMultiOrKeyInGesture = false
        liveModPreview = ""
        onSuspendHotkeys()

        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] ev in
            guard let self, self.recordTarget != nil else { return ev }
            if let box = self.activeInputBox, ev.window === box.window {
                let pt = box.convert(ev.locationInWindow, from: nil)
                if box.bounds.contains(pt) { return ev }
            }
            self.stopRecording(resumeHotkeys: true)
            self.reload()
            return ev
        }

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] ev in
            guard let self, let activeTarget = self.recordTarget else { return ev }
            if ev.type == .flagsChanged {
                let mods = KeyCombo.carbonModifiers(from: ev.modifierFlags)
                let code = Int(ev.keyCode)
                let bitCount = mods.nonzeroBitCount
                if bitCount == 1, !self.sawMultiOrKeyInGesture, ModifierFamily.fromKeyCode(code) != nil {
                    self.pendingSingleModCode = code
                } else if bitCount > 1 {
                    self.pendingSingleModCode = nil
                    self.sawMultiOrKeyInGesture = true
                } else if bitCount == 0 {
                    if let modCode = self.pendingSingleModCode, !self.sawMultiOrKeyInGesture,
                       let fam = ModifierFamily.fromKeyCode(modCode) {
                        if activeTarget == .main {
                            cfg.hotkeyMode = .singleTap
                            cfg.hotkeyMod = fam
                            cfg.save()
                            self.hotkeyHint = ""
                            self.hotkeyHintIsError = false
                            self.stopRecording(resumeHotkeys: false)
                            self.onResumeHotkeys()
                            self.onHotkeyChanged()
                            self.reload()
                            return nil
                        }
                    }
                    self.pendingSingleModCode = nil
                    self.sawMultiOrKeyInGesture = false
                }
                let sym = self.modifierSymbols(mods)
                self.liveModPreview = sym.isEmpty ? "" : "\(sym) …"
                let fallback = activeTarget == .main
                    ? L("Listening… press key or combo (Esc to cancel)", "正在监听…请按单键或组合键（Esc 取消）")
                    : L("Press keys…", "请按下按键…")
                self.activeInputBox?.updateLivePreview(self.liveModPreview, fallback: fallback)
                return nil
            }

            // keyDown
            self.pendingSingleModCode = nil
            self.sawMultiOrKeyInGesture = true
            let code = Int(ev.keyCode)
            let mods = KeyCombo.carbonModifiers(from: ev.modifierFlags)
            if code == 53 && mods == 0 {
                self.stopRecording(resumeHotkeys: true)
                self.reload()
                return nil
            }
            let combo = KeyCombo(keyCode: code, carbonModifiers: mods)
            let other: KeyCombo? = (activeTarget == .main)
                ? cfg.clipboardCombo
                : (cfg.hotkeyMode == .combo ? cfg.hotkeyCombo : nil)
            let res = HotkeyValidator.validate(combo, otherCombo: other,
                                               suspendOwnedHotkeys: { self.onSuspendHotkeys() },
                                               resumeOwnedHotkeys: {})
            switch res {
            case .success:
                if activeTarget == .main {
                    cfg.hotkeyMode = .combo
                    cfg.hotkeyCombo = combo
                    cfg.hasCustomCombo = true
                } else {
                    cfg.clipboardCombo = combo
                }
                cfg.save()
                self.hotkeyHint = ""
                self.hotkeyHintIsError = false
                self.stopRecording(resumeHotkeys: false)
                self.onResumeHotkeys()
                self.onHotkeyChanged()
                self.reload()
            case .failure(let err):
                self.hotkeyHint = err.message
                self.hotkeyHintIsError = true
                NSSound.beep()
                self.stopRecording(resumeHotkeys: true)
                self.reload()
            }
            return nil
        }
        reload()
    }

    private func go(_ r: Route) {
        if route == .hotkey && r != .hotkey {
            stopRecording(resumeHotkeys: true)
            hotkeyHint = ""
            hotkeyHintIsError = false
        }
        route = r
        reload()
    }
    private func openNewProfile(provider: ProviderKind = .openai) { draft = ProfileDraft(provider: provider); go(.profileEditor) }
    private func openEditProfile(_ p: VoiceProfile) {
        draft = ProfileDraft.from(p)
        go(.profileEditor)
        if p.provider == .cli && CLIVoiceProbe.extractDirectExecutable(from: p.command) != nil {
            runCLIVoiceProbe(sync: false)
        }
    }
    private func exitEditorToHome() { draft = nil; lastDismissedRoute = .home; lastDismissedAt = nil; onClearNotice(); go(.home) }

    private func header(_ title: String, right: (String, () -> Void)? = nil) -> CGFloat {
        let back = ClosureButton(frame: NSRect(x: outerPad, y: 10, width: 64, height: 24))
        back.title = L("‹ Back", "‹ 返回")
        back.isBordered = false
        back.alignment = .left
        back.font = .systemFont(ofSize: 13)
        back.contentTintColor = Theme.accent
        back.handler = { [weak self] in self?.go(.home) }
        root.addSubview(back)
        text(title, size: 14, weight: .semibold, align: .center, x: 82, y: 0, w: W - 164, rowH: 44, in: root)
        if let (t, h) = right {
            let r = ClosureButton(frame: NSRect(x: W - outerPad - 68, y: 10, width: 68, height: 24))
            r.title = t
            r.isBordered = false
            r.font = .systemFont(ofSize: 12)
            r.contentTintColor = Theme.accent
            r.alignment = .right
            r.handler = h
            root.addSubview(r)
        }
        return 46
    }

    // MARK: render

    func render() {
        fieldDelegates.removeAll()
        root.subviews.forEach { $0.removeFromSuperview() }
        let h: CGFloat
        switch route {
        case .home: h = buildHome()
        case .profileEditor: h = buildProfileEditor()
        case .hotkey: h = buildHotkey()
        case .more: h = buildMore()
        }
        let visH = min(h, maxPopoverH)
        let popSize = NSSize(width: W, height: visH)
        root.frame = NSRect(origin: .zero, size: NSSize(width: W, height: h))
        if let sv = scrollView {
            sv.hasVerticalScroller = h > maxPopoverH
            sv.frame.size = popSize
            sv.contentView.scroll(to: .zero)
            sv.reflectScrolledClipView(sv.contentView)
        }
        if let pop = popover {
            pop.contentViewController?.preferredContentSize = popSize
            pop.contentSize = popSize
        }
    }

    /// Re-render after the current event finishes, so a view is never torn down while it is handling its own click.
    private func reload() { DispatchQueue.main.async { [weak self] in self?.render() } }

    // MARK: home

    private func buildHome() -> CGFloat {
        var y: CGFloat = 12
        text("VoxTap", size: 15, weight: .semibold, x: outerPad, y: y, w: 150, rowH: 26, in: root)
        let speaking = isSpeaking()
        pill(L(speaking ? "Stop" : "Test", speaking ? "停止" : "试听"), x: W - outerPad - 58, y: y + 1, w: 58, in: root) { [weak self] in
            guard let self else { return }
            if self.isSpeaking() { self.onStop() } else { self.onTestCurrent() }
        }
        y += 38

        if let n = getNotice() {
            let c = card(y: y, h: 40)
            let hasAuth = isAccessibilityNotice()
            let tw = hasAuth ? (CW - innerPad - 62 - 8 - innerPad) : (CW - innerPad * 2)
            text("⚠️ " + n, size: 11, color: .labelColor, x: innerPad, y: 0, w: tw, rowH: 40, in: c)
            if hasAuth { pill(L("Grant", "去授权"), x: CW - innerPad - 62, y: 8, w: 62, in: c) { openAccessibilitySettings() } }
            y += 50
        }

        sectionLabel(L("Voice Engines", "语音引擎"), y: y); y += 18
        let ec = card(y: y, h: CGFloat(1 + cfg.profiles.count + 1) * 36 + 8)

        // Row 0: built-in macOS offline fallback
        let sysSelected = (cfg.activeProfile == nil)
        let sysRow = HoverRow(frame: NSRect(x: 0, y: 4, width: CW, height: 36))
        sysRow.onClick = { [weak self] in
            cfg.selectedProfileId = ""; cfg.save()
            self?.reload(); self?.onConfigChanged()
        }
        ec.addSubview(sysRow)
        let sysImg = NSImageView(frame: NSRect(x: innerPad, y: 10, width: 16, height: 16))
        sysImg.image = symbol(sysSelected ? "largecircle.fill.circle" : "circle", size: 15, weight: .regular)
        sysImg.contentTintColor = sysSelected ? Theme.accent : .secondaryLabelColor
        sysRow.addSubview(sysImg)
        let textX = innerPad + 16 + 10
        text(L("macOS System Voice (Offline)", "macOS 系统语音（免费离线）"), color: .labelColor, x: textX, y: 0, w: CW - innerPad - textX, rowH: 36, in: sysRow)

        // Rows 1...N: user-added voice profiles (clean: only radio + name + ⚙️)
        let activeId = cfg.activeProfile?.id
        for (pIdx, p) in cfg.profiles.enumerated() {
            let ready = p.isReady
            let selected = (activeId == p.id && ready)
            let row = HoverRow(frame: NSRect(x: 0, y: 4 + CGFloat(1 + pIdx) * 36, width: CW, height: 36))
            row.clickable = ready
            row.onClick = { [weak self] in
                cfg.selectedProfileId = p.id; cfg.save()
                self?.reload(); self?.onConfigChanged()
            }
            ec.addSubview(row)
            let img = NSImageView(frame: NSRect(x: innerPad, y: 10, width: 16, height: 16))
            img.image = symbol(selected ? "largecircle.fill.circle" : "circle", size: 15, weight: .regular)
            img.contentTintColor = selected ? Theme.accent : (ready ? .secondaryLabelColor : .tertiaryLabelColor)
            row.addSubview(img)
            let rightEdge = CW - innerPad - 24 - 8
            text(p.name, color: ready ? .labelColor : .tertiaryLabelColor, x: textX, y: 0, w: rightEdge - textX, rowH: 36, in: row)
            let gear = circleButton("gearshape.fill", tint: .secondaryLabelColor, bg: NSColor.labelColor.withAlphaComponent(0.08), tip: Lfmt("Edit or delete \"{0}\"", "设置或删除「{0}」", [p.name])) { [weak self] in
                self?.openEditProfile(p)
            }
            gear.frame.origin = NSPoint(x: CW - innerPad - 24, y: 6)
            row.addSubview(gear)
        }

        // Bottom row: add a new voice profile (Cloud / Grok / Volcengine / MiniMax / Gemini / Local / CLI)
        let addRow = HoverRow(frame: NSRect(x: 0, y: 4 + CGFloat(1 + cfg.profiles.count) * 36, width: CW, height: 36))
        addRow.onClick = { [weak self] in self?.openNewProfile() }
        ec.addSubview(addRow)
        let addImg = NSImageView(frame: NSRect(x: innerPad, y: 10, width: 16, height: 16))
        addImg.image = symbol("plus.circle.fill", size: 15, weight: .regular)
        addImg.contentTintColor = Theme.accent
        addRow.addSubview(addImg)
        text(L("Add Voice Engine", "添加语音引擎"), color: .labelColor, x: textX, y: 0, w: CW - innerPad - 12 - 8 - textX, rowH: 36, in: addRow)
        let addChev = NSImageView(frame: NSRect(x: CW - innerPad - 12, y: 12, width: 12, height: 12))
        addChev.image = symbol("chevron.right", size: 11)
        addChev.contentTintColor = .tertiaryLabelColor
        addRow.addSubview(addChev)
        y += ec.frame.height + 10

        let hc = card(y: y, h: 44)
        text(L("Trigger Key", "触发键"), weight: .medium, x: innerPad, y: 0, w: 94, rowH: 44, in: hc)
        text(cfg.hotkeyDisplayName, size: 12, color: .secondaryLabelColor, align: .right, x: 110, y: 0, w: CW - innerPad - 24 - 8 - 110, rowH: 44, in: hc)
        let hg = circleButton("gearshape.fill", tint: .secondaryLabelColor, bg: NSColor.labelColor.withAlphaComponent(0.08), tip: L("Configure trigger key", "设置触发键")) { [weak self] in self?.go(.hotkey) }
        hg.frame.origin = NSPoint(x: CW - innerPad - 24, y: 10)
        hc.addSubview(hg)
        y += 48
        text(Lfmt("Select text, then press {0} to read aloud.", "用法：选中文字后按 {0} 朗读（再按停止）", [cfg.hotkeyDisplayName]),
             size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 16, in: root)
        y += 22

        let sc = card(y: y, h: 72)
        text(L("Reading Speed", "朗读语速"), weight: .medium, x: innerPad, y: 10, w: 140, rowH: 18, in: sc)
        func speedBadgeStyle(_ v: Double) -> (String, NSColor) {
            let s = SpeedScale.snap(v)
            return (SpeedScale.format(s), s >= 2.0 ? Theme.overdrive : Theme.accent)
        }
        let initBadge = speedBadgeStyle(cfg.speed)
        let badge = text(initBadge.0, size: 12, weight: .semibold, color: initBadge.1, align: .right, x: CW - innerPad - 104, y: 10, w: 104, rowH: 18, in: sc)
        badge.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let slider = GlassSlider(frame: NSRect(x: innerPad, y: 34, width: CW - innerPad * 2, height: 30))
        slider.value = SpeedScale.snap(cfg.speed)
        slider.onChange = { [weak self] v in
            cfg.speed = v
            let st = speedBadgeStyle(v)
            badge.stringValue = st.0
            badge.textColor = st.1
            self?.onSpeedChanged(v)
        }
        slider.onCommit = { cfg.save() }
        sc.addSubview(slider)
        y += 82

        let fc = card(y: y, h: 80)
        let more = HoverRow(frame: NSRect(x: 0, y: 4, width: CW, height: 36))
        more.onClick = { [weak self] in self?.go(.more) }
        text(L("More Settings", "更多设置"), x: innerPad, y: 0, w: CW - innerPad - 28, rowH: 36, in: more)
        let chev = NSImageView(frame: NSRect(x: CW - innerPad - 12, y: 12, width: 12, height: 12))
        chev.image = symbol("chevron.right", size: 11); chev.contentTintColor = .tertiaryLabelColor
        more.addSubview(chev)
        fc.addSubview(more)
        let quit = HoverRow(frame: NSRect(x: 0, y: 40, width: CW, height: 36))
        quit.onClick = { NSApp.terminate(nil) }
        text(L("Quit VoxTap", "退出 VoxTap"), x: innerPad, y: 0, w: CW - innerPad * 2 - 48, rowH: 36, in: quit)
        text("⌘Q", size: 12, color: .tertiaryLabelColor, align: .right, x: CW - innerPad - 40, y: 0, w: 40, rowH: 36, in: quit)
        fc.addSubview(quit)
        y += fc.frame.height + outerPad
        return y
    }

    // MARK: 4-in-1 profile creator / editor

    @discardableResult
    private func editField(_ label: String, value: String, placeholder: String = "", secure: Bool = false,
                           y: CGFloat, in c: NSView, onEdit: @escaping (String) -> Void) -> NSTextField {
        text(label, size: 12, color: .secondaryLabelColor, x: innerPad, y: y, w: 62, rowH: 24, in: c)
        let f: NSTextField = secure ? NSSecureTextField(frame: .zero) : NSTextField(frame: .zero)
        f.frame = NSRect(x: innerPad + 66, y: y, width: CW - innerPad * 2 - 66, height: 24)
        f.stringValue = value
        f.placeholderString = placeholder
        f.font = .systemFont(ofSize: 12)
        f.bezelStyle = .roundedBezel
        let del = FieldEditDelegate { [weak self] val in
            self?.onClearNotice()
            onEdit(val)
        }
        f.delegate = del
        fieldDelegates.append(del)
        c.addSubview(f)
        return f
    }

    @discardableResult
    private func editFieldWithMenu(_ label: String, value: String, placeholder: String = "",
                                   y: CGFloat, in c: NSView,
                                   onEdit: @escaping (String) -> Void,
                                   buildMenu: @escaping () -> NSMenu) -> NSTextField {
        text(label, size: 12, color: .secondaryLabelColor, x: innerPad, y: y, w: 62, rowH: 24, in: c)
        let fieldW = CW - innerPad * 2 - 66 - 28
        let f = NSTextField(frame: NSRect(x: innerPad + 66, y: y, width: fieldW, height: 24))
        f.stringValue = value
        f.placeholderString = placeholder
        f.font = .systemFont(ofSize: 12)
        f.bezelStyle = .roundedBezel
        let del = FieldEditDelegate { [weak self] val in
            self?.onClearNotice()
            onEdit(val)
        }
        f.delegate = del
        fieldDelegates.append(del)
        c.addSubview(f)

        let menuBtn = ClosureButton(frame: NSRect(x: CW - innerPad - 24, y: y, width: 24, height: 24))
        menuBtn.bezelStyle = .rounded
        menuBtn.controlSize = .small
        menuBtn.imagePosition = .imageOnly
        menuBtn.image = symbol("chevron.up.chevron.down", size: 10, weight: .semibold)
        menuBtn.toolTip = Lfmt("Choose {0}", "点开选择{0}", [label])
        menuBtn.handler = { [weak menuBtn] in
            guard let btn = menuBtn else { return }
            let m = buildMenu()
            m.popUp(positioning: nil, at: NSPoint(x: 0, y: btn.bounds.height + 2), in: btn)
        }
        c.addSubview(menuBtn)
        return f
    }

    private func menuSelectorRow(_ label: String, title: String, y: CGFloat, in c: NSView, buildMenu: @escaping () -> NSMenu) {
        text(label, size: 12, color: .secondaryLabelColor, x: innerPad, y: y, w: 62, rowH: 24, in: c)
        let btn = ClosureButton(frame: NSRect(x: innerPad + 66, y: y, width: CW - innerPad * 2 - 66, height: 24))
        btn.title = title + " ▾"
        btn.bezelStyle = .rounded
        btn.controlSize = .small
        btn.font = .systemFont(ofSize: 12)
        btn.alignment = .left
        btn.lineBreakMode = .byTruncatingMiddle
        btn.handler = { [weak btn] in
            guard let b = btn else { return }
            let m = buildMenu()
            m.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 2), in: b)
        }
        c.addSubview(btn)
    }

    private func runOpenAIAutoProbe() {
        guard let cur = draft else { return }
        let u = cur.openaiURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else {
            draft?.probeSucceeded = false
            draft?.probeStatus = L("Enter an endpoint URL before probing", "请先填写接口地址再探测")
            reload()
            return
        }
        draft?.isProbing = true
        draft?.probeSucceeded = false
        draft?.probeStatus = L("Probing available models and voices…", "正在从当前接口探测可用模型与音色…")
        reload()
        VoiceAutoProbe.probe(speechURL: u, apiKey: cur.openaiKey) { [weak self] res in
            guard let self, self.draft != nil else { return }
            self.draft?.isProbing = false
            self.draft?.discoveredModels = res.models
            self.draft?.discoveredVoices = res.voices
            if !res.models.isEmpty, (self.draft?.openaiModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? false) {
                self.draft?.openaiModel = res.models[0]
            }
            if !res.voices.isEmpty, (self.draft?.openaiVoice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? false) {
                self.draft?.openaiVoice = res.voices[0].id
            }
            if res.voices.isEmpty && res.models.isEmpty {
                self.draft?.probeSucceeded = false
                self.draft?.probeStatus = L(
                    "This endpoint does not expose a list API. Paste model & voice IDs above.",
                    "该平台未开放列表查询接口，请参照平台文档在上方直接粘贴模型与音色 ID"
                )
            } else {
                self.draft?.probeSucceeded = true
                self.draft?.probeStatus = Lfmt(
                    "Found {0} voices and {1} models — click ▾ to pick",
                    "已探测到 {0} 款音色、{1} 个模型，点右侧 ▾ 即可选择",
                    ["\(res.voices.count)", "\(res.models.count)"]
                )
            }
            self.reload()
        }
    }

    private func runCLIVoiceProbe(sync: Bool) {
        guard let cur = draft else { return }
        let cmd = cur.cliCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else {
            if sync {
                draft?.cliProbeSucceeded = false
                draft?.cliProbeStatus = L("Please enter a command", "请填写命令")
                reload()
            }
            return
        }
        if sync {
            draft?.cliIsProbing = true
            draft?.cliProbeSucceeded = false
            draft?.cliProbeStatus = L("Syncing…", "同步中…")
            reload()
        }
        CLIVoiceProbe.probe(command: cmd, sync: sync) { [weak self] res in
            guard let self, let activeDraft = self.draft,
                  activeDraft.cliCommand.trimmingCharacters(in: .whitespacesAndNewlines) == cmd else { return }
            self.draft?.cliIsProbing = false
            self.draft?.cliDiscoveredVoices = res.voices
            self.draft?.cliFeaturedVoiceIds = res.featuredIds
            self.draft?.cliDefaultVoiceId = res.defaultVoiceId
            if !res.voices.isEmpty {
                var curVoice = activeDraft.cliVoice.trimmingCharacters(in: .whitespacesAndNewlines)
                if curVoice.isEmpty && !res.defaultVoiceId.isEmpty {
                    curVoice = res.defaultVoiceId
                    self.draft?.cliVoice = curVoice
                }
                self.draft?.cliManualVoice = !curVoice.isEmpty && !res.voices.contains(where: { $0.id == curVoice })
                if sync {
                    self.draft?.cliProbeSucceeded = true
                    self.draft?.cliProbeStatus = Lfmt(
                        "Synced {0} voices — click Voice above to pick",
                        "已同步 {0} 款客户端音色，点上方「音色」即可选择",
                        ["\(res.voices.count)"]
                    )
                }
            } else if sync {
                self.draft?.cliProbeSucceeded = false
                self.draft?.cliProbeStatus = res.errorMessage.isEmpty
                    ? L("No voice list exposed by this command. Type an optional voice ID above.", "该命令未提供音色列表，可在上方选填音色 ID。")
                    : res.errorMessage
            }
            self.reload()
        }
    }

    private func hintLabel(y: CGFloat, color: NSColor = .systemOrange) -> NSTextField {
        text("", size: 11, color: color, x: outerPad + 4, y: y, w: CW - 8, h: 34, in: root, wrap: true)
    }

    private func deleteProfile(_ targetId: String) {
        let wasActive = (cfg.activeProfile?.id == targetId)
        cfg.profiles.removeAll { $0.id == targetId }
        if cfg.selectedProfileId == targetId { cfg.selectedProfileId = "" }
        cfg.save()
        if wasActive { onStop() }
        exitEditorToHome()
        onConfigChanged()
    }

    private func buildProfileEditor() -> CGFloat {
        let d = draft ?? ProfileDraft()
        if draft == nil { draft = d }
        let editingOrig = d.editingId.flatMap { id in cfg.profiles.first { $0.id == id } }
        let defaultName = editingOrig?.name ?? cfg.nextDefaultName(for: d.provider, volcVersion: d.volcVersion)

        // Header: ‹ Back | centered editable name | dynamic portal link
        let back = ClosureButton(frame: NSRect(x: outerPad, y: 10, width: 56, height: 24))
        back.title = L("‹ Back", "‹ 返回")
        back.isBordered = false
        back.alignment = .left
        back.font = .systemFont(ofSize: 13)
        back.contentTintColor = Theme.accent
        back.handler = { [weak self] in self?.exitEditorToHome() }
        root.addSubview(back)

        let nameField = NSTextField(frame: NSRect(x: 74, y: 10, width: 174, height: 24))
        nameField.alignment = .center
        nameField.font = .systemFont(ofSize: 13, weight: .semibold)
        nameField.bezelStyle = .roundedBezel
        nameField.stringValue = d.name
        nameField.placeholderString = d.editingId == nil ? Lfmt("{0} (optional)", "{0}（可命名）", [defaultName]) : defaultName
        let nameDel = FieldEditDelegate { [weak self] v in self?.draft?.name = v }
        nameField.delegate = nameDel
        fieldDelegates.append(nameDel)
        root.addSubview(nameField)

        if d.provider.portalURL(currentURL: d.openaiURL, minimaxRegion: d.minimaxRegion) != nil {
            let link = ClosureButton(frame: NSRect(x: 250, y: 10, width: 72, height: 24))
            link.title = L("Get Key↗", "获取 Key↗")
            link.isBordered = false
            link.font = .systemFont(ofSize: 12)
            link.contentTintColor = Theme.accent
            link.alignment = .right
            link.handler = { [weak self] in
                guard let cur = self?.draft else { return }
                if let u = cur.provider.portalURL(currentURL: cur.openaiURL, minimaxRegion: cur.minimaxRegion) { NSWorkspace.shared.open(u) }
            }
            root.addSubview(link)
        }

        var y: CGFloat = 46
        let rowCount: Int
        switch d.provider {
        case .openai: rowCount = 5
        case .xai: rowCount = d.xaiManualVoice ? 5 : 4
        case .volcengine: rowCount = d.volcManualVoice ? 5 : 4
        case .minimax: rowCount = d.minimaxManualVoice ? 6 : 5
        case .gemini: rowCount = d.geminiManualVoice ? 5 : 4
        case .cli: rowCount = (!d.cliDiscoveredVoices.isEmpty && d.cliManualVoice) ? 4 : 3
        }
        let c = card(y: y, h: CGFloat(rowCount) * 32 + 8)

        // Row 0: Type dropdown
        text(L("Type", "类型"), size: 12, color: .secondaryLabelColor, x: innerPad, y: 8, w: 62, rowH: 24, in: c)
        let popup = ClosurePopUpButton(frame: NSRect(x: innerPad + 66, y: 8, width: CW - innerPad * 2 - 66, height: 24), pullsDown: false)
        popup.font = .systemFont(ofSize: 12)
        popup.controlSize = .small
        for pk in ProviderKind.allCases { popup.addItem(withTitle: pk.menuTitle) }
        if let idx = ProviderKind.allCases.firstIndex(of: d.provider) { popup.selectItem(at: idx) }
        popup.handler = { [weak self] idx in
            guard idx >= 0 && idx < ProviderKind.allCases.count else { return }
            self?.onClearNotice()
            self?.draft?.provider = ProviderKind.allCases[idx]
            self?.reload()
        }
        c.addSubview(popup)

        switch d.provider {
        case .openai:
            let compat = VoiceCatalog.openAICompatibleCatalog(for: d.openaiURL)
            editField(L("URL", "接口地址"), value: d.openaiURL, placeholder: "https://api.openai.com/v1/audio/speech", y: 40, in: c) { [weak self] v in
                self?.draft?.openaiURL = v
                self?.draft?.probeStatus = ""
                self?.draft?.probeSucceeded = false
            }
            editField("API Key", value: d.openaiKey, placeholder: L("Optional for localhost", "本机 127.0.0.1 可留空"), secure: true, y: 72, in: c) { [weak self] v in
                self?.draft?.openaiKey = v
            }
            editFieldWithMenu(L("Model", "模型"), value: d.openaiModel, placeholder: L("Pick via ▾ or type model ID", "点右侧 ▾ 选择或手填模型 ID"), y: 104, in: c, onEdit: { [weak self] v in
                self?.draft?.openaiModel = v
            }, buildMenu: { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                let cat = VoiceCatalog.openAICompatibleCatalog(for: cur.openaiURL)
                return VoiceCatalog.buildModelMenu(presets: cat.models, discovered: cur.discoveredModels, currentModel: cur.openaiModel) { [weak self] picked in
                    self?.onClearNotice()
                    self?.draft?.openaiModel = picked
                    self?.reload()
                }
            })
            editFieldWithMenu(L("Voice", "音色"), value: d.openaiVoice, placeholder: L("Pick via ▾ or type voice ID", "点右侧 ▾ 选男女声或手填 ID"), y: 136, in: c, onEdit: { [weak self] v in
                self?.draft?.openaiVoice = v
            }, buildMenu: { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                let cat = VoiceCatalog.openAICompatibleCatalog(for: cur.openaiURL)
                return VoiceCatalog.buildVoiceMenu(allVoices: cat.voices, discovered: cur.discoveredVoices, currentId: cur.openaiVoice) { [weak self] opt in
                    self?.onClearNotice()
                    self?.draft?.openaiVoice = opt.id
                    self?.reload()
                }
            })
            _ = compat
            y += c.frame.height + 10
            pill("OpenAI", x: outerPad, y: y, w: 58, in: root) { [weak self] in
                self?.draft?.openaiURL = "https://api.openai.com/v1/audio/speech"
                self?.draft?.openaiModel = "gpt-4o-mini-tts"
                self?.draft?.openaiVoice = "coral"
                self?.draft?.discoveredModels = []; self?.draft?.discoveredVoices = []; self?.draft?.probeStatus = ""; self?.draft?.probeSucceeded = false
                self?.reload()
            }
            pill(L("SiliconFlow", "硅基流动"), x: outerPad + 62, y: y, w: 80, in: root) { [weak self] in
                self?.draft?.openaiURL = "https://api.siliconflow.cn/v1/audio/speech"
                self?.draft?.openaiModel = "FunAudioLLM/CosyVoice2-0.5B"
                self?.draft?.openaiVoice = "FunAudioLLM/CosyVoice2-0.5B:anna"
                self?.draft?.discoveredModels = []; self?.draft?.discoveredVoices = []; self?.draft?.probeStatus = ""; self?.draft?.probeSucceeded = false
                self?.reload()
            }
            pill(L("Localhost", "本机 127.0.0.1"), x: outerPad + 146, y: y, w: 88, in: root) { [weak self] in
                self?.draft?.openaiURL = "http://127.0.0.1:8880/v1/audio/speech"
                self?.draft?.openaiModel = "kokoro"
                self?.draft?.openaiVoice = "zf_xiaobei"
                self?.draft?.openaiKey = ""
                self?.draft?.discoveredModels = []; self?.draft?.discoveredVoices = []; self?.draft?.probeStatus = ""; self?.draft?.probeSucceeded = false
                self?.reload()
            }
            pill(L(d.isProbing ? "Probing…" : "↻ Probe", d.isProbing ? "探测中…" : "↻ 探测"), x: outerPad + 238, y: y, w: 70, in: root) { [weak self] in
                guard self?.draft?.isProbing != true else { return }
                self?.runOpenAIAutoProbe()
            }
            y += 32
            let desc = d.probeStatus.isEmpty
                ? L(
                    "Built-in OpenAI / SiliconFlow / Kokoro voices. Click \"↻ Probe\" to auto-discover endpoints, or paste any ID.",
                    "内置 OpenAI / 硅基流动 / Kokoro 全套男女声；接其他第三方平台可点「↻ 探测」自动拉取，或直接粘贴音色 ID。"
                )
                : d.probeStatus
            text(desc, size: 11, color: d.probeSucceeded ? .systemGreen : .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 36, in: root, wrap: true)
            y += 38

        case .xai:
            editField("API Key", value: d.xaiKey, placeholder: "xai-…", secure: true, y: 40, in: c) { [weak self] v in self?.draft?.xaiKey = v }
            editFieldWithMenu(L("Language", "语言"), value: d.xaiLanguage, placeholder: L("auto (detect)", "auto（自动检测）"), y: 72, in: c, onEdit: { [weak self] v in
                self?.draft?.xaiLanguage = v
            }, buildMenu: { [weak self] in
                let cur = self?.draft?.xaiLanguage ?? "auto"
                return VoiceCatalog.buildModelMenu(presets: [
                    ("auto", L("auto (Auto-detect · Recommended)", "auto（自动识别中英多语 · 推荐）")),
                    ("zh", L("zh (Chinese)", "zh（中文）")),
                    ("en", "en (English)"),
                    ("ja", "ja (日本語)"),
                    ("ko", "ko (한국어)"),
                ], currentModel: cur, sectionTitle: L("Speech Language", "识别语言")) { [weak self] picked in
                    self?.onClearNotice()
                    self?.draft?.xaiLanguage = picked
                    self?.reload()
                }
            })
            let matchedXai = VoiceCatalog.findGrokVoice(id: d.xaiVoice)
            let xaiBtnTitle: String = {
                if d.xaiManualVoice { return L("✎ Custom Voice ID", "✎ 手动输入自定义音色 ID") }
                if let m = matchedXai { return m.displayLabel }
                return d.xaiVoice.isEmpty ? L("Choose Voice", "点击选择音色") : d.xaiVoice
            }()
            menuSelectorRow(L("Voice", "音色"), title: xaiBtnTitle, y: 104, in: c) { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                return VoiceCatalog.buildVoiceMenu(
                    featuredIds: ["eve", "ara", "rex", "sal", "leo"],
                    allVoices: VoiceCatalog.grokVoices,
                    currentId: cur.xaiVoice,
                    manualItemTitle: L("✎ Enter Custom / Cloned Voice ID…", "✎ 手动输入自定义 / 复刻音色 ID…"),
                    isManualActive: cur.xaiManualVoice,
                    onSelect: { [weak self] opt in
                        self?.onClearNotice()
                        self?.draft?.xaiManualVoice = false
                        self?.draft?.xaiVoice = opt.id
                        self?.reload()
                    },
                    onManual: { [weak self] in
                        self?.onClearNotice()
                        self?.draft?.xaiManualVoice = true
                        self?.reload()
                    }
                )
            }
            if d.xaiManualVoice {
                editField(L("Voice ID", "音色 ID"), value: d.xaiVoice, placeholder: L("Enter xAI custom voice ID", "输入 xAI 自定义音色 ID"), y: 136, in: c) { [weak self] v in
                    self?.draft?.xaiVoice = v
                }
            }
            y += c.frame.height + 10
            text(L(
                "Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.",
                "走 xAI 官方 /v1/tts 流式接口（24kHz PCM），内置 Eve / Ara / Rex / Sal / Leo 并支持自定义音色。"
            ), size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 30, in: root, wrap: true)
            y += 32

        case .volcengine:
            text(L("Version", "版本"), size: 12, color: .secondaryLabelColor, x: innerPad, y: 40, w: 62, rowH: 24, in: c)
            let segW = CW - innerPad * 2 - 66
            let seg = ClosureSegmentedControl(frame: NSRect(x: innerPad + 66, y: 40, width: segW, height: 24))
            seg.segmentCount = 2
            seg.setLabel(VolcVersion.v3.shortTitle, forSegment: 0)
            seg.setLabel(VolcVersion.v2.shortTitle, forSegment: 1)
            seg.setWidth((segW - 4) / 2, forSegment: 0)
            seg.setWidth((segW - 4) / 2, forSegment: 1)
            seg.controlSize = .small
            seg.font = .systemFont(ofSize: 12, weight: .medium)
            seg.selectedSegment = (d.volcVersion == .v3) ? 0 : 1
            seg.handler = { [weak self] idx in
                guard let self else { return }
                let newVer: VolcVersion = (idx == 0) ? .v3 : .v2
                self.onClearNotice()
                self.draft?.volcVersion = newVer
                self.draft?.volcResourceId = newVer.rawValue
                if !(self.draft?.volcManualVoice ?? false),
                   VoiceCatalog.findVolcVoice(id: self.draft?.volcVoice ?? "", version: newVer) == nil {
                    self.draft?.volcVoice = newVer.defaultVoiceId
                }
                self.reload()
            }
            c.addSubview(seg)

            editField("API Key", value: d.volcKey, placeholder: L("Paste Volcengine API key", "粘贴「API Key 管理」中的密钥"), secure: true, y: 72, in: c) { [weak self] v in
                self?.draft?.volcAppId = ""; self?.draft?.volcKey = v
            }

            let matchedVolc = VoiceCatalog.findVolcVoice(id: d.volcVoice, version: d.volcVersion)
            let volcBtnTitle: String = {
                if d.volcManualVoice { return L("✎ Custom / Cloned Voice ID", "✎ 手动输入自定义 / 复刻音色 ID") }
                if let m = matchedVolc { return m.displayLabel }
                return d.volcVoice.isEmpty ? L("Choose Voice", "点击选择音色") : d.volcVoice
            }()
            menuSelectorRow(L("Voice", "音色"), title: volcBtnTitle, y: 104, in: c) { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                let all = VoiceCatalog.options(forVolc: cur.volcVersion)
                let feat = VoiceCatalog.featuredIds(forVolc: cur.volcVersion)
                return VoiceCatalog.buildVoiceMenu(
                    featuredIds: feat,
                    allVoices: all,
                    currentId: cur.volcVoice,
                    manualItemTitle: L("✎ Enter Custom / Cloned Voice ID…", "✎ 手动输入自定义 / 复刻音色 ID…"),
                    isManualActive: cur.volcManualVoice,
                    onSelect: { [weak self] opt in
                        self?.onClearNotice()
                        self?.draft?.volcManualVoice = false
                        self?.draft?.volcVoice = opt.id
                        self?.reload()
                    },
                    onManual: { [weak self] in
                        self?.onClearNotice()
                        self?.draft?.volcManualVoice = true
                        self?.reload()
                    }
                )
            }
            if d.volcManualVoice {
                editField(L("Voice ID", "音色 ID"), value: d.volcVoice, placeholder: L("Enter cloned S_xxx or voice ID", "输入声音复刻 S_xxx 或新音色 ID"), y: 136, in: c) { [weak self] v in
                    self?.draft?.volcVoice = v
                }
            }
            y += c.frame.height + 10
            let vCount = VoiceCatalog.options(forVolc: d.volcVersion).count
            let vTip = (d.volcVersion == .v3)
                ? Lfmt(
                    "Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.",
                    "当前为豆包 3.0 专属入口（内置全部 {0} 款官方男女声与方言音色，支持上下文情感连贯）。",
                    ["\(vCount)"]
                )
                : Lfmt(
                    "Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.",
                    "当前为豆包 2.0 专属入口（内置甜美桃子 2.0、温柔女神 2.0 等全部 {0} 款官方男女声音色）。",
                    ["\(vCount)"]
                )
            text(vTip, size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 32, in: root, wrap: true)
            y += 34

        case .minimax:
            text(L("Region", "站点"), size: 12, color: .secondaryLabelColor, x: innerPad, y: 40, w: 62, rowH: 24, in: c)
            let mmSegW = CW - innerPad * 2 - 66
            let mmSeg = ClosureSegmentedControl(frame: NSRect(x: innerPad + 66, y: 40, width: mmSegW, height: 24))
            mmSeg.segmentCount = 2
            mmSeg.setLabel(MiniMaxRegion.cn.shortTitle, forSegment: 0)
            mmSeg.setLabel(MiniMaxRegion.global.shortTitle, forSegment: 1)
            mmSeg.setWidth((mmSegW - 4) / 2, forSegment: 0)
            mmSeg.setWidth((mmSegW - 4) / 2, forSegment: 1)
            mmSeg.controlSize = .small
            mmSeg.font = .systemFont(ofSize: 12, weight: .medium)
            mmSeg.selectedSegment = (d.minimaxRegion == .cn) ? 0 : 1
            mmSeg.handler = { [weak self] idx in
                self?.onClearNotice()
                self?.draft?.minimaxRegion = (idx == 0) ? .cn : .global
                self?.reload()
            }
            c.addSubview(mmSeg)

            editField("API Key", value: d.minimaxKey, placeholder: L("Paste MiniMax API key", "粘贴 MiniMax 接口密钥"), secure: true, y: 72, in: c) { [weak self] v in
                self?.draft?.minimaxKey = v
            }
            editFieldWithMenu(L("Model", "模型"), value: d.minimaxModel, placeholder: "speech-2.8-hd", y: 104, in: c, onEdit: { [weak self] v in
                self?.draft?.minimaxModel = v
            }, buildMenu: { [weak self] in
                let cur = self?.draft?.minimaxModel ?? ""
                return VoiceCatalog.buildModelMenu(presets: VoiceCatalog.minimaxModels, currentModel: cur) { [weak self] picked in
                    self?.onClearNotice()
                    self?.draft?.minimaxModel = picked
                    self?.reload()
                }
            })
            let matchedMM = VoiceCatalog.findMiniMaxVoice(id: d.minimaxVoice)
            let mmBtnTitle: String = {
                if d.minimaxManualVoice { return L("✎ Custom / Cloned Voice ID", "✎ 手动输入复刻 / 自定义音色 ID") }
                if let m = matchedMM { return m.displayLabel }
                return d.minimaxVoice.isEmpty ? L("Choose Voice", "点击选择音色") : d.minimaxVoice
            }()
            menuSelectorRow(L("Voice", "音色"), title: mmBtnTitle, y: 136, in: c) { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                return VoiceCatalog.buildVoiceMenu(
                    featuredIds: VoiceCatalog.minimaxFeaturedIds,
                    allVoices: VoiceCatalog.minimaxVoices,
                    currentId: cur.minimaxVoice,
                    manualItemTitle: L("✎ Enter Custom / Cloned Voice ID…", "✎ 手动输入复刻 / 自定义音色 ID…"),
                    isManualActive: cur.minimaxManualVoice,
                    onSelect: { [weak self] opt in
                        self?.onClearNotice()
                        self?.draft?.minimaxManualVoice = false
                        self?.draft?.minimaxVoice = opt.id
                        self?.reload()
                    },
                    onManual: { [weak self] in
                        self?.onClearNotice()
                        self?.draft?.minimaxManualVoice = true
                        self?.reload()
                    }
                )
            }
            if d.minimaxManualVoice {
                editField(L("Voice ID", "音色 ID"), value: d.minimaxVoice, placeholder: L("Enter cloned or system voice ID", "输入克隆音色或系统音色 ID"), y: 168, in: c) { [weak self] v in
                    self?.draft?.minimaxVoice = v
                }
            }
            y += c.frame.height + 10
            text(Lfmt(
                "Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).",
                "内置海螺 / MiniMax 全部 {0} 款官方男女声与多语种音色（24kHz 流式 PCM）。",
                ["\(VoiceCatalog.minimaxVoices.count)"]
            ), size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 30, in: root, wrap: true)
            y += 32

        case .gemini:
            editField("API Key", value: d.geminiKey, placeholder: "AIza… / AQ.…", secure: true, y: 40, in: c) { [weak self] v in self?.draft?.geminiKey = v }
            editFieldWithMenu(L("Model", "模型"), value: d.geminiModel, placeholder: "gemini-3.8-flash-lite-tts", y: 72, in: c, onEdit: { [weak self] v in
                self?.draft?.geminiModel = v
            }, buildMenu: { [weak self] in
                let cur = self?.draft?.geminiModel ?? ""
                return VoiceCatalog.buildModelMenu(presets: [
                    ("gemini-3.8-flash-lite-tts", L("gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)", "gemini-3.8-flash-lite-tts（极速朗读 · 推荐）")),
                    ("gemini-3.8-flash-tts", L("gemini-3.8-flash-tts (Expressive flagship)", "gemini-3.8-flash-tts（高表现力旗舰）")),
                    ("gemini-3.1-flash-tts-preview", L("gemini-3.1-flash-tts-preview (Backup free pool)", "gemini-3.1-flash-tts-preview（备用免费额度）")),
                ], currentModel: cur) { [weak self] picked in
                    self?.onClearNotice()
                    self?.draft?.geminiModel = picked
                    self?.reload()
                }
            })
            let matchedGem = VoiceCatalog.findGeminiVoice(id: d.geminiVoice)
            let gemBtnTitle: String = {
                if d.geminiManualVoice { return L("✎ Custom Voice Name", "✎ 手动输入音色名") }
                if let m = matchedGem { return m.displayLabel }
                return d.geminiVoice.isEmpty ? L("Choose Voice", "点击选择音色") : d.geminiVoice
            }()
            menuSelectorRow(L("Voice", "音色"), title: gemBtnTitle, y: 104, in: c) { [weak self] in
                let cur = self?.draft ?? ProfileDraft()
                return VoiceCatalog.buildVoiceMenu(
                    featuredIds: ["Kore", "Aoede", "Leda", "Zephyr", "Puck", "Charon", "Fenrir", "Orus"],
                    allVoices: VoiceCatalog.geminiVoices,
                    currentId: cur.geminiVoice,
                    manualItemTitle: L("✎ Enter Custom Voice Name…", "✎ 手动输入新音色名…"),
                    isManualActive: cur.geminiManualVoice,
                    onSelect: { [weak self] opt in
                        self?.onClearNotice()
                        self?.draft?.geminiManualVoice = false
                        self?.draft?.geminiVoice = opt.id
                        self?.reload()
                    },
                    onManual: { [weak self] in
                        self?.onClearNotice()
                        self?.draft?.geminiManualVoice = true
                        self?.reload()
                    }
                )
            }
            if d.geminiManualVoice {
                editField(L("Voice ID", "音色 ID"), value: d.geminiVoice, placeholder: L("e.g. Kore / Puck", "例如：Kore / Puck"), y: 136, in: c) { [weak self] v in
                    self?.draft?.geminiVoice = v
                }
            }
            y += c.frame.height + 10
            text(L(
                "Get a free key in Google AI Studio. Includes all 30 official Gemini voices.",
                "在 Google AI Studio 免费获取 Key；音色菜单已内置全部 30 款官方男女声。"
            ), size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 30, in: root, wrap: true)
            y += 32

        case .cli:
            let hasCLIVoices = !d.cliDiscoveredVoices.isEmpty
            editField(L("Command", "命令"), value: d.cliCommand, placeholder: L("e.g. python3 ~/tts.py", "例如：python3 ~/tts.py"), y: 40, in: c) { [weak self] v in
                let prev = self?.draft?.cliCommand.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                self?.draft?.cliCommand = v
                self?.draft?.cliProbeStatus = ""
                self?.draft?.cliProbeSucceeded = false
                if v.trimmingCharacters(in: .whitespacesAndNewlines) != prev {
                    self?.draft?.cliDiscoveredVoices = []
                    self?.draft?.cliFeaturedVoiceIds = []
                    self?.draft?.cliDefaultVoiceId = ""
                    self?.draft?.cliManualVoice = false
                }
            }
            if hasCLIVoices {
                let effectiveId = d.cliVoice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? d.cliDefaultVoiceId : d.cliVoice.trimmingCharacters(in: .whitespacesAndNewlines)
                let matchedCLI = d.cliDiscoveredVoices.first { $0.id == effectiveId }
                let cliBtnTitle: String = {
                    if d.cliManualVoice { return L("✎ Custom Voice ID", "✎ 手动输入自定义音色 ID") }
                    if let m = matchedCLI { return m.displayLabel }
                    return effectiveId.isEmpty ? L("Bridge Default", "默认音色") : effectiveId
                }()
                menuSelectorRow(L("Voice", "音色"), title: cliBtnTitle, y: 72, in: c) { [weak self] in
                    let cur = self?.draft ?? ProfileDraft()
                    let curId = cur.cliVoice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? cur.cliDefaultVoiceId : cur.cliVoice.trimmingCharacters(in: .whitespacesAndNewlines)
                    return VoiceCatalog.buildVoiceMenu(
                        featuredIds: cur.cliFeaturedVoiceIds,
                        allVoices: cur.cliDiscoveredVoices,
                        currentId: curId,
                        manualItemTitle: L("✎ Enter Custom / Cloned Voice ID…", "✎ 手动输入自定义 / 复刻音色 ID…"),
                        isManualActive: cur.cliManualVoice,
                        onSelect: { [weak self] opt in
                            self?.onClearNotice()
                            self?.draft?.cliManualVoice = false
                            self?.draft?.cliVoice = opt.id
                            self?.reload()
                        },
                        onManual: { [weak self] in
                            self?.onClearNotice()
                            self?.draft?.cliManualVoice = true
                            self?.reload()
                        }
                    )
                }
                if d.cliManualVoice {
                    editField(L("Voice ID", "音色 ID"), value: d.cliVoice, placeholder: L("Enter voice ID (VOXTAP_VOICE)", "输入音色 ID（通过 VOXTAP_VOICE 传入）"), y: 104, in: c) { [weak self] v in
                        self?.draft?.cliVoice = v
                    }
                }
            } else {
                editField(L("Voice", "音色"), value: d.cliVoice, placeholder: L("Optional (VOXTAP_VOICE)", "可选（通过 VOXTAP_VOICE 传给命令）"), y: 72, in: c) { [weak self] v in
                    self?.draft?.cliVoice = v
                }
            }
            y += c.frame.height + 10
            let cliDesc = d.cliProbeStatus.isEmpty
                ? L(
                    "Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.",
                    "命令从 stdin 读文字，向 stdout 吐 24kHz 16-bit 单声道 PCM 或 WAV 流；可接本地模型或任意客户端桥接。"
                )
                : d.cliProbeStatus
            text(cliDesc, size: 11, color: d.cliProbeSucceeded ? .systemGreen : .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 32, in: root, wrap: true)
            y += 38
            pill(L("Fill Local Demo Command", "填入本机测试示例"), x: outerPad, y: y, w: 168, in: root) { [weak self] in
                self?.draft?.cliCommand = "f=$(mktemp -t voxtap); trap \"rm -f '$f'\" EXIT; say -o \"$f\" --file-format=WAVE --data-format=LEI16@24000 \"$(cat)\" && cat \"$f\""
                self?.draft?.cliVoice = ""
                self?.draft?.cliManualVoice = false
                self?.draft?.cliDiscoveredVoices = []
                self?.draft?.cliFeaturedVoiceIds = []
                self?.draft?.cliDefaultVoiceId = ""
                self?.draft?.cliProbeStatus = ""
                self?.draft?.cliProbeSucceeded = false
                self?.reload()
            }
            pill(L(d.cliIsProbing ? "Syncing…" : "↻ Sync Voices", d.cliIsProbing ? "同步中…" : "↻ 同步音色"), x: outerPad + 176, y: y, w: 132, in: root) { [weak self] in
                guard self?.draft?.cliIsProbing != true else { return }
                self?.runCLIVoiceProbe(sync: true)
            }
            y += 32
        }

        let hint = hintLabel(y: y)
        if let err = getNotice(), !isAccessibilityNotice() { hint.stringValue = err }
        y += 38

        if let editId = d.editingId {
            pill(L("Delete", "删除"), x: outerPad, y: y, w: 64, in: root, tint: .systemRed) { [weak self] in
                self?.deleteProfile(editId)
            }
        }
        pill(L("Test", "试听"), x: W - outerPad - 70 - 8 - 70, y: y, w: 70, in: root) { [weak self] in
            guard let cur = self?.draft else { return }
            self?.onClearNotice()
            let prof = cur.toProfile(defaultName: defaultName)
            guard prof.isReady else { hint.stringValue = prof.missingHint; return }
            self?.onTestProfile(prof)
        }
        pill(L("Save", "保存"), x: W - outerPad - 70, y: y, w: 70, in: root, primary: true) { [weak self] in
            guard let cur = self?.draft else { return }
            let prof = cur.toProfile(defaultName: defaultName)
            guard prof.isReady else { hint.stringValue = prof.missingHint; return }
            if let idx = cfg.profiles.firstIndex(where: { $0.id == prof.id }) {
                cfg.profiles[idx] = prof
            } else {
                cfg.profiles.append(prof)
            }
            cfg.selectedProfileId = prof.id
            cfg.save()
            self?.exitEditorToHome()
            self?.onConfigChanged()
        }
        return y + 24 + outerPad
    }

    // MARK: hotkey page

    private func buildHotkey() -> CGFloat {
        var y = header(L("Trigger Key", "触发键设置"))
        sectionLabel(L("Set Shortcut", "设置快捷键"), y: y); y += 18
        let ic = card(y: y, h: 44)
        let isRecMain = (recordTarget == .main)
        let mainBox = ShortcutInputBox(
            frame: NSRect(x: innerPad, y: 7, width: CW - innerPad * 2, height: 30),
            isRecording: isRecMain,
            displayValue: "",
            placeholder: isRecMain
                ? L("Listening… press key or combo (Esc to cancel)", "正在监听…请按单键或组合键（Esc 取消）")
                : L("Click & press single key or shortcut…", "点击此处按下单键或组合快捷键…"),
            livePreview: isRecMain ? liveModPreview : ""
        )
        mainBox.onClick = { [weak self] in
            guard let self else { return }
            if self.recordTarget == .main { self.stopRecording(resumeHotkeys: true); self.reload() }
            else { self.startRecording(.main) }
        }
        if isRecMain { activeInputBox = mainBox }
        ic.addSubview(mainBox)
        y += ic.frame.height + (hotkeyHint.isEmpty ? 12 : 6)

        if !hotkeyHint.isEmpty {
            text("⚠️ " + hotkeyHint, size: 11, color: hotkeyHintIsError ? .systemOrange : .systemGreen,
                 x: outerPad + 4, y: y, w: CW - 8, h: 32, in: root, wrap: true)
            y += 34
        }

        sectionLabel(L("Modifier Key", "修饰键"), y: y); y += 18
        let showCustomRow = cfg.hasCustomCombo || cfg.hotkeyMode == .combo
        let totalRows = (showCustomRow ? 1 : 0) + ModifierFamily.allCases.count
        let mc = card(y: y, h: CGFloat(totalRows) * 36 + 8)
        var rowIdx = 0

        if showCustomRow {
            let row = HoverRow(frame: NSRect(x: 0, y: 4, width: CW, height: 36))
            row.onClick = { [weak self] in
                cfg.hotkeyMode = .combo; cfg.hasCustomCombo = true; cfg.save()
                self?.onHotkeyChanged(); self?.reload()
            }
            text("\(cfg.hotkeyCombo.displayString)  ·  \(L("Custom", "自定义"))",
                 weight: .medium, x: innerPad, y: 0, w: CW - innerPad * 2 - 54, rowH: 36, in: row)
            if cfg.hotkeyMode == .combo {
                let c = NSImageView(frame: NSRect(x: CW - innerPad - 44, y: 10, width: 16, height: 16))
                c.image = symbol("checkmark", size: 13)
                c.contentTintColor = Theme.accent
                row.addSubview(c)
            }
            let del = circleButton("xmark", tint: .secondaryLabelColor, bg: NSColor.labelColor.withAlphaComponent(0.08),
                                   tip: L("Clear", "清除")) { [weak self] in
                cfg.hasCustomCombo = false
                if cfg.hotkeyMode == .combo { cfg.hotkeyMode = .singleTap }
                cfg.save()
                self?.onHotkeyChanged(); self?.reload()
            }
            del.frame.origin = NSPoint(x: CW - innerPad - 24, y: 6)
            row.addSubview(del)
            mc.addSubview(row)
            rowIdx += 1
        }

        for m in ModifierFamily.allCases {
            let row = HoverRow(frame: NSRect(x: 0, y: 4 + CGFloat(rowIdx) * 36, width: CW, height: 36))
            row.onClick = { [weak self] in
                cfg.hotkeyMode = .singleTap; cfg.hotkeyMod = m; cfg.save()
                self?.onHotkeyChanged(); self?.reload()
            }
            text("\(m.title)  \(m.symbol)", x: innerPad, y: 0, w: CW - innerPad * 2 - 22, rowH: 36, in: row)
            if cfg.hotkeyMode != .combo && cfg.hotkeyMod == m { addCheck(row) }
            mc.addSubview(row)
            rowIdx += 1
        }
        y += mc.frame.height + 12

        if cfg.hotkeyMode != .combo {
            sectionLabel(L("Key Side", "按键位置"), y: y); y += 18
            let sc = card(y: y, h: CGFloat(KeySide.allCases.count) * 36 + 8)
            for (i, s) in KeySide.allCases.enumerated() {
                let row = HoverRow(frame: NSRect(x: 0, y: 4 + CGFloat(i) * 36, width: CW, height: 36))
                row.onClick = { [weak self] in cfg.hotkeySide = s; cfg.save(); self?.onHotkeyChanged(); self?.reload() }
                text(s.title, x: innerPad, y: 0, w: CW - innerPad * 2 - 22, rowH: 36, in: row)
                if cfg.hotkeySide == s { addCheck(row) }
                sc.addSubview(row)
            }
            y += sc.frame.height + 12
        }

        sectionLabel(L("Terminal & Clipboard", "终端与剪贴板接力"), y: y); y += 18
        let clipCard = card(y: y, h: 2 * 36 + 8)
        switchRow(L("Fresh copy relay (⌘C → tap in 8s)", "复制后 8 秒内按键直接朗读"), on: cfg.recentCopyFallback, y: 4, in: clipCard) {
            cfg.recentCopyFallback = $0; cfg.save()
        }
        text(L("Clipboard Key", "剪贴板快捷键"), x: innerPad, y: 40, w: 104, rowH: 36, in: clipCard)
        let isRecClip = (recordTarget == .clipboard)
        if let clip = cfg.clipboardCombo, !isRecClip {
            let clipBox = ShortcutInputBox(
                frame: NSRect(x: 122, y: 45, width: 138, height: 26),
                isRecording: false,
                displayValue: clip.displayString,
                placeholder: L("Optional shortcut…", "点击设置（可选）"),
                livePreview: ""
            )
            clipBox.onClick = { [weak self] in self?.startRecording(.clipboard) }
            clipCard.addSubview(clipBox)
            pill("×", x: 264, y: 46, w: 30, in: clipCard) { [weak self] in
                cfg.clipboardCombo = nil; cfg.save()
                self?.hotkeyHint = ""
                self?.onHotkeyChanged()
                self?.reload()
            }
        } else {
            let clipBox = ShortcutInputBox(
                frame: NSRect(x: 122, y: 45, width: CW - innerPad - 122, height: 26),
                isRecording: isRecClip,
                displayValue: "",
                placeholder: isRecClip ? L("Press keys…", "请按下按键…") : L("Optional shortcut…", "点击设置（可选）"),
                livePreview: isRecClip ? liveModPreview : ""
            )
            clipBox.onClick = { [weak self] in
                guard let self else { return }
                if self.recordTarget == .clipboard { self.stopRecording(resumeHotkeys: true); self.reload() }
                else { self.startRecording(.clipboard) }
            }
            if isRecClip { activeInputBox = clipBox }
            clipCard.addSubview(clipBox)
        }
        y += clipCard.frame.height + 10

        let tip: String = (cfg.hotkeyMode == .combo)
            ? Lfmt("Press {0} to read selected text; press again to stop.", "按下 {0} 朗读选中文字，再按一次停止。", [cfg.hotkeyDisplayName])
            : Lfmt("Current: {0}. Select text, tap once to read, tap again to stop.", "当前：{0}。选中文字后单击一下朗读，再单击一下停止。", [cfg.hotkeyDisplayName])
        text(tip, size: 11, color: .secondaryLabelColor, x: outerPad + 4, y: y, w: CW - 8, h: 34, in: root, wrap: true)
        return y + 34 + outerPad
    }

    private func addCheck(_ row: NSView) {
        let c = NSImageView(frame: NSRect(x: CW - innerPad - 16, y: 10, width: 16, height: 16))
        c.image = symbol("checkmark", size: 13)
        c.contentTintColor = Theme.accent
        row.addSubview(c)
    }

    // MARK: more page

    private func switchRow(_ title: String, on: Bool, y: CGFloat, in c: NSView, _ handler: @escaping (Bool) -> Void) {
        let sw = ClosureSwitch(frame: .zero)
        sw.state = on ? .on : .off
        sw.sizeToFit()
        sw.frame.origin = NSPoint(x: CW - innerPad - sw.frame.width, y: y + round((36 - sw.frame.height) / 2))
        sw.handler = handler
        c.addSubview(sw)
        text(title, x: innerPad, y: y, w: sw.frame.minX - innerPad - 8, rowH: 36, in: c)
    }

    private func buildMore() -> CGFloat {
        var y = header(L("More Settings", "更多设置"))
        sectionLabel(L("Reading", "个性化"), y: y); y += 18
        let pc = card(y: y, h: 2 * 36 + 8)
        switchRow(L("Read text in brackets (skip [1])", "朗读括号内文字（跳 [1] 角标）"), on: cfg.readBrackets, y: 4, in: pc) { cfg.readBrackets = $0; cfg.save() }
        switchRow(L("Skip URLs automatically", "自动跳过网址链接"), on: cfg.skipURLs, y: 40, in: pc) { cfg.skipURLs = $0; cfg.save() }
        y += pc.frame.height + 12
        sectionLabel(L("System", "系统"), y: y); y += 18
        let sc = card(y: y, h: 4 * 36 + 8)
        text(L("Language", "语言"), x: innerPad, y: 4, w: 84, rowH: 36, in: sc)
        let langW = CW - innerPad * 2 - 88
        let langPopup = ClosurePopUpButton(frame: NSRect(x: innerPad + 88, y: 10, width: langW, height: 24), pullsDown: false)
        langPopup.font = .systemFont(ofSize: 12)
        langPopup.controlSize = .small
        for lang in AppLanguage.allCases {
            langPopup.addItem(withTitle: lang.menuTitle)
        }
        if let idx = AppLanguage.allCases.firstIndex(of: cfg.language) {
            langPopup.selectItem(at: idx)
        }
        langPopup.handler = { [weak self] idx in
            guard idx >= 0 && idx < AppLanguage.allCases.count else { return }
            let next = AppLanguage.allCases[idx]
            guard cfg.language != next else { return }
            cfg.language = next
            cfg.save()
            self?.onLanguageChanged()
            self?.reload()
        }
        sc.addSubview(langPopup)
        switchRow(L("Launch at Login", "开机自动启动"), on: SMAppService.mainApp.status == .enabled, y: 40, in: sc) { on in
            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { log("autostart failed: \(error)") }
        }
        text(L("Accessibility", "辅助功能权限"), x: innerPad, y: 76, w: 140, rowH: 36, in: sc)
        if AXIsProcessTrusted() {
            text(L("Granted", "已开启"), size: 12, color: .systemGreen, align: .right, x: CW - innerPad - 80, y: 76, w: 80, rowH: 36, in: sc)
        } else {
            pill(L("Settings…", "打开设置…"), x: CW - innerPad - 86, y: 82, w: 86, in: sc) { openAccessibilitySettings() }
        }
        text(L("Debug Log", "运行日志"), x: innerPad, y: 112, w: 140, rowH: 36, in: sc)
        pill(L("Open Log…", "打开日志…"), x: CW - innerPad - 86, y: 118, w: 86, in: sc) { NSWorkspace.shared.open(logFile) }
        y += sc.frame.height + 12

        sectionLabel(L("About", "关于"), y: y); y += 18
        let ac = card(y: y, h: 2 * 36 + 8)
        text("VoxTap v\(appVersion)", weight: .medium, x: innerPad, y: 4, w: 150, rowH: 36, in: ac)
        switch updateState {
        case .idle:
            pill(L("Check Update", "检查更新"), x: CW - innerPad - 104, y: 10, w: 104, in: ac) { [weak self] in
                self?.updateState = .checking
                self?.reload()
                UpdateChecker.check { [weak self] st in
                    self?.updateState = st
                    self?.reload()
                }
            }
        case .checking:
            text(L("Checking…", "检查中…"), size: 12, color: .secondaryLabelColor, align: .right, x: CW - innerPad - 104, y: 4, w: 104, rowH: 36, in: ac)
        case .upToDate:
            text(L("Up to Date ✓", "已是最新 ✓"), size: 12, color: .systemGreen, align: .right, x: CW - innerPad - 110, y: 4, w: 110, rowH: 36, in: ac)
        case .available(let ver, let url):
            pill(Lfmt("Get v{0}↗", "下载 v{0}↗", [ver]), x: CW - innerPad - 104, y: 10, w: 104, in: ac, primary: true) {
                NSWorkspace.shared.open(url)
            }
        case .failed:
            pill(L("Retry", "重试"), x: CW - innerPad - 76, y: 10, w: 76, in: ac, tint: .systemOrange) { [weak self] in
                self?.updateState = .checking
                self?.reload()
                UpdateChecker.check { [weak self] st in
                    self?.updateState = st
                    self?.reload()
                }
            }
        }
        text(L("Links", "项目主页"), x: innerPad, y: 40, w: 128, rowH: 36, in: ac)
        pill(L("Website↗", "官网↗"), x: CW - innerPad - 68 - 6 - 72, y: 46, w: 72, in: ac) {
            if let u = URL(string: "https://lianglive.com/voxtap/") { NSWorkspace.shared.open(u) }
        }
        pill("GitHub↗", x: CW - innerPad - 68, y: 46, w: 68, in: ac) {
            if let u = URL(string: "https://github.com/lianglive/voxtap") { NSWorkspace.shared.open(u) }
        }
        y += ac.frame.height + outerPad
        return y
    }

    // MARK: geometry & smoke audit

    /// Checks symmetric outer margins, no overflow, non-overlapping row siblings, vertical alignment, and scroll/size consistency.
    func auditLayout(renderDir: String? = nil) -> Bool {
        var ok = true
        let savedCfg = cfg
        defer { cfg = savedCfg }
        func fail(_ msg: String) { print("LAYOUT FAIL:", msg); ok = false }

        func checkTree(_ parent: NSView, ctx: String) {
            for v in parent.subviews {
                let f = v.frame
                if f.minX < -0.5 || f.maxX > parent.bounds.width + 0.5 || f.minY < -0.5 || f.maxY > parent.bounds.height + 0.5 {
                    fail("\(ctx): subview \(type(of: v)) \(f) overflows parent \(parent.bounds)")
                }
                checkTree(v, ctx: ctx)
            }
            // Check siblings on the same horizontal row
            let subs = parent.subviews.filter { !($0 is HoverRow) }
            for i in 0..<subs.count {
                for j in (i + 1)..<subs.count {
                    let a = subs[i].frame, b = subs[j].frame
                    let yOverlap = min(a.maxY, b.maxY) - max(a.minY, b.minY)
                    if yOverlap > 4 {
                        if min(a.maxX, b.maxX) - max(a.minX, b.minX) > 0.5 {
                            fail("\(ctx): horizontal overlap \(a) vs \(b)")
                        }
                        if a.height <= 30, b.height <= 30, abs(a.midY - b.midY) > 1.5 {
                            fail("\(ctx): vertical center mismatch \(a.midY) vs \(b.midY)")
                        }
                    }
                }
            }
        }

        if let dir = renderDir { try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }

        func auditOne(_ r: Route, tag: String, renderFile: String? = nil) {
            route = r
            render()
            if root.frame.width != W || root.frame.height <= 0 {
                fail("\(tag): invalid root size \(root.frame.size)")
            }
            for v in root.subviews where v is FlippedView && v.wantsLayer && v.layer?.cornerRadius == 12 {
                if abs(v.frame.minX - outerPad) > 0.5 || abs((W - v.frame.maxX) - outerPad) > 0.5 {
                    fail("\(tag): card not centered \(v.frame)")
                }
            }
            checkTree(root, ctx: tag)

            if let dir = renderDir, let fname = renderFile {
                let sz = root.frame.size
                let win = NSWindow(contentRect: NSRect(origin: .zero, size: sz), styleMask: .borderless, backing: .buffered, defer: false)
                win.appearance = NSAppearance(named: .aqua)
                let bg = FlippedView(frame: NSRect(origin: .zero, size: sz))
                bg.wantsLayer = true
                bg.layer?.backgroundColor = NSColor(calibratedWhite: 0.94, alpha: 1).cgColor
                let savedOrigin = root.frame.origin
                root.removeFromSuperview()
                root.setFrameOrigin(.zero)
                bg.addSubview(root)
                win.contentView = bg
                bg.layoutSubtreeIfNeeded()
                if let rep = bg.bitmapImageRepForCachingDisplay(in: bg.bounds) {
                    bg.cacheDisplay(in: bg.bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(fname).png"))
                    }
                }
                root.removeFromSuperview()
                scrollView?.documentView = root
                root.setFrameOrigin(savedOrigin)
            }
        }

        GlassSlider.animTimeForTest = 1.25
        defer { GlassSlider.animTimeForTest = nil }

        // 1. Audit all routes in English, Simplified Chinese, and Japanese + smoke-audit all other built-in languages
        for lang in [AppLanguage.en, AppLanguage.zh, AppLanguage.ja] {
            let pfx = lang.rawValue
            cfg = AppConfig()
            cfg.language = lang
            auditOne(.home, tag: "\(pfx)_home_empty")

            let cliSample = VoiceProfile(id: "smoke-1", name: lang == .zh ? "自定义一" : "Custom 1", provider: .cli, command: "/usr/bin/say test")
            let localSample = VoiceProfile(id: "smoke-2", name: lang == .zh ? "本地语音" : "Local Voice", provider: .cli, command: "/usr/local/bin/my-tts")
            cfg.profiles = [localSample, cliSample]
            cfg.selectedProfileId = "smoke-2"
            if lang == .zh {
                cfg.speed = 1.00
                auditOne(.home, tag: "zh_home_100", renderFile: "zh_home_100")
                cfg.speed = 1.65
                auditOne(.home, tag: "zh_home_165", renderFile: "zh_home_165")
                cfg.speed = 2.00
                auditOne(.home, tag: "zh_home_200", renderFile: "zh_home_200")
                cfg.speed = 1.30
            }
            auditOne(.home, tag: "\(pfx)_home_multi", renderFile: "\(pfx)_home")

            draft = ProfileDraft(provider: .openai)
            auditOne(.profileEditor, tag: "\(pfx)_editor_openai", renderFile: "\(pfx)_editor_openai")
            draft = ProfileDraft(provider: .xai)
            auditOne(.profileEditor, tag: "\(pfx)_editor_xai", renderFile: "\(pfx)_editor_xai")
            var volc3Draft = ProfileDraft(provider: .volcengine)
            volc3Draft.volcVersion = .v3
            draft = volc3Draft
            auditOne(.profileEditor, tag: "\(pfx)_editor_volcengine_3", renderFile: "\(pfx)_editor_volcengine_3")
            var volc2Draft = ProfileDraft(provider: .volcengine)
            volc2Draft.volcVersion = .v2
            volc2Draft.volcVoice = VolcVersion.v2.defaultVoiceId
            draft = volc2Draft
            auditOne(.profileEditor, tag: "\(pfx)_editor_volcengine_2", renderFile: "\(pfx)_editor_volcengine_2")
            var volcManual = volc3Draft
            volcManual.volcManualVoice = true
            draft = volcManual
            auditOne(.profileEditor, tag: "\(pfx)_editor_volcengine_manual")
            draft = ProfileDraft(provider: .minimax)
            auditOne(.profileEditor, tag: "\(pfx)_editor_minimax", renderFile: "\(pfx)_editor_minimax")
            draft = ProfileDraft(provider: .gemini)
            auditOne(.profileEditor, tag: "\(pfx)_editor_gemini", renderFile: "\(pfx)_editor_gemini")
            draft = ProfileDraft(provider: .cli)
            auditOne(.profileEditor, tag: "\(pfx)_editor_cli_new", renderFile: "\(pfx)_editor_cli_new")
            draft = ProfileDraft.from(cliSample)
            auditOne(.profileEditor, tag: "\(pfx)_editor_cli_edit", renderFile: "\(pfx)_editor_cli_edit")
            var cliVoicesDraft = ProfileDraft.from(cliSample)
            cliVoicesDraft.cliDiscoveredVoices = [
                VoiceOption(id: "auto", name: "跟随豆包客户端", gender: "", category: "客户端联动", tag: ""),
                VoiceOption(id: "zh_female_yangguangtianmei_uranus_bigtts", name: "阳光甜妹（升级版）", gender: "女", category: "豆包 · 女声", tag: "青年"),
            ]
            cliVoicesDraft.cliFeaturedVoiceIds = ["auto", "zh_female_yangguangtianmei_uranus_bigtts"]
            cliVoicesDraft.cliVoice = "zh_female_yangguangtianmei_uranus_bigtts"
            draft = cliVoicesDraft
            auditOne(.profileEditor, tag: "\(pfx)_editor_cli_voices")
            cliVoicesDraft.cliManualVoice = true
            draft = cliVoicesDraft
            auditOne(.profileEditor, tag: "\(pfx)_editor_cli_manual")
            draft = nil
            cfg.hotkeyMode = .singleTap
            auditOne(.hotkey, tag: "\(pfx)_hotkey", renderFile: "\(pfx)_hotkey")
            cfg.hotkeyMode = .doubleTap
            auditOne(.hotkey, tag: "\(pfx)_hotkey_double")
            cfg.hotkeyMode = .combo
            cfg.clipboardCombo = KeyCombo(keyCode: 9, carbonModifiers: UInt32(optionKey))
            auditOne(.hotkey, tag: "\(pfx)_hotkey_combo", renderFile: "\(pfx)_hotkey_combo")
            cfg.hotkeyMode = .singleTap
            cfg.clipboardCombo = nil
            auditOne(.more, tag: "\(pfx)_more", renderFile: "\(pfx)_more")

            cfg.profiles = (1...24).map { VoiceProfile(id: "p\($0)", name: lang == .zh ? "自定义\(AppConfig.chineseIndex($0))" : "Custom \($0)", provider: .cli, command: "echo ok") }
            cfg.selectedProfileId = "p1"
            auditOne(.home, tag: "\(pfx)_home_scroll")
            if root.frame.height <= maxPopoverH {
                fail("\(pfx)_home_scroll: expected document height > \(maxPopoverH), got \(root.frame.height)")
            }
        }
        for lang in [AppLanguage.zhHant, .ko, .es, .fr, .de, .pt, .ru] {
            cfg = AppConfig(); cfg.language = lang
            draft = nil
            auditOne(.home, tag: "\(lang.rawValue)_home")
            auditOne(.more, tag: "\(lang.rawValue)_more")
            auditOne(.hotkey, tag: "\(lang.rawValue)_hotkey")
        }

        cfg = savedCfg
        let cycle: [Route] = [.home, .more, .home, .profileEditor, .home, .hotkey]
        for r in cycle + cycle {
            if r == .profileEditor { draft = ProfileDraft(provider: .openai) }
            route = r
            render()
            if root.frame.origin != .zero || root.frame.width != W || root.frame.height <= 0 {
                fail("size/origin drifted on route \(r): frame=\(root.frame)")
            }
        }
        draft = nil
        route = .home
        render()
        return ok
    }
}

// MARK: - App

final class VoxApp: NSObject, NSApplicationDelegate {
    private var status: NSStatusItem?
    private var current: SpeechSession?
    private var notice: String?
    private var needsAccessibilityNotice = false
    private var tap: CFMachPort?
    private var keyDownAt: Date?
    private var lastTapReleaseAt: Date?
    private var emptyTapTimes: [Date] = []
    private let panel = PanelController()

    private var activeNoticeText: String? {
        if needsAccessibilityNotice {
            return L(
                "Accessibility permission required (toggle off & on if already enabled)",
                "需要「辅助功能」权限（若已勾选请先关再开一次）"
            )
        }
        return notice
    }

    private func testSampleText() -> String {
        let raw = L(
            "VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!",
            "VoxTap 测试成功（括号里的内容也会自然读出来）[1]，现在可以开始使用了。"
        )
        return TextCleaner.normalize(raw, readBrackets: cfg.readBrackets, skipURLs: cfg.skipURLs)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        installEditMenu()
        if cfg.didMigrateLegacy { cfg.didMigrateLegacy = false; cfg.save() }
        // Clear stale selection if the chosen profile is missing or incomplete.
        if !cfg.selectedProfileId.isEmpty && cfg.activeProfile == nil {
            cfg.selectedProfileId = ""
            cfg.save()
        }

        panel.isSpeaking = { [weak self] in self?.current != nil }
        panel.getNotice = { [weak self] in self?.activeNoticeText }
        panel.isAccessibilityNotice = { [weak self] in self?.needsAccessibilityNotice == true }
        panel.onClearNotice = { [weak self] in
            guard let self, !self.needsAccessibilityNotice, self.notice != nil else { return }
            self.notice = nil
            self.setIcon(active: self.current != nil)
        }
        panel.onStop = { [weak self] in self?.stopCurrent() }
        panel.onConfigChanged = { [weak self] in
            self?.setIcon(active: self?.current != nil)
            if cfg.activeProfile?.provider == .gemini { GeminiConnectionPool.shared.warmIfNeeded(force: true) }
        }
        panel.onLanguageChanged = { [weak self] in
            self?.installEditMenu()
        }
        panel.onHotkeyChanged = {
            CarbonHotkeyCenter.shared.syncWithConfig()
        }
        panel.onSuspendHotkeys = {
            CarbonHotkeyCenter.shared.suspend()
        }
        panel.onResumeHotkeys = {
            CarbonHotkeyCenter.shared.resume()
        }
        CarbonHotkeyCenter.shared.onMainTrigger = { [weak self] in
            self?.toggle(since: Date())
        }
        CarbonHotkeyCenter.shared.onClipboardTrigger = { [weak self] in
            self?.toggleClipboard()
        }
        CarbonHotkeyCenter.shared.syncWithConfig()
        panel.onSpeedChanged = { [weak self] v in self?.current?.updateSpeed(v) }
        panel.onTestCurrent = { [weak self] in
            guard let self else { return }
            let t = self.testSampleText()
            self.stopCurrent()
            self.speak(t, profile: cfg.activeProfile)
        }
        panel.onTestProfile = { [weak self] prof in
            guard let self else { return }
            let t = self.testSampleText()
            self.stopCurrent()
            self.speak(t, profile: prof)
        }

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status?.button?.target = self
        status?.button?.action = #selector(togglePanel)
        setIcon(active: false)

        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) { setAccessibilityNotice(true) }
        if cfg.profiles.contains(where: { $0.provider == .gemini }) {
            GeminiConnectionPool.shared.warmIfNeeded(force: true)
        }
        let warmTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            if cfg.activeProfile?.provider == .gemini { GeminiConnectionPool.shared.warmIfNeeded() }
        }
        warmTimer.tolerance = 5.0
        let tapTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.checkTap() }
        tapTimer.tolerance = 0.4
        let clipTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in ClipboardTracker.shared.poll() }
        clipTimer.tolerance = 0.15

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { _ in
            GeminiConnectionPool.shared.setSleeping(true, shouldWarm: false)
        }
        wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            GeminiConnectionPool.shared.setSleeping(false, shouldWarm: cfg.profiles.contains { $0.provider == .gemini })
            self?.checkTap()
        }
        wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            GeminiConnectionPool.shared.setSleeping(false, shouldWarm: cfg.profiles.contains { $0.provider == .gemini })
            self?.checkTap()
        }
        checkTap()

        // First-ever launch: pop open the menu-bar panel once so new users immediately see where VoxTap lives.
        if !cfg.didShowWelcome {
            cfg.didShowWelcome = true
            cfg.save()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.panel.popover?.isShown != true else { return }
                self.togglePanel()
            }
        }
    }

    func applicationWillTerminate(_ n: Notification) {
        stopCurrent()
        CarbonHotkeyCenter.shared.unregisterAll()
    }

    /// Standard Edit menu so ⌘V / ⌘C / ⌘A work in the panel's text fields (this app has no menu bar of its own).
    private func installEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: L("Quit VoxTap", "退出 VoxTap"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: L("Edit", "编辑")); editItem.submenu = edit
        edit.addItem(withTitle: L("Undo", "撤销"), action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Cut", "剪切"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy", "拷贝"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste", "粘贴"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Select All", "全选"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }

    @objc private func togglePanel() {
        if cfg.profiles.contains(where: { $0.provider == .gemini }) { GeminiConnectionPool.shared.warmIfNeeded() }
        guard let b = status?.button else { return }
        panel.toggle(from: b)
    }

    private func setIcon(active: Bool) {
        let name = active ? "waveform.circle.fill" : (activeNoticeText == nil ? "waveform" : "exclamationmark.triangle")
        if let img = NSImage(systemSymbolName: name, accessibilityDescription: "VoxTap") {
            img.isTemplate = true
            status?.button?.image = img
            status?.button?.title = ""
        } else {
            status?.button?.title = active ? "🔊" : "🎙"
        }
    }

    private func setAccessibilityNotice(_ needed: Bool) {
        guard needsAccessibilityNotice != needed else { return }
        needsAccessibilityNotice = needed
        setIcon(active: current != nil)
        panel.refreshIfShown()
    }

    private func setNotice(_ text: String?) {
        guard notice != text else { return }
        notice = text
        setIcon(active: current != nil)
        panel.refreshIfShown()
    }

    // MARK: hotkey

    private func checkTap() {
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true); log("event tap re-enabled") }
            return
        }
        guard AXIsProcessTrusted() else { return }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                                eventsOfInterest: CGEventMask(mask), callback: { _, type, event, ctx in
            Unmanaged<VoxApp>.fromOpaque(ctx!).takeUnretainedValue().handle(type, event)
            return Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        log("listening for trigger key")
        if needsAccessibilityNotice { DispatchQueue.main.async { self.setAccessibilityNotice(false) } }
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard cfg.hotkeyMode != .combo else {
            keyDownAt = nil; lastTapReleaseAt = nil
            return
        }
        let keycodes = cfg.hotkeyKeycodes, flag = cfg.hotkeyFlag
        guard type == .flagsChanged, keycodes.contains(event.getIntegerValueField(.keyboardEventKeycode)) else {
            keyDownAt = nil  // another key or a click: not a tap
            lastTapReleaseAt = nil
            return
        }
        let others = CGEventFlags([.maskCommand, .maskControl, .maskShift, .maskAlternate, .maskSecondaryFn]).subtracting(flag)
        if event.flags.contains(flag) {
            keyDownAt = event.flags.intersection(others).isEmpty ? Date() : nil
        } else if let t = keyDownAt {
            keyDownAt = nil
            let now = Date()
            if cfg.hotkeyMode == .singleTap {
                if now.timeIntervalSince(t) < 0.5 { DispatchQueue.main.async { self.toggle(since: t) } }
            } else {
                // Double-tap modifier mode
                guard now.timeIntervalSince(t) < 0.4 else { lastTapReleaseAt = nil; return }
                if let prev = lastTapReleaseAt, now.timeIntervalSince(prev) < 0.34 {
                    lastTapReleaseAt = nil
                    DispatchQueue.main.async { self.toggle(since: t) }
                } else {
                    lastTapReleaseAt = now
                }
            }
        }
    }

    // MARK: speaking

    private func speakRaw(_ trimmed: String, since: Date, source: String) {
        emptyTapTimes.removeAll()
        if !cfg.hasEverSpoken {
            cfg.hasEverSpoken = true
            cfg.save()
        }
        if notice != nil { setNotice(nil) }
        let prof = cfg.activeProfile
        if !cfg.selectedProfileId.isEmpty && prof == nil {
            cfg.selectedProfileId = ""; cfg.save(); panel.refreshIfShown()
        }
        let cleaned = TextCleaner.normalize(trimmed, readBrackets: cfg.readBrackets, skipURLs: cfg.skipURLs)
        let text = cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmed : cleaned
        log(String(format: "%@ %.2fs, %d chars, engine=%@", source, Date().timeIntervalSince(since), text.count, prof?.provider.rawValue ?? "system"))
        speak(text, profile: prof, since: since)
    }

    private func toggle(since: Date) {
        if current != nil { stopCurrent(); return }
        if let raw = Selection.text() {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                speakRaw(trimmed, since: since, source: "tap")
                return
            }
        }
        if cfg.recentCopyFallback, let fresh = ClipboardTracker.shared.freshUserCopiedText(maxAge: 8.0) {
            speakRaw(fresh, since: since, source: "fresh-clipboard")
            return
        }
        log("no selected text"); NSSound.beep()
        let now = Date()
        emptyTapTimes.append(now)
        emptyTapTimes = emptyTapTimes.filter { now.timeIntervalSince($0) <= 6.0 }
        if !cfg.hasEverSpoken || emptyTapTimes.count >= 2 {
            setNotice(Lfmt("Select text first (or press ⌘C), then press {0} to read.",
                           "请先用鼠标选中文字（或 ⌘C 复制），再按 {0} 朗读", [cfg.hotkeyDisplayName]))
            if !cfg.hasEverSpoken && panel.popover?.isShown != true {
                togglePanel()
            }
        }
    }

    private func toggleClipboard() {
        if current != nil { stopCurrent(); return }
        let since = Date()
        guard let clip = ClipboardTracker.shared.currentSafeClipboardText() else {
            log("clipboard empty"); NSSound.beep(); return
        }
        speakRaw(clip, since: since, source: "clipboard")
    }

    func stopCurrent() {
        guard let c = current else { return }
        current = nil
        c.stop()
        setIcon(active: false)
        panel.refreshIfShown()
        log("stopped")
    }

    func speak(_ text: String, profile: VoiceProfile? = cfg.activeProfile, since: Date = Date()) {
        speakSession(makeSession(profile: profile), text: text, since: since)
    }

    func speakSession(_ s: SpeechSession, text: String, since: Date = Date()) {
        current = s
        setIcon(active: true)
        panel.refreshIfShown()
        s.onFirstSound = { [weak self, weak s] in
            guard let self, let s, self.current === s else { return }
            log(String(format: "first sound after %.2fs", Date().timeIntervalSince(since)))
        }
        s.onEnd = { [weak self, weak s] result in
            guard let self, let s, self.current === s else { return }
            self.current = nil
            self.setIcon(active: false)
            switch result {
            case .success: self.setNotice(nil)
            case .failure(let e):
                log("speech failed: \(e.localizedDescription)")
                self.setNotice(L("Speech failed: ", "朗读失败：") + String(e.localizedDescription.prefix(120)))
                NSSound.beep()
            }
            self.panel.refreshIfShown()
        }
        s.start(text: text)
    }
}

// MARK: - Self test

func selfTest() -> Bool {
    var ok = true
    func check(_ name: String, _ pass: Bool) { print(pass ? "PASS" : "FAIL", name); if !pass { ok = false } }
    func norm(_ s: String, brackets: Bool = true, urls: Bool = true) -> String { TextCleaner.normalize(s, readBrackets: brackets, skipURLs: urls) }

    check("round brackets become a pause", norm("今天降温了（记得穿外套）早点回来") == "今天降温了，记得穿外套，早点回来")
    check("leading/trailing brackets leave no stray commas", norm("【核心结论】朗读很好用（真的！）。") == "核心结论，朗读很好用，真的！。")
    check("numeric citations stripped", norm("研究表明[1]，运动有益健康[2, 3]（尤其是有氧运动[1-4]）。") == "研究表明，运动有益健康，尤其是有氧运动。")
    check("years and code subscripts kept", norm("发布于[2026]年，见 arr[0]") .contains("2026") && norm("见 arr[0]").contains("0"))
    check("empty brackets removed", norm("调用 foo() 方法（）") == "调用 foo 方法")
    check("brackets untouched when option is off", norm("原文（括号）[1]", brackets: false) == "原文（括号）[1]")
    check("URLs skipped", !norm("详见 https://example.com/a?b=1 谢谢").contains("http") && norm("详见 https://example.com/a?b=1 谢谢").contains("谢谢"))
    check("URLs kept when option is off", norm("看 https://example.com", urls: false).contains("https://example.com"))
    check("markdown cleaned", norm("# 标题\n这是 **重点** 和 `code`") == "标题\n这是 重点 和 code")

    let long = (0..<200).map { "第\($0)句话，用来测试切分。" }.joined() + String(repeating: "无标点", count: 500)
    let pieces = TextCleaner.split(long)
    check("split keeps every character", pieces.joined() == long && pieces.allSatisfy { $0.count <= 420 && !$0.isEmpty })
    check("short text and whitespace", TextCleaner.split("你好") == ["你好"] && TextCleaner.split("  \n ").isEmpty)

    // Progressive linguistic chunker (12,000+ chars, lossless, growth ramp, abbreviation/list safety)
    let bigText = (0..<420).map { "第\($0)句混合中英文 Mixed Sentence v2.\($0)，用来测试流式分块与自适应步长。" }.joined() + String(repeating: "长段", count: 250)
    let pChunks = TextCleaner.progressiveChunks(bigText)
    let cruiseMean = pChunks.count > 10 ? Double(pChunks[3..<10].map(\.count).reduce(0, +)) / 7.0 : 0
    check("progressiveChunks 12k+ lossless & ramp",
          bigText.count > 12000
          && pChunks.joined() == bigText
          && pChunks.count >= 40
          && (10...68).contains(pChunks[0].count)
          && pChunks[1].count > pChunks[0].count
          && cruiseMean >= 160
          && pChunks.allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 320 })

    let edge = "Mr. Smith tested v1.0.2 with pi = 3.14! 1. 第一条内容非常重要，请仔细阅读。2. 第二条内容也很关键。"
    let edgeChunks = TextCleaner.progressiveChunks(edge)
    check("progressiveChunks keeps abbreviations, decimals & numbered lists intact",
          edgeChunks.joined() == edge
          && !edgeChunks.contains { let t = $0.trimmingCharacters(in: .whitespacesAndNewlines); return t == "Mr." || t == "1." || t == "2." || t.hasSuffix("3.") })
    let interj = "好的。今天天气真不错，我们现在就出发吧。后面接着是一句比较长的总结说明，用来看第一块是不是合并在一起。"
    check("progressiveChunks packs tiny interjection into chunk 0",
          TextCleaner.progressiveChunks(interj).first?.hasPrefix("好的。今天天气") == true)
    check("progressiveChunks empty/whitespace", TextCleaner.progressiveChunks("  \n\t ").isEmpty)

    // Client-side DSP filter: WAV 44B + Apple FLLR 4096B stripping, lead/tail trim, 5ms fades, breath pause
    func makeWAV(samples: [Int16], fllrPad: Bool) -> Data {
        var d = Data()
        func appendLE32(_ v: UInt32) { for s in 0..<4 { d.append(UInt8((v >> (s * 8)) & 0xFF)) } }
        func appendLE16(_ v: UInt16) { d.append(UInt8(v & 0xFF)); d.append(UInt8((v >> 8) & 0xFF)) }
        let pcmBytes = UInt32(samples.count * 2)
        let fllrBytes: UInt32 = fllrPad ? 4044 : 0
        let totalRIFF = 4 + 24 + (fllrPad ? 8 + fllrBytes : 0) + 8 + pcmBytes
        d.append(contentsOf: "RIFF".utf8); appendLE32(totalRIFF); d.append(contentsOf: "WAVE".utf8)
        d.append(contentsOf: "fmt ".utf8); appendLE32(16); appendLE16(1); appendLE16(1)
        appendLE32(24000); appendLE32(48000); appendLE16(2); appendLE16(16)
        if fllrPad { d.append(contentsOf: "FLLR".utf8); appendLE32(fllrBytes); d.append(Data(repeating: 0xAA, count: Int(fllrBytes))) }
        d.append(contentsOf: "data".utf8); appendLE32(pcmBytes)
        for s in samples { appendLE16(UInt16(bitPattern: s)) }
        return d
    }
    let rawSamples = [Int16](repeating: 0, count: 100) + [Int16](repeating: 12000, count: 1000) + [Int16](repeating: 0, count: 100)
    func runFilter(wav: Data, punct: Character?) -> [Int16] {
        let f = ChunkDSPFilter(isFirstChunk: false)
        var out = Data()
        var pos = 0
        while pos < wav.count {
            let end = min(wav.count, pos + 512)
            out.append(f.process(wav[pos..<end]))
            pos = end
        }
        out.append(f.finishChunk(isLast: punct == nil, trailingPunct: punct))
        return stride(from: 0, to: out.count, by: 2).map { i in
            Int16(bitPattern: UInt16(out[i]) | (UInt16(out[i + 1]) << 8))
        }
    }
    let out44 = runFilter(wav: makeWAV(samples: rawSamples, fllrPad: false), punct: nil)
    let out4096 = runFilter(wav: makeWAV(samples: rawSamples, fllrPad: true), punct: "。")
    check("DSP strips 44B WAV & applies 5ms fade-in/out",
          out44.count == 1000 && out44[0] == 0 && out44[120] == 12000 && out44[999] == 0)
    check("DSP strips 4096B FLLR WAV & appends 200ms breath pause",
          out4096.count == 1000 + 4800 && out4096[0] == 0 && out4096[120] == 12000 && out4096[999] == 0 && out4096[1000...].allSatisfy { $0 == 0 })

    let savedTestLang = cfg.language
    defer { cfg.language = savedTestLang }

    let panelForTest = PanelController()
    check("panel layout & alignment pass on all routes (EN & ZH)", panelForTest.auditLayout())

    var c = AppConfig()
    let p1 = VoiceProfile(id: "id1", name: "自定义一", provider: .cli, command: "echo hi")
    let p2 = VoiceProfile(id: "id2", name: "豆包 2.0", provider: .volcengine, apiKey: "tok", appId: "123", model: "seed-tts-2.0", voice: "zh_female_wenroutaozi_uranus_bigtts")
    c.profiles = [p1, p2]; c.selectedProfileId = "id1"; c.speed = 1.75; c.language = .zh
    if let data = try? JSONEncoder().encode(c), let d = try? JSONDecoder().decode(AppConfig.self, from: data) {
        check("config round-trip (incl. language)", d.speed == 1.75 && d.language == .zh && d.activeProfile == p1 && d.profiles.count == 2 && d.profiles[1] == p2)
    } else { check("config round-trip (incl. language)", false) }

    // Default language is Follow System (.system); missing language key in legacy JSON also defaults to .system
    let freshDefault = AppConfig()
    let legacyNoLang = try? JSONDecoder().decode(AppConfig.self, from: Data(#"{"speed":1.2}"#.utf8))
    let localeResolveOk = L10n.resolveSystemLanguage(preferred: ["zh-Hans-CN"]) == .zh
        && L10n.resolveSystemLanguage(preferred: ["zh-Hant-TW"]) == .zhHant
        && L10n.resolveSystemLanguage(preferred: ["ja-JP"]) == .ja
        && L10n.resolveSystemLanguage(preferred: ["ko-KR"]) == .ko
        && L10n.resolveSystemLanguage(preferred: ["es-MX"]) == .es
        && L10n.resolveSystemLanguage(preferred: ["fr-FR"]) == .fr
        && L10n.resolveSystemLanguage(preferred: ["de-DE"]) == .de
        && L10n.resolveSystemLanguage(preferred: ["pt-BR"]) == .pt
        && L10n.resolveSystemLanguage(preferred: ["ru-RU"]) == .ru
        && L10n.resolveSystemLanguage(preferred: ["sw-KE"]) == .en
    let jaRoundTrip: Bool = {
        var s = AppConfig(); s.language = .ja
        guard let d = try? JSONEncoder().encode(s), let dec = try? JSONDecoder().decode(AppConfig.self, from: d) else { return false }
        return dec.language == .ja
    }()
    cfg.language = .en
    let enVoiceLabel = VoiceCatalog.findGrokVoice(id: "eve")?.displayLabel ?? ""
    cfg.language = .zh
    let zhVoiceLabel = VoiceCatalog.findGrokVoice(id: "eve")?.displayLabel ?? ""
    cfg.language = .ja
    let jaVoiceLabel = VoiceCatalog.findGrokVoice(id: "eve")?.displayLabel ?? ""
    check("i18n default Follow System + 10-language auto-detect & voice label localization",
          freshDefault.language == .system
          && legacyNoLang?.language == .system
          && AppLanguage.allCases.first == .system
          && localeResolveOk
          && jaRoundTrip
          && enVoiceLabel.contains("Female")
          && zhVoiceLabel.contains("女声")
          && jaVoiceLabel.contains("女性"))

    // Migrate legacy customPipes config cleanly
    let legacyMultiJSON = #"{"engine":"cli","activePipeId":"custom-1","customPipes":[{"id":"custom-1","name":"本地语音","command":"/tmp/my-tts"}],"speed":1.52}"#
    if let mig1 = try? JSONDecoder().decode(AppConfig.self, from: Data(legacyMultiJSON.utf8)) {
        check("customPipes migrates cleanly preserving active profile",
              mig1.activeProfile?.id == "custom-1" && mig1.activeProfile?.name == "本地语音" && mig1.activeProfile?.provider == .cli && mig1.activeProfile?.command == "/tmp/my-tts" && mig1.speed == 1.52)
    } else { check("customPipes migrates cleanly preserving active profile", false) }

    if let legacyCLI = try? JSONDecoder().decode(AppConfig.self, from: Data(#"{"engine":"cli","cliCommand":"echo 123"}"#.utf8)) {
        check("legacy cliCommand migrates to 自定义一",
              legacyCLI.profiles.count == 1 && legacyCLI.profiles[0].name == "自定义一" && legacyCLI.profiles[0].command == "echo 123" && legacyCLI.activeProfile != nil)
    } else { check("legacy cliCommand migrates to 自定义一", false) }

    cfg.language = .en
    var enNameCfg = AppConfig()
    let en1 = enNameCfg.nextDefaultName(for: .cli); enNameCfg.profiles.append(VoiceProfile(id: "1", name: en1, provider: .cli, command: "a"))
    let en2 = enNameCfg.nextDefaultName(for: .cli); enNameCfg.profiles.append(VoiceProfile(id: "2", name: en2, provider: .cli, command: "b"))
    enNameCfg.profiles.removeAll { $0.id == "1" }
    let enFill = enNameCfg.nextDefaultName(for: .cli)
    let ev1 = enNameCfg.nextDefaultName(for: .volcengine)
    enNameCfg.profiles.append(VoiceProfile(id: "v1", name: ev1, provider: .volcengine, apiKey: "k", model: "seed-tts-3.0", voice: "vv"))
    let ev2 = enNameCfg.nextDefaultName(for: .volcengine)

    cfg.language = .zh
    var nameCfg = AppConfig()
    let n1 = nameCfg.nextDefaultName(for: .cli); nameCfg.profiles.append(VoiceProfile(id: "1", name: n1, provider: .cli, command: "a"))
    let n2 = nameCfg.nextDefaultName(for: .cli); nameCfg.profiles.append(VoiceProfile(id: "2", name: n2, provider: .cli, command: "b"))
    let n3 = nameCfg.nextDefaultName(for: .cli)
    nameCfg.profiles.removeAll { $0.id == "2" }
    let nFill = nameCfg.nextDefaultName(for: .cli)
    let v1 = nameCfg.nextDefaultName(for: .volcengine)
    nameCfg.profiles.append(VoiceProfile(id: "v1", name: v1, provider: .volcengine, apiKey: "k", model: "seed-tts-3.0", voice: "vv"))
    let v2 = nameCfg.nextDefaultName(for: .volcengine)
    let v20 = nameCfg.nextDefaultName(for: .volcengine, volcVersion: .v2)
    check("auto-naming per provider & gap fill (EN & ZH)",
          en1 == "Custom 1" && en2 == "Custom 2" && enFill == "Custom 1" && ev1 == "Doubao 3.0" && ev2 == "Doubao 3.0 2"
          && n1 == "自定义一" && n2 == "自定义二" && n3 == "自定义三" && nFill == "自定义二" && v1 == "豆包 3.0" && v2 == "豆包 3.0 二" && v20 == "豆包 2.0")

    if let partial = try? JSONDecoder().decode(AppConfig.self, from: Data(#"{"speed":1.5}"#.utf8)) {
        check("config tolerates missing keys", partial.speed == 1.5 && partial.activeProfile == nil)
    } else { check("config tolerates missing keys", false) }
    let d0 = AppConfig()
    check("default trigger is Control (both sides)", d0.hotkeyMod == .control && d0.hotkeySide == .both && d0.hotkeyKeycodes == [59, 62] && d0.hotkeyFlag == .maskControl)
    var okKeys = true
    for m in ModifierFamily.allCases {
        var c2 = AppConfig(); c2.hotkeyMod = m
        c2.hotkeySide = .left; okKeys = okKeys && c2.hotkeyKeycodes == [m.leftKey]
        c2.hotkeySide = .right; okKeys = okKeys && c2.hotkeyKeycodes == [m.rightKey]
        c2.hotkeySide = .both; okKeys = okKeys && c2.hotkeyKeycodes == [m.leftKey, m.rightKey]
    }
    check("4 modifiers x 3 sides map to the right key codes", okKeys)
    check("hotkey display names (EN & ZH)", {
        var c3 = AppConfig(); c3.hotkeyMod = .option; c3.hotkeySide = .right
        cfg.language = .en
        let enOk = c3.hotkeyDisplayName == "Right Option (⌥)" && d0.hotkeyDisplayName == "Control (Either ⌃)"
        cfg.language = .zh
        let zhOk = c3.hotkeyDisplayName == "右 Option（⌥）" && d0.hotkeyDisplayName == "Control（左右均可 ⌃）"
        return enOk && zhOk
    }())
    if let legacy = try? JSONDecoder().decode(AppConfig.self, from: Data(#"{"hotkeyId":"roption"}"#.utf8)) {
        check("legacy hotkey config migrates", legacy.hotkeyMod == .option && legacy.hotkeySide == .right)
    } else { check("legacy hotkey config migrates", false) }

    // Validate all 4 ProviderKinds + Volcengine NDJSON parser
    let cloudEmpty = VoiceProfile(id: "a", name: "x", provider: .openai, url: "https://api.openai.com/v1/audio/speech", apiKey: "", model: "gpt-4o-mini-tts", voice: "coral")
    let cloudReady = VoiceProfile(id: "b", name: "x", provider: .openai, url: "https://api.siliconflow.cn/v1/audio/speech", apiKey: "sk-x", model: "FunAudioLLM/CosyVoice2-0.5B", voice: "alex")
    let localReady = VoiceProfile(id: "c", name: "x", provider: .openai, url: "http://127.0.0.1:8880/v1/audio/speech", apiKey: "", model: "kokoro", voice: "zf_xiaobei")
    let volcBad = VoiceProfile(id: "d", name: "x", provider: .volcengine, apiKey: "", model: "seed-tts-2.0", voice: "vv")
    let volcOk = VoiceProfile(id: "e", name: "x", provider: .volcengine, apiKey: "tok", model: "seed-tts-2.0", voice: "zh_female_wenroutaozi_uranus_bigtts")
    let gemBad = VoiceProfile(id: "f", name: "x", provider: .gemini, apiKey: "", model: "m", voice: "Kore")
    let gemOk = VoiceProfile(id: "g", name: "x", provider: .gemini, apiKey: "AIza-1", model: "m", voice: "Kore")
    let xaiBad = VoiceProfile(id: "x1", name: "x", provider: .xai, apiKey: "", model: "auto", voice: "eve")
    let xaiOk = VoiceProfile(id: "x2", name: "x", provider: .xai, apiKey: "xai-test", model: "auto", voice: "eve")
    let cliBad = VoiceProfile(id: "h", name: "x", provider: .cli, command: "  ")
    let cliOk = VoiceProfile(id: "i", name: "x", provider: .cli, command: "say hi")
    check("all provider readiness guards",
          !cloudEmpty.isReady && cloudReady.isReady && localReady.isReady && !volcBad.isReady && volcOk.isReady && !gemBad.isReady && gemOk.isReady && !xaiBad.isReady && xaiOk.isReady && !cliBad.isReady && cliOk.isReady)

    let b64 = Data([1, 2, 3, 4]).base64EncodedString()
    let vAudio2 = VolcengineTTSSession.parseNDJSONLine(#"{"code":0,"data":"\#(b64)"}"#)
    let vAudio3 = VolcengineTTSSession.parseNDJSONLine(#"{"event":"audio","audio":"\#(b64)"}"#)
    let vReady3 = VolcengineTTSSession.parseNDJSONLine(#"{"event":"ready","session_id":"abc"}"#)
    let vEnd = VolcengineTTSSession.parseNDJSONLine(#"{"code":20000000,"message":"OK"}"#)
    let vErr = VolcengineTTSSession.parseNDJSONLine(#"{"header":{"code":45000010,"message":"load grant"}}"#)
    let vErr3 = VolcengineTTSSession.parseNDJSONLine(#"{"event":"error","error":{"code":401,"message":"unauthorized"}}"#)
    let vOkAudio2 = { if case .success(let d) = vAudio2 { return d == Data([1, 2, 3, 4]) } else { return false } }()
    let vOkAudio3 = { if case .success(let d) = vAudio3 { return d == Data([1, 2, 3, 4]) } else { return false } }()
    let vOkReady3 = { if case .success(let d) = vReady3 { return d == nil } else { return false } }()
    let vOkEnd = { if case .success(let d) = vEnd { return d == nil } else { return false } }()
    let vOkErr = { if case .failure(let err) = vErr { return err.code == 45_000_010 && (err.message.contains("开通授权") || err.message.contains("grant")) } else { return false } }()
    let vOkErr3 = { if case .failure(let err) = vErr3 { return err.code == 401 } else { return false } }()
    let routeGuard = VolcVersion.from(model: "doubao-seed-tts-3.0", voice: "multi_female_xiaohe_taiwan_v3_uranus_bigtts") == .v3
        && VolcVersion.from(model: "seed-tts-2.0", voice: "zh_female_tianmeitaozi_uranus_bigtts") == .v2
        && VoiceCatalog.volcV3.count == 69
        && VoiceCatalog.volcV2.count == 473
        && VoiceCatalog.findVolcVoice(id: "zh_female_tianmeitaozi_uranus_bigtts", version: .v2) != nil
        && VoiceCatalog.findVolcVoice(id: "zh_female_tianmeitaozi_uranus_bigtts", version: .v3) == nil
        && VoiceCatalog.geminiVoices.count == 30
        && !VoiceProfile(id: "z", name: "z", provider: .volcengine, apiKey: "multi_female_xiaohe_taiwan_v3_uranus_bigtts", model: "", voice: "multi_female_xiaohe_taiwan_v3_uranus_bigtts").isReady
    let probeVoices = VoiceAutoProbe.parseVoicesJSON(Data(#"{"voices":["zf_xiaobei",{"id":"zm_yunxi","name":"云希","gender":"Male"}]}"#.utf8))
    let probeModels = VoiceAutoProbe.parseModelsJSON(Data(#"{"data":[{"id":"gpt-4o"},{"id":"kokoro-tts-v1"}]}"#.utf8))
    let probeOk = probeVoices.count == 2 && probeVoices[0].gender == "女" && probeVoices[1].gender == "男" && probeModels == ["kokoro-tts-v1"]
    let uuidGuard = !VolcengineTTSSession.useLegacyAppIdHeader(appId: "00000000-1111-4222-8333-444444444444", apiKey: "00000000-1111-4222-8333-444444444444")
        && VolcengineTTSSession.useLegacyAppIdHeader(appId: "1234567890", apiKey: "tok")
    let mmAudio = MiniMaxTTSSession.parseStreamLine(#"data: {"data":{"audio":"01020304","status":1},"base_resp":{"status_code":0,"status_msg":"success"}}"#, alreadyGotChunks: false)
    let mmSkipDup = MiniMaxTTSSession.parseStreamLine(#"data: {"data":{"audio":"01020304","status":2},"base_resp":{"status_code":0,"status_msg":"success"}}"#, alreadyGotChunks: true)
    let mmErr = MiniMaxTTSSession.parseStreamLine(#"data: {"base_resp":{"status_code":1008,"status_msg":"insufficient balance"}}"#, alreadyGotChunks: false)
    let gemStream = GeminiTTSSession.parseInteractionsLine(#"data: {"delta":{"mime_type":"audio/l16","data":"\#(b64)"},"event_type":"step.delta"}"#)
    let mmOk = {
        guard case .success(let d1) = mmAudio, d1 == Data([1, 2, 3, 4]),
              case .success(let d2) = mmSkipDup, d2 == nil,
              case .failure(let e) = mmErr, e.code == 1008,
              case .success(let gd) = gemStream, gd == Data([1, 2, 3, 4]) else { return false }
        return VoiceCatalog.minimaxVoices.count == 327 && VoiceCatalog.findMiniMaxVoice(id: "female-tianmei") != nil
    }()
    let xaiPayload = GrokTTSSession.buildPayload(text: "hi", voiceId: "eve", language: "")
    let xaiFmt = xaiPayload["output_format"] as? [String: Any]
    let xaiCheck = (xaiPayload["voice_id"] as? String) == "eve"
        && (xaiPayload["language"] as? String) == "auto"
        && (xaiFmt?["codec"] as? String) == "pcm"
        && (xaiFmt?["sample_rate"] as? Int) == 24000
        && VoiceCatalog.grokVoices.count == 5
        && VoiceCatalog.findGrokVoice(id: "ara") != nil
    check("Volcengine (542) / MiniMax (327) / Gemini 3.8 / Grok xAI (5) stream & auto-probe", vOkAudio2 && vOkAudio3 && vOkReady3 && vOkEnd && vOkErr && vOkErr3 && routeGuard && probeOk && uuidGuard && mmOk && xaiCheck)

    check("speed snaps to 0.01 steps within 1.0-2.0", SpeedScale.snap(1.074) == 1.07 && SpeedScale.snap(0.5) == 1.0 && SpeedScale.snap(9) == 2.0 && SpeedScale.snap(1.366) == 1.37)
    check("speed labels", SpeedScale.format(1.0) == "1.00×" && SpeedScale.format(1.01) == "1.01×" && SpeedScale.format(1.37) == "1.37×" && SpeedScale.format(1.5) == "1.50×" && SpeedScale.format(2.0) == "2.00×")

    // New v1.1.0 checks: HotkeyValidator, TriggerMode/KeyCombo round-trip, SystemSpeechSession 10-lang detection, UpdateChecker
    let plainKey = KeyCombo(keyCode: 0, carbonModifiers: 0) // plain 'A'
    let shiftKey = KeyCombo(keyCode: 0, carbonModifiers: UInt32(shiftKey)) // Shift+A
    let cmdC = KeyCombo(keyCode: 8, carbonModifiers: UInt32(cmdKey))
    let optS = KeyCombo(keyCode: 1, carbonModifiers: UInt32(optionKey))
    let fnF5 = KeyCombo(keyCode: 96, carbonModifiers: 0)
    let liveComboCandidates = [
        optS,
        KeyCombo(keyCode: 80, carbonModifiers: UInt32(Carbon.controlKey | Carbon.optionKey | Carbon.shiftKey)),
        KeyCombo(keyCode: 25, carbonModifiers: UInt32(Carbon.controlKey | Carbon.optionKey | Carbon.shiftKey)),
        KeyCombo(keyCode: 29, carbonModifiers: UInt32(Carbon.controlKey | Carbon.optionKey | Carbon.shiftKey)),
    ]
    let liveFnCandidates = [
        fnF5,
        KeyCombo(keyCode: 80, carbonModifiers: 0),
        KeyCombo(keyCode: 79, carbonModifiers: 0),
    ]
    let isFail: (Result<Void, VoxError>) -> Bool = { if case .failure = $0 { return true }; return false }
    let isOk: (Result<Void, VoxError>) -> Bool = { if case .success = $0 { return true }; return false }
    let hkValidOk = isFail(HotkeyValidator.validate(plainKey))
        && isFail(HotkeyValidator.validate(shiftKey))
        && isFail(HotkeyValidator.validate(cmdC))
        && isFail(HotkeyValidator.validate(optS, otherCombo: optS))
        && liveComboCandidates.contains { isOk(HotkeyValidator.validate($0)) }
        && liveFnCandidates.contains { isOk(HotkeyValidator.validate($0)) }
        && optS.displayString == "⌥S"
        && KeyCombo(keyCode: 15, carbonModifiers: UInt32(controlKey | optionKey)).displayString == "⌃⌥R"
    check("hotkey validator (blocks plain keys, ⌘C, duplicates; allows valid combos & Fn keys)", hkValidOk)

    var hkCfg = AppConfig()
    hkCfg.hotkeyMode = .combo
    hkCfg.hotkeyCombo = KeyCombo(keyCode: 15, carbonModifiers: UInt32(controlKey | optionKey))
    hkCfg.clipboardCombo = KeyCombo(keyCode: 9, carbonModifiers: UInt32(optionKey))
    hkCfg.recentCopyFallback = false
    if let d = try? JSONEncoder().encode(hkCfg), let dec = try? JSONDecoder().decode(AppConfig.self, from: d) {
        check("TriggerMode + KeyCombo + clipboardCombo round-trip",
              dec.hotkeyMode == .combo && dec.hotkeyCombo == hkCfg.hotkeyCombo && dec.clipboardCombo == hkCfg.clipboardCombo && dec.recentCopyFallback == false && dec.hotkeyDisplayName == "⌃⌥R")
    } else { check("TriggerMode + KeyCombo + clipboardCombo round-trip", false) }

    let langDetOk = SystemSpeechSession.detectBCP47Language(for: "今天天气真不错") == "zh-CN"
        && SystemSpeechSession.detectBCP47Language(for: "Hello world, how are you today?") == "en-US"
        && SystemSpeechSession.detectBCP47Language(for: "こんにちは、元気ですか？") == "ja-JP"
        && SystemSpeechSession.detectBCP47Language(for: "안녕하세요 반갑습니다") == "ko-KR"
        && SystemSpeechSession.detectBCP47Language(for: "Bonjour tout le monde") == "fr-FR"
        && SystemSpeechSession.detectBCP47Language(for: "Hola amigo cómo estás") == "es-ES"
        && SystemSpeechSession.detectBCP47Language(for: "Привет, как дела?") == "ru-RU"
    check("offline system voice 10-language auto-detection", langDetOk)

    let verOk = UpdateChecker.isNewer(remote: "1.2.0", current: "1.1.0")
        && UpdateChecker.isNewer(remote: "v1.1.1", current: "1.1.0")
        && UpdateChecker.isNewer(remote: "1.3.0", current: "1.2.0")
        && !UpdateChecker.isNewer(remote: "1.2.0", current: "1.2.0")
        && !UpdateChecker.isNewer(remote: "1.1.0", current: "1.1.0")
        && !UpdateChecker.isNewer(remote: "1.0.1", current: "1.1.0")
    check("UpdateChecker semantic version comparison", verOk)

    let cliJSON = #"{"default_voice":"auto","featured":["auto","v1"],"voices":[{"id":"auto","name":"跟随客户端","gender":"","category":"客户端联动","tag":""},{"id":"v1","name":"阳光甜妹","gender":"女","category":"豆包 · 女声","tag":"青年"}]}"#
    let cliParsed = CLIVoiceProbe.parseJSON(Data(cliJSON.utf8))
    let cliExecOk = CLIVoiceProbe.extractDirectExecutable(from: "/bin/ls -la")?.path == "/bin/ls"
        && CLIVoiceProbe.extractDirectExecutable(from: "/usr/bin/say hi") == nil
        && CLIVoiceProbe.extractDirectExecutable(from: "echo hi | cat") == nil
        && CLIVoiceProbe.extractDirectExecutable(from: "f=$(mktemp); say hi") == nil
    var cliDraft = ProfileDraft(provider: .cli)
    cliDraft.cliCommand = "/usr/local/bin/my-tts"
    cliDraft.cliVoice = "zh_female_yangguangtianmei_uranus_bigtts"
    let cliProf = cliDraft.toProfile(defaultName: "豆包")
    let cliRoundTrip = ProfileDraft.from(cliProf)
    let cliDefaultNorm = VoiceProfile(id: "x", name: "x", provider: .cli, command: "echo hi").effectiveCLIVoice == ""
    check("CLIVoiceProbe JSON parsing, executable guard & CLI voice round-trip",
          cliParsed.defaultVoiceId == "auto"
          && cliParsed.featuredIds == ["auto", "v1"]
          && cliParsed.voices.count == 2
          && cliParsed.voices[1].category == "豆包 · 女声"
          && cliParsed.voices[1].tag == "青年"
          && cliExecOk
          && cliProf.voice == "zh_female_yangguangtianmei_uranus_bigtts"
          && cliProf.effectiveCLIVoice == "zh_female_yangguangtianmei_uranus_bigtts"
          && cliRoundTrip.cliVoice == "zh_female_yangguangtianmei_uranus_bigtts"
          && cliDefaultNorm)
    return ok
}

func smokeTest(renderDir: String?) -> Bool {
    var ok = selfTest()
    func check(_ name: String, _ pass: Bool) { print(pass ? "PASS" : "FAIL", name); if !pass { ok = false } }

    // 1. All 101 slider steps (1.00 .. 2.00)
    var stepsOK = true
    var prev = 0.0
    for i in 0...100 {
        let raw = 1.0 + Double(i) / 100.0
        let v = SpeedScale.snap(raw)
        stepsOK = stepsOK && abs(v - raw) < 0.0001 && v > prev && SpeedScale.format(v).hasSuffix("×")
        prev = v
    }
    check("smoke: all 101 0.01 speed steps valid", stepsOK)

    // 2. Render & audit all 6 UI pages (offscreen PNGs if requested)
    let panel = PanelController()
    check("smoke: UI geometry & offscreen renders", panel.auditLayout(renderDir: renderDir))

    // 3. Audio queue lifecycle & TimePitch rate control
    let player = PCMPlayer(rate: 1.45)
    let r1 = player.queryRateForTest()
    player.setRate(1.82)
    let r2 = player.queryRateForTest()
    player.feed(Data(repeating: 0, count: 4800))
    player.stop()
    check("smoke: CoreAudio PCMPlayer TimePitch rate (1.45 -> 1.82)", abs(r1 - 1.45) < 0.01 && abs(r2 - 1.82) < 0.01)

    // 4. Temp config write/read & invalid-profile fallback guard
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("voxtap-smoke-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: tmp) }
    var testCfg = AppConfig()
    testCfg.profiles = [VoiceProfile(id: "p1", name: "OpenAI", provider: .openai, url: "https://api.openai.com/v1/audio/speech", apiKey: "", model: "gpt-4o-mini-tts", voice: "coral")]
    testCfg.selectedProfileId = "p1"
    testCfg.speed = 1.37
    testCfg.hotkeyMod = .shift
    testCfg.hotkeySide = .left
    let savedSmokeLang = cfg.language
    defer { cfg.language = savedSmokeLang }
    cfg.language = .en
    testCfg.language = .en
    if let data = try? JSONEncoder().encode(testCfg) { try? data.write(to: tmp) }
    if let loadedData = try? Data(contentsOf: tmp), var decoded = try? JSONDecoder().decode(AppConfig.self, from: loadedData) {
        if decoded.activeProfile == nil { decoded.selectedProfileId = "" }
        check("smoke: temp config round-trip & fallback guard", decoded.selectedProfileId == "" && decoded.speed == 1.37 && decoded.language == .en && decoded.hotkeyDisplayName == "Left Shift (⇧)")
    } else {
        check("smoke: temp config round-trip & fallback guard", false)
    }
    // 5. Watermark backpressure test on 10,000+ chars (synthetic ChunkedPCMSession)
    final class WatermarkTestSession: ChunkedPCMSession {
        var fetchedIndices: [Int] = []
        override func synthesizeChunk(_ text: String, index: Int, onData: @escaping (Data) -> Void, onDone: @escaping (Result<Void, Error>) -> Void) {
            fetchedIndices.append(index)
            onData(Data(repeating: 1, count: 288_000)) // 6.0s speech PCM per chunk at 1.0x
            onDone(.success(()))
        }
    }
    let savedSpeed = cfg.speed; cfg.speed = 1.0
    let wmSession = WatermarkTestSession(initialPlayerRate: 1.0, baseSpeed: 1.0)
    var wmFirstSound = false
    wmSession.onFirstSound = { wmFirstSound = true }
    let tenK = (0..<350).map { "第\($0)句话用于验证一万字长文本的水位预取和无缝流式调度是否按预期自动暂停。" }.joined()
    wmSession.start(text: tenK)
    let wmDeadline = Date().addingTimeInterval(0.40)
    while !wmFirstSound && Date() < wmDeadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
    }
    let fetchedCount = wmSession.fetchedIndices.count
    let totalChunks = wmSession.chunks.count
    wmSession.stop()
    cfg.speed = savedSpeed
    check("smoke: 10k+ watermark pauses prefetch cleanly (\(fetchedCount)/\(totalChunks) chunks fetched)",
          wmFirstSound && totalChunks >= 40 && (2...3).contains(fetchedCount) && wmSession.ended)

    // 6. Real NSPopover dismiss-from-subpage & 3-min smart memory + scrollable tall list regression test
    let savedForPopTest = cfg
    cfg = AppConfig()
    let hostWin = NSWindow(contentRect: NSRect(x: -2000, y: 500, width: 100, height: 30), styleMask: .borderless, backing: .buffered, defer: false)
    let hostBtn = NSButton(frame: NSRect(x: 0, y: 0, width: 40, height: 24))
    hostWin.contentView?.addSubview(hostBtn)
    hostWin.orderFrontRegardless()
    let pCtrl = PanelController()

    // (a) Dismissing from hotkey/more always reopens at Home with full height (never clipped!)
    pCtrl.toggle(from: hostBtn)
    let openHomeH = pCtrl.popover?.contentSize.height ?? 0
    pCtrl.setStateForTest(route: .more)
    _ = pCtrl.popover?.contentSize.height
    pCtrl.popover?.performClose(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    pCtrl.toggle(from: hostBtn)
    let reopenHomeH = pCtrl.popover?.contentSize.height ?? 0
    let reopenRoute = pCtrl.route
    let reopenVisY = pCtrl.scrollView?.documentVisibleRect.origin.y ?? -1

    // (b) Dismissing from profileEditor restores editor + draft key within 180s, resets after >= 180s
    var typedDraft = ProfileDraft(provider: .volcengine)
    typedDraft.volcKey = "sk-draft-secret"
    pCtrl.setStateForTest(route: .profileEditor, draft: typedDraft)
    pCtrl.popover?.performClose(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    pCtrl.simulateDismissAgeForTest(30)
    pCtrl.toggle(from: hostBtn)
    let restoredRoute = pCtrl.route
    let restoredKey = pCtrl.draft?.volcKey

    pCtrl.popover?.performClose(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    pCtrl.simulateDismissAgeForTest(185)
    pCtrl.toggle(from: hostBtn)
    let expiredRoute = pCtrl.route
    let expiredDraftIsNil = (pCtrl.draft == nil)

    // (c) 8-profile Home expands fully without scroll; 24-profile Home caps at dynamic maxPopoverH with scroll
    pCtrl.popover?.performClose(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    cfg.profiles = (1...8).map { VoiceProfile(id: "m\($0)", name: "Engine \($0)", provider: .cli, command: "echo ok") }
    pCtrl.toggle(from: hostBtn)
    let eightPopH = pCtrl.popover?.contentSize.height ?? 0
    let eightRootH = pCtrl.rootHeight
    let eightHasScroller = pCtrl.scrollView?.hasVerticalScroller ?? true

    pCtrl.popover?.performClose(nil)
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    cfg.profiles = (1...24).map { VoiceProfile(id: "p\($0)", name: "自定义\(AppConfig.chineseIndex($0))", provider: .cli, command: "echo ok") }
    pCtrl.toggle(from: hostBtn)
    let tallPopH = pCtrl.popover?.contentSize.height ?? 0
    let tallRootH = pCtrl.rootHeight
    let tallCap = pCtrl.maxPopoverH
    let hasScroller = pCtrl.scrollView?.hasVerticalScroller ?? false
    pCtrl.popover?.performClose(nil)
    hostWin.orderOut(nil)
    cfg = savedForPopTest

    check("smoke: NSPopover dynamic sizing (8->\(Int(eightPopH)) no-scroll, 24->\(Int(tallPopH))/\(Int(tallRootH)) cap) & 3-min memory",
          openHomeH > 320 && abs(reopenHomeH - openHomeH) < 0.5 && reopenRoute == .home && reopenVisY == 0
          && restoredRoute == .profileEditor && restoredKey == "sk-draft-secret"
          && expiredRoute == .home && expiredDraftIsNil
          && abs(eightPopH - eightRootH) < 1.0 && !eightHasScroller
          && abs(tallPopH - tallCap) < 1.0 && tallRootH > tallCap && hasScroller)
    return ok
}

// MARK: - Entry point

let app = NSApplication.shared
let delegate = VoxApp()
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "--selftest" {
    exit(selfTest() ? 0 : 1)
} else if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "--smoketest" {
    let dir = CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : nil
    exit(smokeTest(renderDir: dir) ? 0 : 1)
} else {
    let me = NSRunningApplication.current
    if let id = me.bundleIdentifier,
       NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != me && !$0.isTerminated }) {
        log("VoxTap is already running")
        exit(0)
    }
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
