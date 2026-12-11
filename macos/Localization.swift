// Localization.swift — Built-in Follow System + 10-language localization for VoxTap.
// Zero third-party dependencies. MIT License.
import Foundation

enum AppLanguage: String, Codable, CaseIterable {
    case system
    case en
    case zh
    case zhHant
    case ja
    case ko
    case es
    case fr
    case de
    case pt
    case ru

    /// Native display name shown in the Language dropdown (always recognizable even if switched accidentally).
    var menuTitle: String {
        switch self {
        case .system: return L("Follow System", "跟随系统")
        case .en: return "English"
        case .zh: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .es: return "Español"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .pt: return "Português"
        case .ru: return "Русский"
        }
    }
}

enum L10n {
    /// Resolves `.system` against macOS preferred languages; falls back to `.en` for uncovered locales.
    static func resolveSystemLanguage(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        for raw in preferred {
            let code = raw.lowercased()
            if code.hasPrefix("zh-hant") || code.hasPrefix("zh-tw") || code.hasPrefix("zh-hk") || code.hasPrefix("zh-mo") {
                return .zhHant
            }
            if code.hasPrefix("zh") { return .zh }
            if code.hasPrefix("en") { return .en }
            if code.hasPrefix("ja") { return .ja }
            if code.hasPrefix("ko") { return .ko }
            if code.hasPrefix("es") { return .es }
            if code.hasPrefix("fr") { return .fr }
            if code.hasPrefix("de") { return .de }
            if code.hasPrefix("pt") { return .pt }
            if code.hasPrefix("ru") { return .ru }
        }
        return .en
    }

    static var resolved: AppLanguage {
        cfg.language == .system ? resolveSystemLanguage() : cfg.language
    }

    /// True when the active UI uses Chinese punctuation / numbering (Simplified or Traditional).
    static var isChinese: Bool {
        let r = resolved
        return r == .zh || r == .zhHant
    }

    @inline(__always)
    static func pick(_ en: String, _ zh: String) -> String {
        let lang = resolved
        switch lang {
        case .en: return en
        case .zh: return zh
        default:
            return tables[lang]?[en] ?? en
        }
    }

    static func format(_ enTemplate: String, _ zhTemplate: String, _ args: [String]) -> String {
        var s = pick(enTemplate, zhTemplate)
        for (i, a) in args.enumerated() {
            s = s.replacingOccurrences(of: "{\(i)}", with: a)
        }
        return s
    }

    static func gender(_ raw: String) -> String {
        let lang = resolved
        if lang == .zh || lang == .zhHant { return raw }
        switch raw {
        case "女": return pick("Female", "女")
        case "男": return pick("Male", "男")
        case "中": return pick("Neutral", "中")
        default: return raw
        }
    }

    static func category(_ raw: String) -> String {
        if resolved == .zh { return raw }
        if resolved == .zhHant {
            return zhHantCategory[raw] ?? raw
        }
        if let mapped = categoryEN[raw] { return mapped }
        if raw == "探测音色" { return pick("Discovered Voices", "探测音色") }
        if raw == "探测 · 女声" { return "\(pick("Discovered", "探测")) · \(pick("Female", "女"))" }
        if raw == "探测 · 男声" { return "\(pick("Discovered", "探测")) · \(pick("Male", "男"))" }
        if raw == "探测 · 中声" { return "\(pick("Discovered", "探测")) · \(pick("Neutral", "中"))" }
        return raw
    }

    static func tag(_ raw: String) -> String {
        if resolved == .zh || resolved == .zhHant { return raw }
        return tagEN[raw] ?? raw
    }

    // MARK: - Fast lazy TSV translation tables (zero compile-time dictionary typecheck overhead)

    private static func parseTSV(_ raw: String) -> [String: String] {
        var map: [String: String] = [:]
        for line in raw.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let tab = line.firstIndex(of: "\t") else { continue }
            let k = String(line[..<tab])
            let v = String(line[line.index(after: tab)...])
            map[k] = v
        }
        return map
    }

    private static let tables: [AppLanguage: [String: String]] = [
        .zhHant: parseTSV(tsvZhHant),
        .ja: parseTSV(tsvJa),
        .ko: parseTSV(tsvKo),
        .es: parseTSV(tsvEs),
        .fr: parseTSV(tsvFr),
        .de: parseTSV(tsvDe),
        .pt: parseTSV(tsvPt),
        .ru: parseTSV(tsvRu),
    ]

    private static let zhHantCategory: [String: String] = [
        "Edge-TTS 兼容 · 中文": "Edge-TTS 相容 · 中文",
        "Gemini 女声": "Gemini 女聲",
        "Gemini 男声": "Gemini 男聲",
        "Grok 均衡声": "Grok 均衡聲",
        "Grok 女声": "Grok 女聲",
        "Grok 男声": "Grok 男聲",
        "Kokoro · 中文女声": "Kokoro · 中文女聲",
        "Kokoro · 中文男声": "Kokoro · 中文男聲",
        "Kokoro · 英语音色": "Kokoro · 英語音色",
        "OpenAI 女声": "OpenAI 女聲",
        "OpenAI 男声与中性": "OpenAI 男聲與中性",
        "中文女声": "中文女聲",
        "中文方言与趣味": "中文方言與趣味",
        "中文男声": "中文男聲",
        "中文粤语 · 男女声": "中文粵語 · 男女聲",
        "中文角色与情感 · 女声": "中文角色與情感 · 女聲",
        "中文角色与情感 · 男声": "中文角色與情感 · 男聲",
        "中文通用与有声 · 女声": "中文通用與有聲 · 女聲",
        "中文通用与有声 · 男声": "中文通用與有聲 · 男聲",
        "亚洲多语种 · 女声": "亞洲多語種 · 女聲",
        "亚洲多语种 · 男声": "亞洲多語種 · 男聲",
        "亚洲多语种 · 通用声": "亞洲多語種 · 通用聲",
        "普通话 · 女声": "普通話 · 女聲",
        "普通话 · 男声": "普通話 · 男聲",
        "普通话 · 童声与特色": "普通話 · 童聲與特色",
        "欧美多语种 · 女声": "歐美多語種 · 女聲",
        "欧美多语种 · 男声": "歐美多語種 · 男聲",
        "欧美多语种 · 通用声": "歐美多語種 · 通用聲",
        "硅基流动 · 女声": "矽基流動 · 女聲",
        "硅基流动 · 男声": "矽基流動 · 男聲",
        "英语女声": "英語女聲",
        "英语男声": "英語男聲",
        "英语音色 · 女声": "英語音色 · 女聲",
        "英语音色 · 男声": "英語音色 · 男聲",
        "英语音色 · 男女声": "英語音色 · 男女聲",
        "探测音色": "探測音色",
        "探测 · 女声": "探測 · 女聲",
        "探测 · 男声": "探測 · 男聲",
        "探测 · 中声": "探測 · 中聲",
        "客户端联动": "用戶端聯動",
        "豆包 · 推荐": "豆包 · 推薦",
        "豆包 · 女声": "豆包 · 女聲",
        "豆包 · 男声": "豆包 · 男聲",
        "豆包 · 角色": "豆包 · 角色",
        "豆包 · 口音与方言": "豆包 · 口音與方言",
        "豆包 · 我的声音": "豆包 · 我的聲音",
    ]

    private static let tsvZhHant = """
Follow System\t跟隨系統
Female\t女
Male\t男
Neutral\t中
Discovered\t探測
Discovered Voices\t探測音色
‹ Back\t‹ 返回
Test\t試聽
Stop\t停止
Grant\t去授權
Voice Engines\t語音引擎
macOS System Voice (Offline)\tmacOS 系統語音（免費離線）
Add Voice Engine\t新增語音引擎
Trigger Key\t觸發鍵
Configure trigger key\t設定觸發鍵
Reading Speed\t朗讀語速
More Settings\t更多設定
Quit VoxTap\t結束 VoxTap
Get Key↗\t取得 Key↗
Type\t類型
URL\t介面網址
Model\t模型
Voice\t音色
Voice ID\t音色 ID
Language\t語言
Version\t版本
Region\t站點
Command\t指令
Optional for localhost\t本機 127.0.0.1 可留空
Pick via ▾ or type model ID\t點右側 ▾ 選擇或手填模型 ID
Pick via ▾ or type voice ID\t點右側 ▾ 選男女聲或手填 ID
SiliconFlow\t矽基流動
Localhost\t本機 127.0.0.1
↻ Probe\t↻ 探測
Probing…\t探測中…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\t內建 OpenAI / 矽基流動 / Kokoro 全套男女聲；接第三方平台可點「↻ 探測」自動拉取，或直接貼上音色 ID。
auto (detect)\tauto（自動偵測）
auto (Auto-detect · Recommended)\tauto（自動辨識多語 · 推薦）
zh (Chinese)\tzh（中文）
Speech Language\t辨識語言
✎ Custom Voice ID\t✎ 手動輸入自訂音色 ID
Choose Voice\t點擊選擇音色
✎ Enter Custom / Cloned Voice ID…\t✎ 手動輸入自訂 / 複製音色 ID…
Enter xAI custom voice ID\t輸入 xAI 自訂音色 ID
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\t使用 xAI 官方 /v1/tts 串流介面（24kHz PCM），內建 Eve / Ara / Rex / Sal / Leo 並支援自訂音色。
Doubao 3.0\t豆包 3.0
Doubao 2.0\t豆包 2.0
Paste Volcengine API key\t貼上「API Key 管理」中的金鑰
✎ Custom / Cloned Voice ID\t✎ 手動輸入自訂 / 複製音色 ID
Enter cloned S_xxx or voice ID\t輸入聲音複製 S_xxx 或新音色 ID
CN · minimaxi\t國內站 minimaxi
Global · .io\t國際站 minimax.io
Paste MiniMax API key\t貼上 MiniMax 介面金鑰
Enter cloned or system voice ID\t輸入複製音色或系統音色 ID
✎ Custom Voice Name\t✎ 手動輸入音色名
✎ Enter Custom Voice Name…\t✎ 手動輸入新音色名…
e.g. Kore / Puck\t例如：Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\t在 Google AI Studio 免費取得 Key；音色選單已內建全部 30 款官方男女聲。
e.g. python3 ~/tts.py\t例如：python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\t指令從 stdin 讀文字，向 stdout 輸出 24kHz 16-bit 單聲道 PCM 或 WAV 串流。
Fill Local Demo Command\t填入本機測試範例
Delete\t刪除
Save\t儲存
Modifier Key\t修飾鍵
Key Side\t按鍵位置
Either Side\t左右均可
Left Only\t僅左鍵
Right Only\t僅右鍵
Reading\t個人化
Read text in brackets (skip [1])\t朗讀括號內文字（跳 [1] 角標）
Skip URLs automatically\t自動略過網址連結
System\t系統
Launch at Login\t開機自動啟動
Accessibility\t輔助使用權限
Granted\t已開啟
Settings…\t打開設定…
Debug Log\t執行日誌
Open Log…\t打開日誌…
Edit\t編輯
Undo\t還原
Cut\t剪下
Copy\t拷貝
Paste\t貼上
Select All\t全選
Speech failed: \t朗讀失敗：
OpenAI-Compatible (Cloud / Local)\tOpenAI 相容介面（雲端 / 本機）
Grok (xAI) TTS\tGrok (xAI) 語音
Volcengine · Doubao TTS\t火山引擎 · 豆包語音
MiniMax / Hailuo Speech\t海螺語音 · MiniMax
Google Gemini TTS\tGoogle Gemini 語音
Custom Local Command Pipe\t自訂本機指令管道
OpenAI Voice\tOpenAI 語音
Grok Voice\tGrok 語音
MiniMax Voice\t海螺語音
Gemini Voice\tGemini 語音
Custom\t自訂
Recommended Voices\t常用推薦（男女聲）
Recommended Models\t常用語音模型
Accessibility permission required (toggle off & on if already enabled)\t需要「輔助使用」權限（若已勾選請先關再開一次）
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap 測試成功（括號裡的內容也會自然讀出來）[1]，現在可以開始使用了。
{0} (optional)\t{0}（可命名）
{0} (Either {1})\t{0}（左右均可 {1}）
Left {0} ({1})\t左 {0}（{1}）
Right {0} ({1})\t右 {0}（{1}）
Current: {0}. Select text, tap once to read, tap again to stop.\t目前：{0}。選取文字後按一下朗讀，再按一下停止。
Edit or delete "{0}"\t設定或刪除「{0}」
Choose {0}\t點開選擇{0}
Enter an endpoint URL before probing\t請先填寫介面網址再探測
Probing available models and voices…\t正在探測可用模型與音色…
This endpoint does not expose a list API. Paste model & voice IDs above.\t此平台未開放清單查詢介面，請直接貼上模型與音色 ID
Found {0} voices and {1} models — click ▾ to pick\t已探測到 {0} 款音色、{1} 個模型，點右側 ▾ 即可選擇
Discovered Voices ({0})\t探測到的音色（{0}）
All Voice Categories ({0} total)\t全部音色分類（共 {0} 款）
Discovered Models ({0})\t探測到的模型（{0}）
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\t豆包 3.0 專屬入口（內建全部 {0} 款官方音色，支援上下文情感連貫）。
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\t豆包 2.0 專屬入口（內建全部 {0} 款官方男女聲與多語音色）。
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\t內建海螺 / MiniMax 全部 {0} 款官方多語音色（24kHz 串流 PCM）。
Please enter a valid endpoint URL\t請填寫正確的介面網址
Please enter a model name\t請填寫模型名稱
Please enter a voice name\t請填寫音色名稱
Cloud endpoints require an API key (localhost can be blank)\t雲端介面需要填寫 API Key（本機可留空）
Please enter your xAI API key (xai-…)\t請填寫 xAI API Key（xai-…）
Please pick or enter a Grok voice ID\t請選擇或輸入 Grok 音色 ID
Please enter your Volcengine API Key\t請填寫火山引擎 API Key
That looks like a Voice ID, not an API Key\tAPI Key 欄誤填成了音色代號，請貼上金鑰
Please pick or enter a Voice ID\t請選擇或輸入音色 ID
Please enter your MiniMax API key\t請填寫 MiniMax API Key
Please pick a model and voice\t請選擇模型和音色
Please enter your Gemini API key\t請填寫 Gemini API Key
Please enter a command\t請填寫指令
Trigger Mode\t觸發方式
Single Tap\t單擊修飾鍵
Double Tap\t雙擊修飾鍵
Shortcut\t組合快捷鍵
Custom Shortcut\t自訂組合鍵
Record…\t錄製…
Press keys…\t請按下按鍵…
Cancel\t取消
Terminal & Clipboard\t終端與剪貼簿接力
Fresh copy relay (⌘C → tap in 8s)\t複製後 8 秒內按鍵直接朗讀
Clipboard Key\t剪貼簿快捷鍵
Off\t未設定
Clear\t清除
About\t關於
Check Update\t檢查更新
Checking…\t檢查中…
Up to Date ✓\t已是最新 ✓
Retry\t重試
Links\t專案主頁
Website↗\t官網↗
2× {0} ({1})\t雙擊 {0}（{1}）
2× Left {0} ({1})\t雙擊左 {0}（{1}）
2× Right {0} ({1})\t雙擊右 {0}（{1}）
Get v{0}↗\t下載 v{0}↗
Conflicts with standard shortcut {0}\t與系統基礎快捷鍵 {0} 衝突，請換一個
{0} is used by macOS System Settings\t{0} 已被 macOS 系統快捷鍵佔用，請換一個
{0} is used by another app\t{0} 已被其他應用全域佔用，請換一個
Must include ⌃, ⌥, or ⌘ (or F1–F19)\t組合鍵需包含 ⌃、⌥ 或 ⌘（或使用 F1–F19）
Already used by VoxTap's other shortcut\t已與 VoxTap 另一個快捷鍵相同
Double-tap {0} to read selected text; double-tap again to stop.\t雙擊 {0} 朗讀選取文字，再雙擊停止。
Press {0} to read selected text; press again to stop.\t按下 {0} 朗讀選取文字，再按一次停止。
Set Shortcut\t設定快捷鍵
Click & press single key or shortcut…\t點擊此處按下單鍵或組合快捷鍵…
Listening… press key or combo (Esc to cancel)\t監聽中… 請按下按鍵或組合鍵（Esc 取消）
Optional shortcut…\t點擊設定（可選）
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\t單按普通鍵會影響打字，請單按 ⌃/⌥/⇧/⌘、F1–F19 或按下組合鍵
Custom\t自訂
Select text, then press {0} to read aloud.\t用法：選取文字後按 {0} 朗讀（再按停止）
Select text first (or press ⌘C), then press {0} to read.\t請先用滑鼠選取文字（或 ⌘C 複製），再按 {0} 朗讀
Audio output device unavailable\t目前無可用音訊輸出裝置
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\t目前處於安全輸入保護狀態（密碼框或終端機），請先 ⌘C 複製再按 {0}
Invalid endpoint URL\t介面網址無效
Invalid model name\t無效的模型名稱
Invalid Doubao 3.0 voice ID\t無效的 3.0 音色 ID
Invalid MiniMax endpoint URL\t無效的海螺介面網址
Invalid or unauthorized Volcengine API key.\tAPI Key 無效或無權限，請重新複製「API Key 管理」中的金鑰
Volcengine API key authentication failed (401).\tAPI Key 驗證失敗（401），請檢查金鑰是否填寫正確
Volcengine returned no audio\t火山引擎未回傳音訊
MiniMax returned no audio\t海螺 MiniMax 未回傳音訊
Insufficient MiniMax balance or quota (1008).\t海螺 MiniMax 帳戶餘額或免費額度不足（1008），請前往控制台查看額度
Gemini daily free quota reached (resets tomorrow).\tGemini 今日免費請求次數已用完（免費版每模型每日有限額），明天自動恢復
Gemini error\tGemini 錯誤
Gemini returned no audio\tGemini 未回傳音訊
xAI rate limit or quota exceeded (429).\txAI 請求過於頻繁或額度不足（429）
xAI returned no audio data\txAI 未回傳音訊資料
Please enter a command in settings\t請先在設定中填寫指令
Unknown error\t未知錯誤
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts（新一代自然語音 · 推薦）
tts-1 (Standard low-latency)\ttts-1（標準低延遲）
tts-1-hd (High definition)\ttts-1-hd（高解析音質）
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B（推薦）
kokoro (Kokoro-FastAPI local)\tkokoro（Kokoro-FastAPI 本機模型）
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1（Edge-TTS / OpenedAI-Speech 通用）
cosyvoice (Local CosyVoice)\tcosyvoice（本機 CosyVoice）
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts（OpenAI 中轉常用）
tts-1 (Universal compatible)\ttts-1（通用相容模型名）
tts-1-hd (OpenAI HD)\ttts-1-hd（OpenAI HD）
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd（旗艦高表現力 · 推薦）
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo（旗艦極速低延遲）
speech-2.6-hd (HD Natural)\tspeech-2.6-hd（高解析自然）
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo（極速低延遲）
speech-02-hd (Classic HD)\tspeech-02-hd（經典高穩 HD）
speech-02-turbo (Classic Turbo)\tspeech-02-turbo（經典 Turbo）
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts（極速朗讀 · 推薦）
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts（高表現力旗艦）
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview（備用免費額度）
Optional (VOXTAP_VOICE)\t可選（透過 VOXTAP_VOICE 傳給指令）
↻ Sync Voices\t↻ 同步音色
Syncing…\t同步中…
Bridge Default\t預設音色
Enter voice ID (VOXTAP_VOICE)\t輸入音色 ID（透過 VOXTAP_VOICE 傳入）
Synced {0} voices — click Voice above to pick\t已同步 {0} 款用戶端音色，點上方「音色」即可選擇
No voice list exposed by this command. Type an optional voice ID above.\t此指令未提供音色清單，可在上方選填音色 ID。
Voice sync timed out\t同步音色逾時
"""

    private static let tsvJa = """
Follow System\tシステムに合わせる
Female\t女性
Male\t男性
Neutral\t中性
Discovered\t検出
Discovered Voices\t検出された音声
‹ Back\t‹ 戻る
Test\t試聴
Stop\t停止
Grant\t許可
Voice Engines\t音声エンジン
macOS System Voice (Offline)\tmacOS システム音声（オフライン）
Add Voice Engine\t音声エンジンを追加
Trigger Key\tトリガーキー
Configure trigger key\tトリガーキーを設定
Reading Speed\t読み上げ速度
More Settings\t詳細設定
Quit VoxTap\tVoxTap を終了
Get Key↗\tキー取得↗
Type\t種類
URL\tURL
Model\tモデル
Voice\t音声
Voice ID\t音声 ID
Language\t言語
Version\tバージョン
Region\tリージョン
Command\tコマンド
Optional for localhost\tlocalhost は空欄可
Pick via ▾ or type model ID\t▾ から選択または入力
Pick via ▾ or type voice ID\t▾ から選択または入力
SiliconFlow\tSiliconFlow
Localhost\tローカル
↻ Probe\t↻ 検出
Probing…\t検出中…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tOpenAI / SiliconFlow / Kokoro 音声を内蔵。「↻ 検出」で自動取得、または ID を直接入力できます。
auto (detect)\tauto（自動検出）
auto (Auto-detect · Recommended)\tauto（自動検出 · 推奨）
zh (Chinese)\tzh（中国語）
Speech Language\t音声言語
✎ Custom Voice ID\t✎ カスタム音声 ID
Choose Voice\t音声を選択
✎ Enter Custom / Cloned Voice ID…\t✎ カスタム / クローン音声 ID を入力…
Enter xAI custom voice ID\txAI カスタム音声 ID を入力
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\txAI 公式 /v1/tts ストリーミング（24kHz PCM）。Eve / Ara / Rex / Sal / Leo およびカスタム音声に対応。
Doubao 3.0\tDoubao 3.0
Doubao 2.0\tDoubao 2.0
Paste Volcengine API key\tVolcengine API キーを貼り付け
✎ Custom / Cloned Voice ID\t✎ カスタム / クローン音声 ID
Enter cloned S_xxx or voice ID\tクローン S_xxx または音声 ID を入力
CN · minimaxi\t中国 · minimaxi
Global · .io\t海外 · .io
Paste MiniMax API key\tMiniMax API キーを貼り付け
Enter cloned or system voice ID\tクローンまたは音声 ID を入力
✎ Custom Voice Name\t✎ カスタム音声名
✎ Enter Custom Voice Name…\t✎ カスタム音声名を入力…
e.g. Kore / Puck\t例：Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tGoogle AI Studio で無料キーを取得。公式 Gemini 音声 30 種を内蔵。
e.g. python3 ~/tts.py\t例：python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tstdin から UTF-8 を読み、24kHz 16-bit モノラル PCM / WAV を stdout に出力します。
Fill Local Demo Command\tローカルテスト例を入力
Delete\t削除
Save\t保存
Modifier Key\t修飾キー
Key Side\tキーの位置
Either Side\t左右どちらでも
Left Only\t左のみ
Right Only\t右のみ
Reading\t読み上げ
Read text in brackets (skip [1])\t括弧内を読み上げ（[1] 脚注は除く）
Skip URLs automatically\tURL を自動スキップ
System\tシステム
Launch at Login\tログイン時に起動
Accessibility\tアクセシビリティ
Granted\t許可済み
Settings…\t設定を開く…
Debug Log\tログ
Open Log…\tログを開く…
Edit\t編集
Undo\t取り消す
Cut\tカット
Copy\tコピー
Paste\tペースト
Select All\tすべてを選択
Speech failed: \t読み上げエラー：
OpenAI-Compatible (Cloud / Local)\tOpenAI 互換（クラウド / ローカル）
Grok (xAI) TTS\tGrok (xAI) 音声
Volcengine · Doubao TTS\tVolcengine · Doubao 音声
MiniMax / Hailuo Speech\tMiniMax / Hailuo 音声
Google Gemini TTS\tGoogle Gemini 音声
Custom Local Command Pipe\tカスタムコマンドパイプ
OpenAI Voice\tOpenAI 音声
Grok Voice\tGrok 音声
MiniMax Voice\tMiniMax 音声
Gemini Voice\tGemini 音声
Custom\tカスタム
Recommended Voices\tおすすめの音声
Recommended Models\tおすすめモデル
Accessibility permission required (toggle off & on if already enabled)\tアクセシビリティ権限が必要です（許可済みの場合は一度オフ→オン）
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap の準備ができました（括弧の中の文章も自然に読み上げます）[1]。さっそくお試しください。
{0} (optional)\t{0}（任意）
{0} (Either {1})\t{0}（左右 {1}）
Left {0} ({1})\t左 {0}（{1}）
Right {0} ({1})\t右 {0}（{1}）
Current: {0}. Select text, tap once to read, tap again to stop.\t現在：{0}。テキストを選択して 1 回押すと読み上げ、もう一度押すと停止します。
Edit or delete "{0}"\t「{0}」を編集または削除
Choose {0}\t{0} を選択
Enter an endpoint URL before probing\t検出前に URL を入力してください
Probing available models and voices…\t利用可能なモデルと音声を検出中…
This endpoint does not expose a list API. Paste model & voice IDs above.\t一覧 API が非公開です。上にモデルと音声 ID を直接貼り付けてください。
Found {0} voices and {1} models — click ▾ to pick\t{0} 音声・{1} モデルを検出しました（▾ から選択）
Discovered Voices ({0})\t検出された音声（{0}）
All Voice Categories ({0} total)\tすべての音声カテゴリ（計 {0} 種）
Discovered Models ({0})\t検出されたモデル（{0}）
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tDoubao 3.0 専用エンドポイント（公式音声 {0} 種内蔵）。
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tDoubao 2.0 専用エンドポイント（公式音声 {0} 種内蔵）。
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tMiniMax 公式多言語音声 {0} 種を内蔵（24kHz PCM ストリーミング）。
Please enter a valid endpoint URL\t有効な URL を入力してください
Please enter a model name\tモデル名を入力してください
Please enter a voice name\t音声名を入力してください
Cloud endpoints require an API key (localhost can be blank)\tクラウド利用には API キーが必要です
Please enter your xAI API key (xai-…)\txAI API キー（xai-…）を入力してください
Please pick or enter a Grok voice ID\tGrok 音声 ID を選択または入力してください
Please enter your Volcengine API Key\tVolcengine API キーを入力してください
That looks like a Voice ID, not an API Key\tAPI キー欄に音声 ID が入力されています
Please pick or enter a Voice ID\t音声 ID を選択または入力してください
Please enter your MiniMax API key\tMiniMax API キーを入力してください
Please pick a model and voice\tモデルと音声を選択してください
Please enter your Gemini API key\tGemini API キーを入力してください
Please enter a command\tコマンドを入力してください
Trigger Mode\tトリガー方式
Single Tap\t単押し
Double Tap\t2回押し
Shortcut\t組み合わせ
Custom Shortcut\tカスタムショートカット
Record…\t記録…
Press keys…\tキーを入力…
Cancel\tキャンセル
Terminal & Clipboard\tターミナル・クリップボード
Fresh copy relay (⌘C → tap in 8s)\tコピー後 8 秒以内のキーで読み上げ
Clipboard Key\tクリップボード
Off\tオフ
Clear\t消去
About\t情報
Check Update\t更新を確認
Checking…\t確認中…
Up to Date ✓\t最新です ✓
Retry\t再試行
Links\tリンク
Website↗\t公式サイト↗
2× {0} ({1})\t2× {0}（{1}）
2× Left {0} ({1})\t2× 左 {0}（{1}）
2× Right {0} ({1})\t2× 右 {0}（{1}）
Get v{0}↗\tv{0} を取得↗
Conflicts with standard shortcut {0}\t標準ショートカット {0} と競合しています
{0} is used by macOS System Settings\t{0} は macOS のシステム設定で使用中です
{0} is used by another app\t{0} は他のアプリで使用中です
Must include ⌃, ⌥, or ⌘ (or F1–F19)\t⌃・⌥・⌘ を含めるか F1–F19 を使用してください
Already used by VoxTap's other shortcut\tVoxTap の別のショートカットと重複しています
Double-tap {0} to read selected text; double-tap again to stop.\t{0} を 2 回押して読み上げ、もう一度 2 回押して停止。
Press {0} to read selected text; press again to stop.\t{0} を押して読み上げ、もう一度押して停止。
Set Shortcut\tショートカット設定
Click & press single key or shortcut…\tクリックしてキーまたは組み合わせを押す…
Listening… press key or combo (Esc to cancel)\t入力待ち… キーを押してください（Esc でキャンセル）
Optional shortcut…\tクリックして設定（任意）
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\t文字キー単体は入力に影響します。⌃/⌥/⇧/⌘、F1–F19、または組み合わせを使用してください
Custom\tカスタム
Select text, then press {0} to read aloud.\tテキストを選択して {0} で読み上げ
Select text first (or press ⌘C), then press {0} to read.\tまずテキストを選択（または ⌘C コピー）してから {0} を押してください
Audio output device unavailable\t利用可能なオーディオ出力デバイスがありません
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tセキュア入力が有効です（パスワード欄・端末）。先に ⌘C でコピーしてから {0} を押してください
Invalid endpoint URL\t無効なエンドポイント URL です
Invalid model name\t無効なモデル名です
Invalid Doubao 3.0 voice ID\t無効な Doubao 3.0 音声 ID です
Invalid MiniMax endpoint URL\t無効な MiniMax エンドポイント URL です
Invalid or unauthorized Volcengine API key.\tVolcengine API キーが無効または権限がありません
Volcengine API key authentication failed (401).\tVolcengine API キー認証に失敗しました（401）
Volcengine returned no audio\tVolcengine から音声が返されませんでした
MiniMax returned no audio\tMiniMax から音声が返されませんでした
Insufficient MiniMax balance or quota (1008).\tMiniMax の残高または無料枠が不足しています（1008）
Gemini daily free quota reached (resets tomorrow).\tGemini の本日の無料枠に達しました（明日リセット）
Gemini error\tGemini エラー
Gemini returned no audio\tGemini から音声が返されませんでした
xAI rate limit or quota exceeded (429).\txAI のレート制限または枠を超過しました（429）
xAI returned no audio data\txAI から音声データが返されませんでした
Please enter a command in settings\t設定でコマンドを入力してください
Unknown error\t不明なエラー
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts（自然な音声・推奨）
tts-1 (Standard low-latency)\ttts-1（標準・低遅延）
tts-1-hd (High definition)\ttts-1-hd（高音質 HD）
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B（推奨）
kokoro (Kokoro-FastAPI local)\tkokoro（Kokoro-FastAPI ローカル）
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1（Edge-TTS / OpenedAI-Speech）
cosyvoice (Local CosyVoice)\tcosyvoice（ローカル CosyVoice）
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts（OpenAI リレー向け）
tts-1 (Universal compatible)\ttts-1（汎用互換）
tts-1-hd (OpenAI HD)\ttts-1-hd（OpenAI HD）
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd（フラッグシップ HD・推奨）
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo（フラッグシップ高速）
speech-2.6-hd (HD Natural)\tspeech-2.6-hd（HD 自然）
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo（低遅延 Turbo）
speech-02-hd (Classic HD)\tspeech-02-hd（クラシック HD）
speech-02-turbo (Classic Turbo)\tspeech-02-turbo（クラシック Turbo）
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts（超高速・推奨）
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts（高表現フラッグシップ）
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview（予備無料枠）
Optional (VOXTAP_VOICE)\t任意（VOXTAP_VOICE で渡されます）
↻ Sync Voices\t↻ 音声を同期
Syncing…\t同期中…
Bridge Default\tデフォルト音声
Enter voice ID (VOXTAP_VOICE)\t音声 ID を入力（VOXTAP_VOICE）
Synced {0} voices — click Voice above to pick\t{0} 件の音声を同期しました。上の「音声」から選択できます
No voice list exposed by this command. Type an optional voice ID above.\t音声一覧に対応していません。上で音声 ID を任意入力できます。
Voice sync timed out\t音声の同期がタイムアウトしました
"""

    private static let tsvKo = """
Follow System\t시스템 설정 따름
Female\t여성
Male\t남성
Neutral\t중성
Discovered\t탐지됨
Discovered Voices\t탐지된 음성
‹ Back\t‹ 뒤로
Test\t미리듣기
Stop\t중지
Grant\t권한 허용
Voice Engines\t음성 엔진
macOS System Voice (Offline)\tmacOS 시스템 음성 (오프라인)
Add Voice Engine\t음성 엔진 추가
Trigger Key\t단축키
Configure trigger key\t단축키 설정
Reading Speed\t읽기 속도
More Settings\t추가 설정
Quit VoxTap\tVoxTap 종료
Get Key↗\t키 발급↗
Type\t유형
URL\t주소
Model\t모델
Voice\t음성
Voice ID\t음성 ID
Language\t언어
Version\t버전
Region\t리전
Command\t명령어
Optional for localhost\tlocalhost는 비워도 됨
Pick via ▾ or type model ID\t▾ 선택 또는 모델 ID 입력
Pick via ▾ or type voice ID\t▾ 선택 또는 음성 ID 입력
SiliconFlow\tSiliconFlow
Localhost\t로컬호스트
↻ Probe\t↻ 탐지
Probing…\t탐지 중…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tOpenAI / SiliconFlow / Kokoro 음성 내장. "↻ 탐지"로 자동 조회하거나 ID를 붙여넣으세요.
auto (detect)\tauto (자동 감지)
auto (Auto-detect · Recommended)\tauto (자동 감지 · 권장)
zh (Chinese)\tzh (중국어)
Speech Language\t음성 언어
✎ Custom Voice ID\t✎ 사용자 지정 음성 ID
Choose Voice\t음성 선택
✎ Enter Custom / Cloned Voice ID…\t✎ 사용자 지정 / 복제 음성 ID 입력…
Enter xAI custom voice ID\txAI 사용자 지정 음성 ID 입력
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\txAI 공식 /v1/tts 스트리밍 (24kHz PCM). Eve / Ara / Rex / Sal / Leo 및 사용자 음성 지원.
Doubao 3.0\tDoubao 3.0
Doubao 2.0\tDoubao 2.0
Paste Volcengine API key\tVolcengine API 키 붙여넣기
✎ Custom / Cloned Voice ID\t✎ 사용자 지정 / 복제 음성 ID
Enter cloned S_xxx or voice ID\t복제 S_xxx 또는 음성 ID 입력
CN · minimaxi\t중국 · minimaxi
Global · .io\t글로벌 · .io
Paste MiniMax API key\tMiniMax API 키 붙여넣기
Enter cloned or system voice ID\t복제 또는 시스템 음성 ID 입력
✎ Custom Voice Name\t✎ 사용자 지정 음성 이름
✎ Enter Custom Voice Name…\t✎ 사용자 지정 음성 이름 입력…
e.g. Kore / Puck\t예: Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tGoogle AI Studio에서 무료 키를 받으세요. 공식 Gemini 음성 30종 내장.
e.g. python3 ~/tts.py\t예: python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tstdin에서 UTF-8 텍스트를 읽어 24kHz 16-bit 모노 PCM/WAV를 stdout으로 출력합니다.
Fill Local Demo Command\t로컬 테스트 예제 입력
Delete\t삭제
Save\t저장
Modifier Key\t보조 키
Key Side\t키 위치
Either Side\t양쪽 모두
Left Only\t왼쪽만
Right Only\t오른쪽만
Reading\t읽기
Read text in brackets (skip [1])\t괄호 안 텍스트 읽기 ([1] 각주 제외)
Skip URLs automatically\tURL 자동 건너뛰기
System\t시스템
Launch at Login\t로그인 시 자동 실행
Accessibility\t손쉬운 사용
Granted\t허용됨
Settings…\t설정 열기…
Debug Log\t로그
Open Log…\t로그 열기…
Edit\t편집
Undo\t실행 취소
Cut\t오려두기
Copy\t복사
Paste\t붙여넣기
Select All\t모두 선택
Speech failed: \t읽기 실패: 
OpenAI-Compatible (Cloud / Local)\tOpenAI 호환 (클라우드 / 로컬)
Grok (xAI) TTS\tGrok (xAI) 음성
Volcengine · Doubao TTS\tVolcengine · Doubao 음성
MiniMax / Hailuo Speech\tMiniMax / Hailuo 음성
Google Gemini TTS\tGoogle Gemini 음성
Custom Local Command Pipe\t사용자 로컬 명령 파이프
OpenAI Voice\tOpenAI 음성
Grok Voice\tGrok 음성
MiniMax Voice\tMiniMax 음성
Gemini Voice\tGemini 음성
Custom\t사용자 지정
Recommended Voices\t추천 음성
Recommended Models\t추천 모델
Accessibility permission required (toggle off & on if already enabled)\t손쉬운 사용 권한이 필요합니다 (이미 켜져 있다면 껐다 켜주세요)
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap을 사용할 준비가 되었습니다 (괄호 안의 내용도 자연스럽게 읽어줍니다)[1]. 지금 바로 사용해 보세요!
{0} (optional)\t{0} (선택)
{0} (Either {1})\t{0} (양쪽 {1})
Left {0} ({1})\t왼쪽 {0} ({1})
Right {0} ({1})\t오른쪽 {0} ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\t현재: {0}. 텍스트 선택 후 한 번 눌러 읽기, 다시 누르면 중지합니다.
Edit or delete "{0}"\t"{0}" 설정 또는 삭제
Choose {0}\t{0} 선택
Enter an endpoint URL before probing\t탐지할 URL을 먼저 입력하세요
Probing available models and voices…\t사용 가능한 모델과 음성을 탐지 중…
This endpoint does not expose a list API. Paste model & voice IDs above.\t목록 API가 비공개입니다. 위에 모델과 음성 ID를 직접 입력하세요.
Found {0} voices and {1} models — click ▾ to pick\t음성 {0}개, 모델 {1}개 탐지됨 (▾ 클릭하여 선택)
Discovered Voices ({0})\t탐지된 음성 ({0})
All Voice Categories ({0} total)\t전체 음성 분류 (총 {0}개)
Discovered Models ({0})\t탐지된 모델 ({0})
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tDoubao 3.0 전용 엔드포인트 (공식 음성 {0}종 내장).
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tDoubao 2.0 전용 엔드포인트 (공식 음성 {0}종 내장).
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tMiniMax 공식 다국어 음성 {0}종 내장 (24kHz PCM 스트리밍).
Please enter a valid endpoint URL\t올바른 URL을 입력하세요
Please enter a model name\t모델 이름을 입력하세요
Please enter a voice name\t음성 이름을 입력하세요
Cloud endpoints require an API key (localhost can be blank)\t클라우드 주소는 API 키가 필요합니다
Please enter your xAI API key (xai-…)\txAI API 키(xai-…)를 입력하세요
Please pick or enter a Grok voice ID\tGrok 음성 ID를 선택하거나 입력하세요
Please enter your Volcengine API Key\tVolcengine API 키를 입력하세요
That looks like a Voice ID, not an API Key\tAPI 키 칸에 음성 ID가 입력되었습니다
Please pick or enter a Voice ID\t음성 ID를 선택하거나 입력하세요
Please enter your MiniMax API key\tMiniMax API 키를 입력하세요
Please pick a model and voice\t모델과 음성을 선택하세요
Please enter your Gemini API key\tGemini API 키를 입력하세요
Please enter a command\t명령어를 입력하세요
Trigger Mode\t트리거 방식
Single Tap\t한 번 누르기
Double Tap\t두 번 누르기
Shortcut\t조합 단축키
Custom Shortcut\t사용자 단축키
Record…\t기록…
Press keys…\t키 입력…
Cancel\t취소
Terminal & Clipboard\t터미널 및 클립보드
Fresh copy relay (⌘C → tap in 8s)\t복사 후 8초 내 키 입력 시 읽기
Clipboard Key\t클립보드 키
Off\t끄기
Clear\t지우기
About\t정보
Check Update\t업데이트 확인
Checking…\t확인 중…
Up to Date ✓\t최신 버전 ✓
Retry\t다시 시도
Links\t링크
Website↗\t웹사이트↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× 왼쪽 {0} ({1})
2× Right {0} ({1})\t2× 오른쪽 {0} ({1})
Get v{0}↗\tv{0} 받기↗
Conflicts with standard shortcut {0}\t기본 단축키 {0}와(과) 충돌합니다
{0} is used by macOS System Settings\t{0}는 macOS 시스템 설정에서 사용 중입니다
{0} is used by another app\t{0}는 다른 앱에서 사용 중입니다
Must include ⌃, ⌥, or ⌘ (or F1–F19)\t⌃, ⌥, ⌘를 포함하거나 F1–F19를 사용하세요
Already used by VoxTap's other shortcut\tVoxTap의 다른 단축키와 중복됩니다
Double-tap {0} to read selected text; double-tap again to stop.\t{0}를 두 번 눌러 읽기, 다시 두 번 눌러 중지합니다.
Press {0} to read selected text; press again to stop.\t{0}를 눌러 읽기, 다시 눌러 중지합니다.
Set Shortcut\t단축키 설정
Click & press single key or shortcut…\t클릭 후 단일 키 또는 조합 단축키 입력…
Listening… press key or combo (Esc to cancel)\t대기 중… 키를 눌러주세요 (Esc 취소)
Optional shortcut…\t클릭하여 설정 (선택)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\t일반 키는 입력에 영향을 줍니다. ⌃/⌥/⇧/⌘, F1–F19 또는 조합 키를 사용하세요
Custom\t사용자 지정
Select text, then press {0} to read aloud.\t텍스트 선택 후 {0}을(를) 눌러 읽기
Select text first (or press ⌘C), then press {0} to read.\t먼저 텍스트를 선택(또는 ⌘C 복사)한 뒤 {0}을(를) 누르세요
Audio output device unavailable\t사용 가능한 오디오 출력 장치가 없습니다
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\t보안 입력이 활성화됨(비밀번호/터미널). 먼저 ⌘C로 복사한 뒤 {0}을(를) 누르세요
Invalid endpoint URL\t잘못된 엔드포인트 URL입니다
Invalid model name\t잘못된 모델 이름입니다
Invalid Doubao 3.0 voice ID\t잘못된 Doubao 3.0 음성 ID입니다
Invalid MiniMax endpoint URL\t잘못된 MiniMax 엔드포인트 URL입니다
Invalid or unauthorized Volcengine API key.\tVolcengine API 키가 유효하지 않거나 권한이 없습니다.
Volcengine API key authentication failed (401).\tVolcengine API 키 인증 실패 (401).
Volcengine returned no audio\tVolcengine에서 오디오를 반환하지 않았습니다
MiniMax returned no audio\tMiniMax에서 오디오를 반환하지 않았습니다
Insufficient MiniMax balance or quota (1008).\tMiniMax 잔액 또는 무료 한도가 부족합니다 (1008).
Gemini daily free quota reached (resets tomorrow).\tGemini 일일 무료 한도에 도달했습니다(내일 초기화).
Gemini error\tGemini 오류
Gemini returned no audio\tGemini에서 오디오를 반환하지 않았습니다
xAI rate limit or quota exceeded (429).\txAI 요청 한도 또는 할당량을 초과했습니다 (429).
xAI returned no audio data\txAI에서 오디오 데이터를 반환하지 않았습니다
Please enter a command in settings\t설정에서 명령어를 입력해 주세요
Unknown error\t알 수 없는 오류
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (자연스러운 음성 · 추천)
tts-1 (Standard low-latency)\ttts-1 (표준 저지연)
tts-1-hd (High definition)\ttts-1-hd (고음질 HD)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (추천)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI 로컬)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (로컬 CosyVoice)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (OpenAI 릴레이용)
tts-1 (Universal compatible)\ttts-1 (범용 호환)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (플래그십 HD · 추천)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (플래그십 고속)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD 자연)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (저지연 Turbo)
speech-02-hd (Classic HD)\tspeech-02-hd (클래식 HD)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (클래식 Turbo)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (초고속 · 추천)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (고표현 플래그십)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (예비 무료 풀)
Optional (VOXTAP_VOICE)\t선택 사항 (VOXTAP_VOICE로 전달)
↻ Sync Voices\t↻ 음성 동기화
Syncing…\t동기화 중…
Bridge Default\t기본 음성
Enter voice ID (VOXTAP_VOICE)\t음성 ID 입력 (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\t{0}개 음성을 동기화했습니다. 위의 음성을 클릭해 선택하세요
No voice list exposed by this command. Type an optional voice ID above.\t이 명령은 음성 목록을 제공하지 않습니다. 위에 음성 ID를 직접 입력하세요.
Voice sync timed out\t음성 동기화 시간 초과
"""

    private static let tsvEs = """
Follow System\tSeguir el sistema
Female\tFemenina
Male\tMasculina
Neutral\tNeutra
Discovered\tDetectadas
Discovered Voices\tVoces detectadas
‹ Back\t‹ Volver
Test\tProbar
Stop\tParar
Grant\tPermitir
Voice Engines\tMotores de voz
macOS System Voice (Offline)\tVoz del sistema macOS (Sin conexión)
Add Voice Engine\tAñadir motor de voz
Trigger Key\tTecla
Configure trigger key\tConfigurar tecla
Reading Speed\tVelocidad
More Settings\tMás ajustes
Quit VoxTap\tSalir de VoxTap
Get Key↗\tClave↗
Type\tTipo
URL\tURL
Model\tModelo
Voice\tVoz
Voice ID\tID Voz
Language\tIdioma
Version\tVersión
Region\tRegión
Command\tComando
Optional for localhost\tOpcional para localhost
Pick via ▾ or type model ID\tElige con ▾ o escribe ID
Pick via ▾ or type voice ID\tElige con ▾ o escribe ID
Localhost\tLocalhost
↻ Probe\t↻ Detectar
Probing…\tBuscando…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tVoces OpenAI / SiliconFlow / Kokoro integradas. Pulsa "↻ Detectar" o pega cualquier ID.
auto (detect)\tauto (detectar)
auto (Auto-detect · Recommended)\tauto (Auto · Recomendado)
zh (Chinese)\tzh (Chino)
Speech Language\tIdioma de voz
✎ Custom Voice ID\t✎ ID de voz personalizado
Choose Voice\tElegir voz
✎ Enter Custom / Cloned Voice ID…\t✎ Escribir ID personalizado…
Enter xAI custom voice ID\tID de voz personalizado xAI
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\tUsa streaming oficial xAI /v1/tts (PCM 24kHz). Incluye Eve, Ara, Rex, Sal y Leo.
Paste Volcengine API key\tPega tu API key de Volcengine
✎ Custom / Cloned Voice ID\t✎ ID personalizado / clonado
Enter cloned S_xxx or voice ID\tIntroduce ID clonado S_xxx
Paste MiniMax API key\tPega tu API key de MiniMax
Enter cloned or system voice ID\tIntroduce ID de voz
✎ Custom Voice Name\t✎ Nombre de voz personalizado
✎ Enter Custom Voice Name…\t✎ Escribir nombre de voz…
e.g. Kore / Puck\tej. Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tClave gratis en Google AI Studio. Incluye las 30 voces oficiales de Gemini.
e.g. python3 ~/tts.py\tej. python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tLee UTF-8 por stdin y envía audio PCM/WAV mono 24kHz 16-bit a stdout.
Fill Local Demo Command\tUsar ejemplo local
Delete\tBorrar
Save\tGuardar
Modifier Key\tTecla modificadora
Key Side\tLado de la tecla
Either Side\tAmbos lados
Left Only\tSolo izquierda
Right Only\tSolo derecha
Reading\tLectura
Read text in brackets (skip [1])\tLeer texto entre paréntesis (salta [1])
Skip URLs automatically\tOmitir enlaces URL
System\tSistema
Launch at Login\tAbrir al iniciar sesión
Accessibility\tAccesibilidad
Granted\tConcedido
Settings…\tAjustes…
Debug Log\tRegistro
Open Log…\tVer log…
Edit\tEdición
Undo\tDeshacer
Cut\tCortar
Copy\tCopiar
Paste\tPegar
Select All\tSeleccionar todo
Speech failed: \tError de lectura: 
OpenAI-Compatible (Cloud / Local)\tCompatible OpenAI (Nube / Local)
Custom Local Command Pipe\tComando local personalizado
OpenAI Voice\tVoz OpenAI
Grok Voice\tVoz Grok
MiniMax Voice\tVoz MiniMax
Gemini Voice\tVoz Gemini
Custom\tPersonalizado
Recommended Voices\tVoces recomendadas
Recommended Models\tModelos recomendados
Accessibility permission required (toggle off & on if already enabled)\tSe requiere permiso de Accesibilidad
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap está listo para usar (el texto entre paréntesis también se lee con naturalidad)[1]. ¡Disfrútalo!
{0} (optional)\t{0} (opcional)
{0} (Either {1})\t{0} (Ambas {1})
Left {0} ({1})\tIzq. {0} ({1})
Right {0} ({1})\tDer. {0} ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\tActual: {0}. Selecciona texto, pulsa una vez para leer y otra para parar.
Edit or delete "{0}"\tEditar o borrar "{0}"
Choose {0}\tElegir {0}
Found {0} voices and {1} models — click ▾ to pick\t{0} voces y {1} modelos hallados — pulsa ▾
Discovered Voices ({0})\tVoces detectadas ({0})
All Voice Categories ({0} total)\tTodas las categorías ({0})
Discovered Models ({0})\tModelos detectados ({0})
Trigger Mode\tModo de activación
Single Tap\t1 toque
Double Tap\t2 toques
Shortcut\tAtajo
Custom Shortcut\tAtajo personalizado
Record…\tGrabar…
Press keys…\tPulsa teclas…
Cancel\tCancelar
Terminal & Clipboard\tTerminal y portapapeles
Fresh copy relay (⌘C → tap in 8s)\tLeer copia reciente (⌘C → 8s)
Clipboard Key\tPortapapeles
Off\tDesact.
Clear\tBorrar
About\tAcerca de
Check Update\tBuscar act.
Checking…\tBuscando…
Up to Date ✓\tAl día ✓
Retry\tReintentar
Links\tEnlaces
Website↗\tWeb↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× Izq. {0} ({1})
2× Right {0} ({1})\t2× Der. {0} ({1})
Get v{0}↗\tBajar v{0}↗
Conflicts with standard shortcut {0}\tConflicto con atajo estándar {0}
{0} is used by macOS System Settings\t{0} está en uso por macOS
{0} is used by another app\t{0} está en uso por otra app
Must include ⌃, ⌥, or ⌘ (or F1–F19)\tDebe incluir ⌃, ⌥ o ⌘ (o F1–F19)
Already used by VoxTap's other shortcut\tYa usado por otro atajo de VoxTap
Double-tap {0} to read selected text; double-tap again to stop.\tPulsa dos veces {0} para leer; otra vez para parar.
Press {0} to read selected text; press again to stop.\tPulsa {0} para leer; otra vez para parar.
Set Shortcut\tConfigurar atajo
Click & press single key or shortcut…\tHaz clic y pulsa una tecla o atajo…
Listening… press key or combo (Esc to cancel)\tEscuchando… pulsa tecla o combo (Esc cancela)
Optional shortcut…\tClic para configurar (opcional)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\tLas teclas simples afectan la escritura: usa ⌃/⌥/⇧/⌘, F1–F19 o un atajo
Custom\tPersonalizado
Select text, then press {0} to read aloud.\tSelecciona texto y pulsa {0} para leer.
Select text first (or press ⌘C), then press {0} to read.\tSelecciona texto primero (o pulsa ⌘C) y luego {0}
Audio output device unavailable\tNo hay dispositivo de salida de audio disponible
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tEntrada segura activa (contraseña/terminal). Pulsa ⌘C primero y luego {0}.
Cloud endpoints require an API key (localhost can be blank)\tLos endpoints en la nube requieren API Key (localhost puede quedar vacío)
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tEndpoint Doubao 2.0 con las {0} voces oficiales.
Doubao 3.0\tDoubao 3.0
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tEndpoint Doubao 3.0 con las {0} voces oficiales y prosodia contextual.
Enter an endpoint URL before probing\tIntroduce una URL de endpoint antes de detectar
Google Gemini TTS\tGoogle Gemini TTS
Grok (xAI) TTS\tGrok (xAI) TTS
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tIncluye las {0} voces multilingües oficiales de MiniMax (PCM 24kHz).
MiniMax / Hailuo Speech\tMiniMax / Hailuo Speech
Please enter a command\tIntroduce un comando
Please enter a command in settings\tIntroduce un comando en ajustes
Please enter a model name\tIntroduce un nombre de modelo
Please enter a valid endpoint URL\tIntroduce una URL de endpoint válida
Please enter a voice name\tIntroduce un nombre de voz
Please enter your Gemini API key\tIntroduce tu API Key de Gemini
Please enter your MiniMax API key\tIntroduce tu API Key de MiniMax
Please enter your Volcengine API Key\tIntroduce tu API Key de Volcengine
Please enter your xAI API key (xai-…)\tIntroduce tu API Key de xAI (xai-…)
Please pick a model and voice\tSelecciona un modelo y una voz
Please pick or enter a Grok voice ID\tSelecciona o escribe un ID de voz Grok
Please pick or enter a Voice ID\tSelecciona o escribe un ID de voz
Probing available models and voices…\tDetectando modelos y voces disponibles…
SiliconFlow\tSiliconFlow
That looks like a Voice ID, not an API Key\tEso parece un ID de voz, no una API Key
This endpoint does not expose a list API. Paste model & voice IDs above.\tEste endpoint no expone lista. Pega arriba los IDs de modelo y voz.
Volcengine · Doubao TTS\tVolcengine · Doubao TTS
Invalid endpoint URL\tURL de endpoint no válida
Invalid model name\tNombre de modelo no válido
Invalid Doubao 3.0 voice ID\tID de voz Doubao 3.0 no válido
Invalid MiniMax endpoint URL\tURL de MiniMax no válida
Invalid or unauthorized Volcengine API key.\tAPI Key de Volcengine no válida o sin permiso.
Volcengine API key authentication failed (401).\tError de autenticación de Volcengine (401).
Volcengine returned no audio\tVolcengine no devolvió audio
MiniMax returned no audio\tMiniMax no devolvió audio
Insufficient MiniMax balance or quota (1008).\tSaldo o cuota de MiniMax insuficiente (1008).
Gemini daily free quota reached (resets tomorrow).\tCuota gratuita diaria de Gemini agotada (se restablece mañana).
Gemini error\tError de Gemini
Gemini returned no audio\tGemini no devolvió audio
xAI rate limit or quota exceeded (429).\tLímite de uso o cuota de xAI excedido (429).
xAI returned no audio data\txAI no devolvió datos de audio
Unknown error\tError desconocido
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (Natural · Recomendado)
tts-1 (Standard low-latency)\ttts-1 (Estándar baja latencia)
tts-1-hd (High definition)\ttts-1-hd (Alta definición)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (Recomendado)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI local)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (CosyVoice local)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (Relay OpenAI común)
tts-1 (Universal compatible)\ttts-1 (Compatible universal)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (HD insignia · Recomendado)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (Turbo insignia · Rápido)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD Natural)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (Turbo baja latencia)
speech-02-hd (Classic HD)\tspeech-02-hd (HD clásico)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (Turbo clásico)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (Ultrarrápido · Recomendado)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (Insignia expresivo)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (Cuota gratuita de respaldo)
Optional (VOXTAP_VOICE)\tOpcional (enviado en VOXTAP_VOICE)
↻ Sync Voices\t↻ Sincronizar voces
Syncing…\tSincronizando…
Bridge Default\tVoz predeterminada
Enter voice ID (VOXTAP_VOICE)\tIntroduce ID de voz (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\t{0} voces sincronizadas — haz clic en Voz arriba para elegir
No voice list exposed by this command. Type an optional voice ID above.\tEste comando no expone lista de voces. Escribe un ID arriba si lo deseas.
Voice sync timed out\tTiempo de espera agotado al sincronizar voces
"""

    private static let tsvFr = """
Follow System\tSelon le système
Female\tFéminine
Male\tMasculine
Neutral\tNeutre
Discovered\tDétectées
Discovered Voices\tVoix détectées
‹ Back\t‹ Retour
Test\tTester
Stop\tArrêter
Grant\tAutoriser
Voice Engines\tMoteurs vocaux
macOS System Voice (Offline)\tVoix système macOS (Hors ligne)
Add Voice Engine\tAjouter un moteur vocal
Trigger Key\tTouche
Configure trigger key\tConfigurer la touche
Reading Speed\tVitesse
More Settings\tPlus de réglages
Quit VoxTap\tQuitter VoxTap
Get Key↗\tClé↗
Type\tType
URL\tURL
Model\tModèle
Voice\tVoix
Voice ID\tID Voix
Language\tLangue
Version\tVersion
Region\tRégion
Command\tCommande
Optional for localhost\tOptionnel en local
Pick via ▾ or type model ID\tChoisir via ▾ ou saisir
Pick via ▾ or type voice ID\tChoisir via ▾ ou saisir
Localhost\tLocalhost
↻ Probe\t↻ Sonder
Probing…\tAnalyse…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tVoix OpenAI / SiliconFlow / Kokoro intégrées. Cliquez sur « ↻ Sonder » ou collez un ID.
auto (detect)\tauto (détection)
auto (Auto-detect · Recommended)\tauto (Auto · Recommandé)
zh (Chinese)\tzh (Chinois)
Speech Language\tLangue vocale
✎ Custom Voice ID\t✎ ID de voix personnalisé
Choose Voice\tChoisir une voix
✎ Enter Custom / Cloned Voice ID…\t✎ Saisir un ID personnalisé…
Enter xAI custom voice ID\tID de voix personnalisé xAI
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\tStreaming officiel xAI /v1/tts (PCM 24kHz). Voix Eve, Ara, Rex, Sal, Leo intégrées.
Paste Volcengine API key\tCollez la clé API Volcengine
✎ Custom / Cloned Voice ID\t✎ ID personnalisé / cloné
Enter cloned S_xxx or voice ID\tSaisir ID cloné S_xxx
Paste MiniMax API key\tCollez la clé API MiniMax
Enter cloned or system voice ID\tSaisir un ID de voix
✎ Custom Voice Name\t✎ Nom de voix personnalisé
✎ Enter Custom Voice Name…\t✎ Saisir un nom de voix…
e.g. Kore / Puck\tex. Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tClé gratuite sur Google AI Studio. Inclut les 30 voix officielles Gemini.
e.g. python3 ~/tts.py\tex. python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tLit UTF-8 sur stdin et envoie du PCM/WAV mono 24kHz 16-bit sur stdout.
Fill Local Demo Command\tExemple local
Delete\tSuppr.
Save\tEnreg.
Modifier Key\tTouche modificatrice
Key Side\tCôté de la touche
Either Side\tLes deux côtés
Left Only\tGauche uniquement
Right Only\tDroite uniquement
Reading\tLecture
Read text in brackets (skip [1])\tLire les parenthèses (ignore [1])
Skip URLs automatically\tIgnorer les liens URL
System\tSystème
Launch at Login\tLancer au démarrage
Accessibility\tAccessibilité
Granted\tAccordé
Settings…\tRéglages…
Debug Log\tJournal
Open Log…\tOuvrir…
Edit\tÉdition
Undo\tAnnuler
Cut\tCouper
Copy\tCopier
Paste\tColler
Select All\tTout sélectionner
Speech failed: \tÉchec de lecture : 
OpenAI-Compatible (Cloud / Local)\tCompatible OpenAI (Cloud / Local)
Custom Local Command Pipe\tCommande locale personnalisée
OpenAI Voice\tVoix OpenAI
Grok Voice\tVoix Grok
MiniMax Voice\tVoix MiniMax
Gemini Voice\tVoix Gemini
Custom\tPersonnalisé
Recommended Voices\tVoix recommandées
Recommended Models\tModèles recommandés
Accessibility permission required (toggle off & on if already enabled)\tAutorisation d'accessibilité requise
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap est prêt à être utilisé (le texte entre parenthèses est lu naturellement aussi)[1]. Bonne écoute !
{0} (optional)\t{0} (optionnel)
{0} (Either {1})\t{0} (Les deux {1})
Left {0} ({1})\t{0} gauche ({1})
Right {0} ({1})\t{0} droite ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\tActuel : {0}. Sélectionnez un texte, appuyez pour lire, encore pour arrêter.
Edit or delete "{0}"\tModifier ou supprimer « {0} »
Choose {0}\tChoisir {0}
Found {0} voices and {1} models — click ▾ to pick\t{0} voix et {1} modèles trouvés — cliquez sur ▾
Discovered Voices ({0})\tVoix détectées ({0})
All Voice Categories ({0} total)\tToutes les catégories ({0})
Discovered Models ({0})\tModèles détectés ({0})
Trigger Mode\tMode de déclenchement
Single Tap\t1 appui
Double Tap\t2 appuis
Shortcut\tRaccourci
Custom Shortcut\tRaccourci personnalisé
Record…\tEnreg.…
Press keys…\tAppuyez…
Cancel\tAnnuler
Terminal & Clipboard\tTerminal et presse-papiers
Fresh copy relay (⌘C → tap in 8s)\tLire copie récente (⌘C → 8s)
Clipboard Key\tPresse-papiers
Off\tAucun
Clear\tEffacer
About\tÀ propos
Check Update\tMises à jour
Checking…\tVérif.…
Up to Date ✓\tÀ jour ✓
Retry\tRéessayer
Links\tLiens
Website↗\tSite↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× {0} G ({1})
2× Right {0} ({1})\t2× {0} D ({1})
Get v{0}↗\tMaj v{0}↗
Conflicts with standard shortcut {0}\tConflit avec le raccourci {0}
{0} is used by macOS System Settings\t{0} est utilisé par macOS
{0} is used by another app\t{0} est utilisé par une autre app
Must include ⌃, ⌥, or ⌘ (or F1–F19)\tIncluez ⌃, ⌥ ou ⌘ (ou F1–F19)
Already used by VoxTap's other shortcut\tDéjà utilisé par VoxTap
Double-tap {0} to read selected text; double-tap again to stop.\tAppuyez deux fois sur {0} pour lire ou arrêter.
Press {0} to read selected text; press again to stop.\tAppuyez sur {0} pour lire ou arrêter.
Set Shortcut\tDéfinir le raccourci
Click & press single key or shortcut…\tCliquez puis appuyez sur une touche ou un raccourci…
Listening… press key or combo (Esc to cancel)\tÉcoute… appuyez sur une touche (Échap annule)
Optional shortcut…\tCliquez pour définir (facultatif)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\tLes touches simples gênent la saisie : utilisez ⌃/⌥/⇧/⌘, F1–F19 ou un raccourci
Custom\tPersonnalisé
Select text, then press {0} to read aloud.\tSélectionnez du texte puis appuyez sur {0}.
Select text first (or press ⌘C), then press {0} to read.\tSélectionnez du texte (ou ⌘C) puis appuyez sur {0}
Audio output device unavailable\tAucun périphérique de sortie audio disponible
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tSaisie sécurisée active (mot de passe/terminal). Faites ⌘C puis {0}.
Cloud endpoints require an API key (localhost can be blank)\tLes serveurs cloud exigent une clé API (localhost peut rester vide)
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tEndpoint Doubao 2.0 avec les {0} voix officielles.
Doubao 3.0\tDoubao 3.0
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tEndpoint Doubao 3.0 avec les {0} voix officielles et prosodie contextuelle.
Enter an endpoint URL before probing\tSaisissez une URL d'endpoint avant de détecter
Google Gemini TTS\tGoogle Gemini TTS
Grok (xAI) TTS\tGrok (xAI) TTS
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tInclut les {0} voix multilingues officielles MiniMax (PCM 24kHz).
MiniMax / Hailuo Speech\tMiniMax / Hailuo Speech
Please enter a command\tVeuillez saisir une commande
Please enter a command in settings\tVeuillez saisir une commande dans les réglages
Please enter a model name\tVeuillez saisir un nom de modèle
Please enter a valid endpoint URL\tVeuillez saisir une URL valide
Please enter a voice name\tVeuillez saisir un nom de voix
Please enter your Gemini API key\tVeuillez saisir votre clé API Gemini
Please enter your MiniMax API key\tVeuillez saisir votre clé API MiniMax
Please enter your Volcengine API Key\tVeuillez saisir votre clé API Volcengine
Please enter your xAI API key (xai-…)\tVeuillez saisir votre clé API xAI (xai-…)
Please pick a model and voice\tVeuillez choisir un modèle et une voix
Please pick or enter a Grok voice ID\tChoisissez ou saisissez un ID de voix Grok
Please pick or enter a Voice ID\tChoisissez ou saisissez un ID de voix
Probing available models and voices…\tDétection des modèles et voix disponibles…
SiliconFlow\tSiliconFlow
That looks like a Voice ID, not an API Key\tCela ressemble à un ID de voix, pas à une clé API
This endpoint does not expose a list API. Paste model & voice IDs above.\tCet endpoint n'expose pas de liste. Collez les IDs ci-dessus.
Volcengine · Doubao TTS\tVolcengine · Doubao TTS
Invalid endpoint URL\tURL d'endpoint invalide
Invalid model name\tNom de modèle invalide
Invalid Doubao 3.0 voice ID\tID de voix Doubao 3.0 invalide
Invalid MiniMax endpoint URL\tURL MiniMax invalide
Invalid or unauthorized Volcengine API key.\tClé API Volcengine invalide ou non autorisée.
Volcengine API key authentication failed (401).\tÉchec d'authentification Volcengine (401).
Volcengine returned no audio\tVolcengine n'a renvoyé aucun audio
MiniMax returned no audio\tMiniMax n'a renvoyé aucun audio
Insufficient MiniMax balance or quota (1008).\tSolde ou quota MiniMax insuffisant (1008).
Gemini daily free quota reached (resets tomorrow).\tQuota gratuit quotidien Gemini atteint (réinitialisé demain).
Gemini error\tErreur Gemini
Gemini returned no audio\tGemini n'a renvoyé aucun audio
xAI rate limit or quota exceeded (429).\tLimite de débit ou quota xAI dépassé (429).
xAI returned no audio data\txAI n'a renvoyé aucune donnée audio
Unknown error\tErreur inconnue
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (Naturel · Recommandé)
tts-1 (Standard low-latency)\ttts-1 (Standard faible latence)
tts-1-hd (High definition)\ttts-1-hd (Haute définition)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (Recommandé)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI local)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (CosyVoice local)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (Relais OpenAI courant)
tts-1 (Universal compatible)\ttts-1 (Compatible universel)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (HD phare · Recommandé)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (Turbo phare · Rapide)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD Naturel)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (Turbo faible latence)
speech-02-hd (Classic HD)\tspeech-02-hd (HD classique)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (Turbo classique)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (Ultra-rapide · Recommandé)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (Phare expressif)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (Quota gratuit de secours)
Optional (VOXTAP_VOICE)\tOptionnel (transmis via VOXTAP_VOICE)
↻ Sync Voices\t↻ Synchroniser
Syncing…\tSynchronisation…
Bridge Default\tVoix par défaut
Enter voice ID (VOXTAP_VOICE)\tSaisir l’ID de voix (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\t{0} voix synchronisées — cliquez sur Voix ci-dessus pour choisir
No voice list exposed by this command. Type an optional voice ID above.\tCette commande n’expose pas de liste de voix. Saisissez un ID ci-dessus.
Voice sync timed out\tDélai de synchronisation des voix dépassé
"""

    private static let tsvDe = """
Follow System\tSystemsprache
Female\tWeiblich
Male\tMännlich
Neutral\tNeutral
Discovered\tErkannt
Discovered Voices\tErkannte Stimmen
‹ Back\t‹ Zurück
Test\tTesten
Stop\tStopp
Grant\tErlauben
Voice Engines\tSprach-Engines
macOS System Voice (Offline)\tmacOS-Systemstimme (Offline)
Add Voice Engine\tSprach-Engine hinzufügen
Trigger Key\tTaste
Configure trigger key\tTaste konfigurieren
Reading Speed\tTempo
More Settings\tWeitere Einstellungen
Quit VoxTap\tVoxTap beenden
Get Key↗\tKey↗
Type\tTyp
URL\tURL
Model\tModell
Voice\tStimme
Voice ID\tStimm-ID
Language\tSprache
Version\tVersion
Region\tRegion
Command\tBefehl
Optional for localhost\tOptional für localhost
Pick via ▾ or type model ID\tÜber ▾ wählen oder eingeben
Pick via ▾ or type voice ID\tÜber ▾ wählen oder eingeben
Localhost\tLocalhost
↻ Probe\t↻ Prüfen
Probing…\tPrüfe…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tOpenAI / SiliconFlow / Kokoro integriert. „↻ Prüfen“ erkennt APIs, oder ID direkt einfügen.
auto (detect)\tauto (erkennen)
auto (Auto-detect · Recommended)\tauto (Automatisch · Empfohlen)
zh (Chinese)\tzh (Chinesisch)
Speech Language\tSprache
✎ Custom Voice ID\t✎ Eigene Stimm-ID
Choose Voice\tStimme wählen
✎ Enter Custom / Cloned Voice ID…\t✎ Eigene Stimm-ID eingeben…
Enter xAI custom voice ID\txAI Stimm-ID eingeben
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\tOffizielles xAI /v1/tts Streaming (24kHz PCM). Eve, Ara, Rex, Sal & Leo integriert.
Paste Volcengine API key\tVolcengine API-Key einfügen
✎ Custom / Cloned Voice ID\t✎ Eigene / geklonte Stimm-ID
Enter cloned S_xxx or voice ID\tGeklonte S_xxx oder ID eingeben
Paste MiniMax API key\tMiniMax API-Key einfügen
Enter cloned or system voice ID\tStimm-ID eingeben
✎ Custom Voice Name\t✎ Eigener Stimmname
✎ Enter Custom Voice Name…\t✎ Stimmname eingeben…
e.g. Kore / Puck\tz. B. Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tKostenloser Key im Google AI Studio. Alle 30 offiziellen Gemini-Stimmen enthalten.
e.g. python3 ~/tts.py\tz. B. python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tLiest UTF-8 von stdin und gibt 24kHz 16-Bit Mono PCM/WAV über stdout aus.
Fill Local Demo Command\tLokales Beispiel
Delete\tLöschen
Save\tSichern
Modifier Key\tSondertaste
Key Side\tTastenseite
Either Side\tBeide Seiten
Left Only\tNur links
Right Only\tNur rechts
Reading\tVorlesen
Read text in brackets (skip [1])\tText in Klammern lesen (ohne [1])
Skip URLs automatically\tURLs automatisch überspringen
System\tSystem
Launch at Login\tBei Anmeldung starten
Accessibility\tBedienungshilfen
Granted\tErteilt
Settings…\tÖffnen…
Debug Log\tProtokoll
Open Log…\tAnzeigen…
Edit\tBearbeiten
Undo\tWiderrufen
Cut\tAusschneiden
Copy\tKopieren
Paste\tEinsetzen
Select All\tAlles auswählen
Speech failed: \tFehler beim Vorlesen: 
OpenAI-Compatible (Cloud / Local)\tOpenAI-kompatibel (Cloud / Lokal)
Custom Local Command Pipe\tEigener lokaler Befehl
OpenAI Voice\tOpenAI-Stimme
Grok Voice\tGrok-Stimme
MiniMax Voice\tMiniMax-Stimme
Gemini Voice\tGemini-Stimme
Custom\tEigene
Recommended Voices\tEmpfohlene Stimmen
Recommended Models\tEmpfohlene Modelle
Accessibility permission required (toggle off & on if already enabled)\tBedienungshilfen-Berechtigung erforderlich
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap ist einsatzbereit (Text in Klammern wird ebenfalls natürlich vorgelesen)[1]. Viel Spaß!
{0} (optional)\t{0} (optional)
{0} (Either {1})\t{0} (Beide {1})
Left {0} ({1})\tLinks {0} ({1})
Right {0} ({1})\tRechts {0} ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\tAktuell: {0}. Text markieren, einmal tippen zum Lesen, erneut zum Stoppen.
Edit or delete "{0}"\t„{0}“ bearbeiten oder löschen
Choose {0}\t{0} wählen
Found {0} voices and {1} models — click ▾ to pick\t{0} Stimmen & {1} Modelle gefunden — ▾ klicken
Discovered Voices ({0})\tErkannte Stimmen ({0})
All Voice Categories ({0} total)\tAlle Kategorien ({0})
Discovered Models ({0})\tErkannte Modelle ({0})
Trigger Mode\tAuslöser-Modus
Single Tap\t1× Tippen
Double Tap\t2× Tippen
Shortcut\tKurzbefehl
Custom Shortcut\tEigener Kurzbefehl
Record…\tAufnehmen…
Press keys…\tDrücken…
Cancel\tAbbrechen
Terminal & Clipboard\tTerminal & Zwischenablage
Fresh copy relay (⌘C → tap in 8s)\tKopie in 8s direkt vorlesen
Clipboard Key\tZwischenablage
Off\tAus
Clear\tLöschen
About\tÜber
Check Update\tUpdates…
Checking…\tPrüfe…
Up to Date ✓\tAktuell ✓
Retry\tErneut
Links\tLinks
Website↗\tWebsite↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× Links {0} ({1})
2× Right {0} ({1})\t2× Rechts {0} ({1})
Get v{0}↗\tv{0} laden↗
Conflicts with standard shortcut {0}\tKonflikt mit Standardbefehl {0}
{0} is used by macOS System Settings\t{0} wird von macOS verwendet
{0} is used by another app\t{0} wird von einer anderen App genutzt
Must include ⌃, ⌥, or ⌘ (or F1–F19)\tMuss ⌃, ⌥ oder ⌘ enthalten (oder F1–F19)
Already used by VoxTap's other shortcut\tBereits von VoxTap belegt
Double-tap {0} to read selected text; double-tap again to stop.\t{0} zweimal tippen zum Vorlesen oder Stoppen.
Press {0} to read selected text; press again to stop.\t{0} drücken zum Vorlesen oder Stoppen.
Set Shortcut\tKurzbefehl festlegen
Click & press single key or shortcut…\tKlicken und Taste oder Kurzbefehl drücken…
Listening… press key or combo (Esc to cancel)\tHöre zu… Taste drücken (Esc bricht ab)
Optional shortcut…\tKlicken zum Festlegen (optional)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\tEinfache Tasten stören das Tippen – nutze ⌃/⌥/⇧/⌘, F1–F19 oder eine Kombination
Custom\tEigene
Select text, then press {0} to read aloud.\tText markieren und {0} drücken.
Select text first (or press ⌘C), then press {0} to read.\tZuerst Text markieren (oder ⌘C), dann {0} drücken
Audio output device unavailable\tKein Audio-Ausgabegerät verfügbar
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tSichere Eingabe aktiv (Passwort/Terminal). Erst ⌘C, dann {0} drücken.
Cloud endpoints require an API key (localhost can be blank)\tCloud-Endpunkte erfordern einen API-Key (localhost optional)
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tDoubao-2.0-Endpunkt mit allen {0} offiziellen Stimmen.
Doubao 3.0\tDoubao 3.0
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tDoubao-3.0-Endpunkt mit allen {0} offiziellen Stimmen und Kontext-Prosodie.
Enter an endpoint URL before probing\tVor dem Suchen bitte eine Endpunkt-URL eingeben
Google Gemini TTS\tGoogle Gemini TTS
Grok (xAI) TTS\tGrok (xAI) TTS
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tEnthält alle {0} offiziellen mehrsprachigen MiniMax-Stimmen (24kHz PCM).
MiniMax / Hailuo Speech\tMiniMax / Hailuo Speech
Please enter a command\tBitte einen Befehl eingeben
Please enter a command in settings\tBitte in den Einstellungen einen Befehl eingeben
Please enter a model name\tBitte einen Modellnamen eingeben
Please enter a valid endpoint URL\tBitte eine gültige Endpunkt-URL eingeben
Please enter a voice name\tBitte einen Stimmennamen eingeben
Please enter your Gemini API key\tBitte Gemini-API-Key eingeben
Please enter your MiniMax API key\tBitte MiniMax-API-Key eingeben
Please enter your Volcengine API Key\tBitte Volcengine-API-Key eingeben
Please enter your xAI API key (xai-…)\tBitte xAI-API-Key eingeben (xai-…)
Please pick a model and voice\tBitte Modell und Stimme auswählen
Please pick or enter a Grok voice ID\tBitte Grok-Stimmen-ID wählen oder eingeben
Please pick or enter a Voice ID\tBitte Stimmen-ID wählen oder eingeben
Probing available models and voices…\tVerfügbare Modelle und Stimmen werden gesucht…
SiliconFlow\tSiliconFlow
That looks like a Voice ID, not an API Key\tDas sieht nach einer Stimmen-ID aus, nicht nach einem API-Key
This endpoint does not expose a list API. Paste model & voice IDs above.\tEndpunkt bietet keine Listen-API. Modell- & Stimmen-ID oben einfügen.
Volcengine · Doubao TTS\tVolcengine · Doubao TTS
Invalid endpoint URL\tUngültige Endpunkt-URL
Invalid model name\tUngültiger Modellname
Invalid Doubao 3.0 voice ID\tUngültige Doubao-3.0-Stimmen-ID
Invalid MiniMax endpoint URL\tUngültige MiniMax-URL
Invalid or unauthorized Volcengine API key.\tVolcengine-API-Key ungültig oder nicht autorisiert.
Volcengine API key authentication failed (401).\tVolcengine-Authentifizierung fehlgeschlagen (401).
Volcengine returned no audio\tVolcengine hat kein Audio zurückgegeben
MiniMax returned no audio\tMiniMax hat kein Audio zurückgegeben
Insufficient MiniMax balance or quota (1008).\tMiniMax-Guthaben oder Kontingent erschöpft (1008).
Gemini daily free quota reached (resets tomorrow).\tTägliches Gemini-Freikontingent erreicht (morgen zurückgesetzt).
Gemini error\tGemini-Fehler
Gemini returned no audio\tGemini hat kein Audio zurückgegeben
xAI rate limit or quota exceeded (429).\txAI-Ratenlimit oder Kontingent überschritten (429).
xAI returned no audio data\txAI hat keine Audiodaten zurückgegeben
Unknown error\tUnbekannter Fehler
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (Natürlich · Empfohlen)
tts-1 (Standard low-latency)\ttts-1 (Standard geringe Latenz)
tts-1-hd (High definition)\ttts-1-hd (Hohe Auflösung)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (Empfohlen)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI lokal)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (Lokales CosyVoice)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (Übliches OpenAI-Relay)
tts-1 (Universal compatible)\ttts-1 (Universell kompatibel)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (Flaggschiff HD · Empfohlen)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (Flaggschiff Turbo · Schnell)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD Natürlich)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (Turbo geringe Latenz)
speech-02-hd (Classic HD)\tspeech-02-hd (Klassisch HD)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (Klassisch Turbo)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (Ultraschnell · Empfohlen)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (Ausdrucksstarkes Flaggschiff)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (Ersatz-Freikontingent)
Optional (VOXTAP_VOICE)\tOptional (über VOXTAP_VOICE)
↻ Sync Voices\t↻ Synchronisieren
Syncing…\tSynchronisiere…
Bridge Default\tStandardstimme
Enter voice ID (VOXTAP_VOICE)\tStimmen-ID eingeben (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\t{0} Stimmen synchronisiert — oben auf Stimme klicken
No voice list exposed by this command. Type an optional voice ID above.\tDieser Befehl stellt keine Stimmliste bereit. Optional oben ID eingeben.
Voice sync timed out\tZeitüberschreitung beim Synchronisieren der Stimmen
"""

    private static let tsvPt = """
Follow System\tSeguir o sistema
Female\tFeminina
Male\tMasculina
Neutral\tNeutra
Discovered\tDetectadas
Discovered Voices\tVozes detectadas
‹ Back\t‹ Voltar
Test\tTestar
Stop\tParar
Grant\tPermitir
Voice Engines\tMotores de voz
macOS System Voice (Offline)\tVoz do sistema macOS (Offline)
Add Voice Engine\tAdicionar motor de voz
Trigger Key\tTecla
Configure trigger key\tConfigurar tecla
Reading Speed\tVelocidade
More Settings\tMais ajustes
Quit VoxTap\tSair do VoxTap
Get Key↗\tChave↗
Type\tTipo
URL\tURL
Model\tModelo
Voice\tVoz
Voice ID\tID Voz
Language\tIdioma
Version\tVersão
Region\tRegião
Command\tComando
Optional for localhost\tOpcional para localhost
Pick via ▾ or type model ID\tEscolha em ▾ ou digite o ID
Pick via ▾ or type voice ID\tEscolha em ▾ ou digite o ID
Localhost\tLocalhost
↻ Probe\t↻ Detectar
Probing…\tBuscando…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tVozes OpenAI / SiliconFlow / Kokoro integradas. Clique em "↻ Detectar" ou cole qualquer ID.
auto (detect)\tauto (detectar)
auto (Auto-detect · Recommended)\tauto (Automático · Recomendado)
zh (Chinese)\tzh (Chinês)
Speech Language\tIdioma de voz
✎ Custom Voice ID\t✎ ID de voz personalizado
Choose Voice\tEscolher voz
✎ Enter Custom / Cloned Voice ID…\t✎ Digitar ID personalizado…
Enter xAI custom voice ID\tDigite o ID de voz xAI
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\tStreaming oficial xAI /v1/tts (PCM 24kHz). Inclui Eve, Ara, Rex, Sal e Leo.
Paste Volcengine API key\tCole a chave API Volcengine
✎ Custom / Cloned Voice ID\t✎ ID personalizado / clonado
Enter cloned S_xxx or voice ID\tDigite ID clonado S_xxx
Paste MiniMax API key\tCole a chave API MiniMax
Enter cloned or system voice ID\tDigite o ID de voz
✎ Custom Voice Name\t✎ Nome de voz personalizado
✎ Enter Custom Voice Name…\t✎ Digitar nome de voz…
e.g. Kore / Puck\tex. Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tChave grátis no Google AI Studio. Inclui todas as 30 vozes oficiais Gemini.
e.g. python3 ~/tts.py\tex. python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tLê UTF-8 do stdin e transmite PCM/WAV mono 24kHz 16-bit para stdout.
Fill Local Demo Command\tPreencher exemplo local
Delete\tExcluir
Save\tSalvar
Modifier Key\tTecla modificadora
Key Side\tLado da tecla
Either Side\tAmbos os lados
Left Only\tApenas esquerda
Right Only\tApenas direita
Reading\tLeitura
Read text in brackets (skip [1])\tLer parênteses (pula [1])
Skip URLs automatically\tPular links URL
System\tSistema
Launch at Login\tAbrir ao iniciar sessão
Accessibility\tAcessibilidade
Granted\tPermitido
Settings…\tAjustes…
Debug Log\tRegistro
Open Log…\tAbrir log…
Edit\tEditar
Undo\tDesfazer
Cut\tCortar
Copy\tCopiar
Paste\tColar
Select All\tSelecionar tudo
Speech failed: \tFalha na leitura: 
OpenAI-Compatible (Cloud / Local)\tCompatível OpenAI (Nuvem / Local)
Custom Local Command Pipe\tComando local personalizado
OpenAI Voice\tVoz OpenAI
Grok Voice\tVoz Grok
MiniMax Voice\tVoz MiniMax
Gemini Voice\tVoz Gemini
Custom\tPersonalizado
Recommended Voices\tVozes recomendadas
Recommended Models\tModelos recomendados
Accessibility permission required (toggle off & on if already enabled)\tPermissão de Acessibilidade necessária
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tO VoxTap está pronto para usar (o texto entre parênteses também é lido naturalmente)[1]. Aproveite!
{0} (optional)\t{0} (opcional)
{0} (Either {1})\t{0} (Ambas {1})
Left {0} ({1})\tEsq. {0} ({1})
Right {0} ({1})\tDir. {0} ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\tAtual: {0}. Selecione texto, toque uma vez para ler e outra para parar.
Edit or delete "{0}"\tEditar ou excluir "{0}"
Choose {0}\tEscolher {0}
Found {0} voices and {1} models — click ▾ to pick\t{0} vozes e {1} modelos encontrados — clique em ▾
Discovered Voices ({0})\tVozes detectadas ({0})
All Voice Categories ({0} total)\tTodas as categorias ({0})
Discovered Models ({0})\tModelos detectados ({0})
Trigger Mode\tModo de ativação
Single Tap\t1 toque
Double Tap\t2 toques
Shortcut\tAtalho
Custom Shortcut\tAtalho personalizado
Record…\tGravar…
Press keys…\tPressione…
Cancel\tCancelar
Terminal & Clipboard\tTerminal e área de transf.
Fresh copy relay (⌘C → tap in 8s)\tLer cópia recente (⌘C → 8s)
Clipboard Key\tÁrea transf.
Off\tDeslig.
Clear\tLimpar
About\tSobre
Check Update\tAtualizar
Checking…\tVerif.…
Up to Date ✓\tAtualizado ✓
Retry\tTentar
Links\tLinks
Website↗\tSite↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× Esq. {0} ({1})
2× Right {0} ({1})\t2× Dir. {0} ({1})
Get v{0}↗\tBaixar v{0}↗
Conflicts with standard shortcut {0}\tConflito com atalho padrão {0}
{0} is used by macOS System Settings\t{0} já está em uso pelo macOS
{0} is used by another app\t{0} já está em uso por outro app
Must include ⌃, ⌥, or ⌘ (or F1–F19)\tInclua ⌃, ⌥ ou ⌘ (ou F1–F19)
Already used by VoxTap's other shortcut\tJá usado por outro atalho do VoxTap
Double-tap {0} to read selected text; double-tap again to stop.\tToque duas vezes em {0} para ler ou parar.
Press {0} to read selected text; press again to stop.\tPressione {0} para ler ou parar.
Set Shortcut\tDefinir atalho
Click & press single key or shortcut…\tClique e pressione uma tecla ou atalho…
Listening… press key or combo (Esc to cancel)\tOuvindo… pressione tecla (Esc cancela)
Optional shortcut…\tClique para definir (opcional)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\tTeclas simples afetam a digitação: use ⌃/⌥/⇧/⌘, F1–F19 ou um atalho
Custom\tPersonalizado
Select text, then press {0} to read aloud.\tSelecione texto e pressione {0} para ouvir.
Select text first (or press ⌘C), then press {0} to read.\tSelecione um texto primeiro (ou ⌘C) e pressione {0}
Audio output device unavailable\tNenhum dispositivo de saída de áudio disponível
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tEntrada segura ativa (senha/terminal). Pressione ⌘C primeiro e depois {0}.
Cloud endpoints require an API key (localhost can be blank)\tEndpoints na nuvem exigem API Key (localhost pode ficar vazio)
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tEndpoint Doubao 2.0 com todas as {0} vozes oficiais.
Doubao 3.0\tDoubao 3.0
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tEndpoint Doubao 3.0 com todas as {0} vozes oficiais e prosódia contextual.
Enter an endpoint URL before probing\tInforme a URL do endpoint antes de buscar
Google Gemini TTS\tGoogle Gemini TTS
Grok (xAI) TTS\tGrok (xAI) TTS
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tInclui todas as {0} vozes multilíngues oficiais MiniMax (PCM 24kHz).
MiniMax / Hailuo Speech\tMiniMax / Hailuo Speech
Please enter a command\tInforme um comando
Please enter a command in settings\tInforme um comando nas configurações
Please enter a model name\tInforme o nome do modelo
Please enter a valid endpoint URL\tInforme uma URL de endpoint válida
Please enter a voice name\tInforme o nome da voz
Please enter your Gemini API key\tInforme sua API Key do Gemini
Please enter your MiniMax API key\tInforme sua API Key do MiniMax
Please enter your Volcengine API Key\tInforme sua API Key do Volcengine
Please enter your xAI API key (xai-…)\tInforme sua API Key da xAI (xai-…)
Please pick a model and voice\tEscolha um modelo e uma voz
Please pick or enter a Grok voice ID\tEscolha ou digite um ID de voz Grok
Please pick or enter a Voice ID\tEscolha ou digite um ID de voz
Probing available models and voices…\tBuscando modelos e vozes disponíveis…
SiliconFlow\tSiliconFlow
That looks like a Voice ID, not an API Key\tIsso parece um ID de voz, não uma API Key
This endpoint does not expose a list API. Paste model & voice IDs above.\tEste endpoint não expõe lista. Cole os IDs de modelo e voz acima.
Volcengine · Doubao TTS\tVolcengine · Doubao TTS
Invalid endpoint URL\tURL de endpoint inválida
Invalid model name\tNome de modelo inválido
Invalid Doubao 3.0 voice ID\tID de voz Doubao 3.0 inválido
Invalid MiniMax endpoint URL\tURL do MiniMax inválida
Invalid or unauthorized Volcengine API key.\tAPI Key do Volcengine inválida ou sem permissão.
Volcengine API key authentication failed (401).\tFalha na autenticação do Volcengine (401).
Volcengine returned no audio\tVolcengine não retornou áudio
MiniMax returned no audio\tMiniMax não retornou áudio
Insufficient MiniMax balance or quota (1008).\tSaldo ou cota do MiniMax insuficiente (1008).
Gemini daily free quota reached (resets tomorrow).\tCota gratuita diária do Gemini atingida (reinicia amanhã).
Gemini error\tErro do Gemini
Gemini returned no audio\tGemini não retornou áudio
xAI rate limit or quota exceeded (429).\tLimite de requisições ou cota da xAI excedido (429).
xAI returned no audio data\txAI não retornou dados de áudio
Unknown error\tErro desconhecido
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (Natural · Recomendado)
tts-1 (Standard low-latency)\ttts-1 (Padrão baixa latência)
tts-1-hd (High definition)\ttts-1-hd (Alta definição)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (Recomendado)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI local)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (CosyVoice local)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (Relay OpenAI comum)
tts-1 (Universal compatible)\ttts-1 (Compatível universal)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (HD principal · Recomendado)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (Turbo principal · Rápido)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD Natural)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (Turbo baixa latência)
speech-02-hd (Classic HD)\tspeech-02-hd (HD clássico)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (Turbo clássico)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (Ultrarrápido · Recomendado)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (Principal expressivo)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (Cota gratuita reserva)
Optional (VOXTAP_VOICE)\tOpcional (passado em VOXTAP_VOICE)
↻ Sync Voices\t↻ Sincronizar vozes
Syncing…\tSincronizando…
Bridge Default\tVoz padrão
Enter voice ID (VOXTAP_VOICE)\tDigite o ID da voz (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\t{0} vozes sincronizadas — clique em Voz acima para escolher
No voice list exposed by this command. Type an optional voice ID above.\tEste comando não expõe lista de vozes. Digite um ID opcional acima.
Voice sync timed out\tTempo esgotado ao sincronizar vozes
"""

    private static let tsvRu = """
Follow System\tКак в системе
Female\tЖенский
Male\tМужской
Neutral\tНейтральный
Discovered\tНайдено
Discovered Voices\tНайденные голоса
‹ Back\t‹ Назад
Test\tТест
Stop\tСтоп
Grant\tРазрешить
Voice Engines\tГолосовые движки
macOS System Voice (Offline)\tСистемный голос macOS (Офлайн)
Add Voice Engine\tДобавить движок
Trigger Key\tКлавиша
Configure trigger key\tНастроить клавишу
Reading Speed\tСкорость
More Settings\tНастройки
Quit VoxTap\tВыйти из VoxTap
Get Key↗\tКлюч↗
Type\tТип
URL\tURL
Model\tМодель
Voice\tГолос
Voice ID\tID голоса
Language\tЯзык
Version\tВерсия
Region\tРегион
Command\tКоманда
Optional for localhost\tДля localhost не нужно
Pick via ▾ or type model ID\tВыберите ▾ или введите ID
Pick via ▾ or type voice ID\tВыберите ▾ или введите ID
Localhost\tLocalhost
↻ Probe\t↻ Поиск
Probing…\tПоиск…
Built-in OpenAI / SiliconFlow / Kokoro voices. Click "↻ Probe" to auto-discover endpoints, or paste any ID.\tВстроены голоса OpenAI / SiliconFlow / Kokoro. Нажмите «↻ Поиск» или вставьте ID.
auto (detect)\tauto (авто)
auto (Auto-detect · Recommended)\tauto (Авто · Рекомендуется)
zh (Chinese)\tzh (Китайский)
Speech Language\tЯзык речи
✎ Custom Voice ID\t✎ Свой ID голоса
Choose Voice\tВыбрать голос
✎ Enter Custom / Cloned Voice ID…\t✎ Ввести свой ID голоса…
Enter xAI custom voice ID\tВведите ID голоса xAI
Uses official xAI /v1/tts streaming (24kHz PCM). Built-in Eve / Ara / Rex / Sal / Leo plus custom voices.\tОфициальный поток xAI /v1/tts (PCM 24кГц). Встроены Eve, Ara, Rex, Sal и Leo.
Paste Volcengine API key\tВставьте ключ API Volcengine
✎ Custom / Cloned Voice ID\t✎ Свой / клонированный ID
Enter cloned S_xxx or voice ID\tВведите ID S_xxx или голос
Paste MiniMax API key\tВставьте ключ API MiniMax
Enter cloned or system voice ID\tВведите ID голоса
✎ Custom Voice Name\t✎ Свое имя голоса
✎ Enter Custom Voice Name…\t✎ Ввести имя голоса…
e.g. Kore / Puck\tнапр. Kore / Puck
Get a free key in Google AI Studio. Includes all 30 official Gemini voices.\tБесплатный ключ в Google AI Studio. Все 30 официальных голосов Gemini.
e.g. python3 ~/tts.py\tнапр. python3 ~/tts.py
Reads UTF-8 text from stdin and streams 24kHz 16-bit mono PCM or WAV to stdout.\tЧитает UTF-8 из stdin и выводит 24кГц 16-бит моно PCM/WAV в stdout.
Fill Local Demo Command\tЛокальный пример
Delete\tУдалить
Save\tСохр.
Modifier Key\tМодификатор
Key Side\tСторона клавиши
Either Side\tЛюбая сторона
Left Only\tТолько левая
Right Only\tТолько правая
Reading\tЧтение
Read text in brackets (skip [1])\tЧитать текст в скобках (без [1])
Skip URLs automatically\tПропускать ссылки URL
System\tСистема
Launch at Login\tЗапуск при входе
Accessibility\tУниверсальный доступ
Granted\tВыдано
Settings…\tОткрыть…
Debug Log\tЖурнал
Open Log…\tОткрыть…
Edit\tПравка
Undo\tОтменить
Cut\tВырезать
Copy\tСкопировать
Paste\tВставить
Select All\tВыбрать все
Speech failed: \tОшибка озвучки: 
OpenAI-Compatible (Cloud / Local)\tOpenAI-совместимый (Облако / Лок.)
Custom Local Command Pipe\tЛокальная команда
OpenAI Voice\tГолос OpenAI
Grok Voice\tГолос Grok
MiniMax Voice\tГолос MiniMax
Gemini Voice\tГолос Gemini
Custom\tСвой
Recommended Voices\tРекомендуемые голоса
Recommended Models\tРекомендуемые модели
Accessibility permission required (toggle off & on if already enabled)\tТребуется доступ в «Универсальный доступ»
VoxTap is ready to use (text inside brackets is read naturally too)[1]. Enjoy instant read-aloud!\tVoxTap готов к работе (текст в скобках тоже читается естественно)[1]. Приятного использования!
{0} (optional)\t{0} (необяз.)
{0} (Either {1})\t{0} (Любая {1})
Left {0} ({1})\tЛев. {0} ({1})
Right {0} ({1})\tПрав. {0} ({1})
Current: {0}. Select text, tap once to read, tap again to stop.\tТекущая: {0}. Выделите текст, нажмите раз для чтения, еще раз для паузы.
Edit or delete "{0}"\tИзменить или удалить «{0}»
Choose {0}\tВыбрать {0}
Found {0} voices and {1} models — click ▾ to pick\tНайдено голосов: {0}, моделей: {1} — нажмите ▾
Discovered Voices ({0})\tНайденные голоса ({0})
All Voice Categories ({0} total)\tВсе категории ({0})
Discovered Models ({0})\tНайденные модели ({0})
Trigger Mode\tРежим клавиши
Single Tap\t1 нажатие
Double Tap\t2 нажатия
Shortcut\tСочетание
Custom Shortcut\tСвоё сочетание
Record…\tЗапись…
Press keys…\tНажмите…
Cancel\tОтмена
Terminal & Clipboard\tТерминал и буфер обмена
Fresh copy relay (⌘C → tap in 8s)\tЧитать копию за 8с (⌘C → кл.)
Clipboard Key\tБуфер обмена
Off\tВыкл.
Clear\tСброс
About\tО программе
Check Update\tОбновить
Checking…\tПоиск…
Up to Date ✓\tАктуально ✓
Retry\tПовтор
Links\tСсылки
Website↗\tСайт↗
2× {0} ({1})\t2× {0} ({1})
2× Left {0} ({1})\t2× Лев. {0} ({1})
2× Right {0} ({1})\t2× Прав. {0} ({1})
Get v{0}↗\tСкачать v{0}↗
Conflicts with standard shortcut {0}\tКонфликт со стандартным {0}
{0} is used by macOS System Settings\t{0} занято системой macOS
{0} is used by another app\t{0} занято другим приложением
Must include ⌃, ⌥, or ⌘ (or F1–F19)\tНужны ⌃, ⌥ или ⌘ (либо F1–F19)
Already used by VoxTap's other shortcut\tУже занято другим сочетанием VoxTap
Double-tap {0} to read selected text; double-tap again to stop.\tДважды нажмите {0} для чтения или остановки.
Press {0} to read selected text; press again to stop.\tНажмите {0} для чтения или остановки.
Set Shortcut\tЗадать сочетание
Click & press single key or shortcut…\tКликните и нажмите клавишу или сочетание…
Listening… press key or combo (Esc to cancel)\tОжидание… нажмите клавишу (Esc — отмена)
Optional shortcut…\tКликните для задания (необяз.)
Plain keys affect typing — press ⌃/⌥/⇧/⌘, F1–F19, or a key combo\tОбычные клавиши мешают печати: используйте ⌃/⌥/⇧/⌘, F1–F19 или сочетание
Custom\tСвоё
Select text, then press {0} to read aloud.\tВыделите текст и нажмите {0}.
Select text first (or press ⌘C), then press {0} to read.\tСначала выделите текст (или ⌘C), затем нажмите {0}
Audio output device unavailable\tНет доступного устройства вывода звука
Secure Input is active (password/terminal). Press ⌘C first, then {0}.\tАктивен защищённый ввод (пароль/терминал). Сначала ⌘C, затем {0}.
Cloud endpoints require an API key (localhost can be blank)\tДля облачных серверов нужен API-ключ (для localhost не обязательно)
Doubao 2.0 endpoint with all {0} official male, female, and multilingual voices.\tЭндпоинт Doubao 2.0 со всеми {0} официальными голосами.
Doubao 3.0\tDoubao 3.0
Doubao 3.0 endpoint with all {0} official voices and context-aware prosody.\tЭндпоинт Doubao 3.0 со всеми {0} официальными голосами и контекстной просодией.
Enter an endpoint URL before probing\tВведите URL эндпоинта перед поиском
Google Gemini TTS\tGoogle Gemini TTS
Grok (xAI) TTS\tGrok (xAI) TTS
Includes all {0} official MiniMax multilingual voices (24kHz streaming PCM).\tВключает все {0} официальных голосов MiniMax (PCM 24 кГц).
MiniMax / Hailuo Speech\tMiniMax / Hailuo Speech
Please enter a command\tВведите команду
Please enter a command in settings\tВведите команду в настройках
Please enter a model name\tВведите название модели
Please enter a valid endpoint URL\tВведите корректный URL эндпоинта
Please enter a voice name\tВведите название голоса
Please enter your Gemini API key\tВведите API-ключ Gemini
Please enter your MiniMax API key\tВведите API-ключ MiniMax
Please enter your Volcengine API Key\tВведите API-ключ Volcengine
Please enter your xAI API key (xai-…)\tВведите API-ключ xAI (xai-…)
Please pick a model and voice\tВыберите модель и голос
Please pick or enter a Grok voice ID\tВыберите или введите ID голоса Grok
Please pick or enter a Voice ID\tВыберите или введите ID голоса
Probing available models and voices…\tПоиск доступных моделей и голосов…
SiliconFlow\tSiliconFlow
That looks like a Voice ID, not an API Key\tПохоже на ID голоса, а не на API-ключ
This endpoint does not expose a list API. Paste model & voice IDs above.\tЭндпоинт не отдаёт список. Вставьте ID модели и голоса выше.
Volcengine · Doubao TTS\tVolcengine · Doubao TTS
Invalid endpoint URL\tНеверный URL эндпоинта
Invalid model name\tНеверное название модели
Invalid Doubao 3.0 voice ID\tНеверный ID голоса Doubao 3.0
Invalid MiniMax endpoint URL\tНеверный URL MiniMax
Invalid or unauthorized Volcengine API key.\tНеверный или неавторизованный API-ключ Volcengine.
Volcengine API key authentication failed (401).\tОшибка авторизации Volcengine (401).
Volcengine returned no audio\tVolcengine не вернул аудио
MiniMax returned no audio\tMiniMax не вернул аудио
Insufficient MiniMax balance or quota (1008).\tНедостаточно средств или квоты MiniMax (1008).
Gemini daily free quota reached (resets tomorrow).\tДневная бесплатная квота Gemini исчерпана (обновится завтра).
Gemini error\tОшибка Gemini
Gemini returned no audio\tGemini не вернул аудио
xAI rate limit or quota exceeded (429).\tПревышен лимит запросов или квота xAI (429).
xAI returned no audio data\txAI не вернул аудиоданные
Unknown error\tНеизвестная ошибка
gpt-4o-mini-tts (Natural · Recommended)\tgpt-4o-mini-tts (Естественный · Рекомендуется)
tts-1 (Standard low-latency)\ttts-1 (Стандартный, низкая задержка)
tts-1-hd (High definition)\ttts-1-hd (Высокое качество)
FunAudioLLM/CosyVoice2-0.5B (Recommended)\tFunAudioLLM/CosyVoice2-0.5B (Рекомендуется)
kokoro (Kokoro-FastAPI local)\tkokoro (Kokoro-FastAPI локальный)
tts-1 (Edge-TTS / OpenedAI-Speech)\ttts-1 (Edge-TTS / OpenedAI-Speech)
cosyvoice (Local CosyVoice)\tcosyvoice (Локальный CosyVoice)
gpt-4o-mini-tts (Common OpenAI relay)\tgpt-4o-mini-tts (Общий OpenAI-релей)
tts-1 (Universal compatible)\ttts-1 (Универсальный)
tts-1-hd (OpenAI HD)\ttts-1-hd (OpenAI HD)
speech-2.8-hd (Flagship HD · Recommended)\tspeech-2.8-hd (Флагман HD · Рекомендуется)
speech-2.8-turbo (Flagship Turbo · Fast)\tspeech-2.8-turbo (Флагман Turbo · Быстрый)
speech-2.6-hd (HD Natural)\tspeech-2.6-hd (HD Естественный)
speech-2.6-turbo (Turbo Low-Latency)\tspeech-2.6-turbo (Turbo низкая задержка)
speech-02-hd (Classic HD)\tspeech-02-hd (Классический HD)
speech-02-turbo (Classic Turbo)\tspeech-02-turbo (Классический Turbo)
gemini-3.8-flash-lite-tts (Ultra-fast · Recommended)\tgemini-3.8-flash-lite-tts (Сверхбыстрый · Рекомендуется)
gemini-3.8-flash-tts (Expressive flagship)\tgemini-3.8-flash-tts (Выразительный флагман)
gemini-3.1-flash-tts-preview (Backup free pool)\tgemini-3.1-flash-tts-preview (Резервная бесплатная квота)
Optional (VOXTAP_VOICE)\tНеобязательно (передаётся в VOXTAP_VOICE)
↻ Sync Voices\t↻ Синхронизировать
Syncing…\tСинхронизация…
Bridge Default\tГолос по умолчанию
Enter voice ID (VOXTAP_VOICE)\tВведите ID голоса (VOXTAP_VOICE)
Synced {0} voices — click Voice above to pick\tСинхронизировано голосов: {0} — выберите голос выше
No voice list exposed by this command. Type an optional voice ID above.\tКоманда не отдаёт список голосов. Укажите ID выше при необходимости.
Voice sync timed out\tПревышено время синхронизации голосов
"""

    private static let categoryEN: [String: String] = [
        "Edge-TTS 兼容 · 中文": "Edge-TTS · Chinese",
        "Gemini 女声": "Gemini Female",
        "Gemini 男声": "Gemini Male",
        "Grok 均衡声": "Grok Balanced",
        "Grok 女声": "Grok Female",
        "Grok 男声": "Grok Male",
        "Kokoro · 中文女声": "Kokoro · Chinese Female",
        "Kokoro · 中文男声": "Kokoro · Chinese Male",
        "Kokoro · 英语音色": "Kokoro · English",
        "OpenAI 女声": "OpenAI Female",
        "OpenAI 男声与中性": "OpenAI Male & Neutral",
        "中文女声": "Chinese Female",
        "中文方言与趣味": "Chinese Dialects & Fun",
        "中文男声": "Chinese Male",
        "中文粤语 · 男女声": "Cantonese",
        "中文角色与情感 · 女声": "Chinese Roleplay · Female",
        "中文角色与情感 · 男声": "Chinese Roleplay · Male",
        "中文通用与有声 · 女声": "Chinese General & Audio · Female",
        "中文通用与有声 · 男声": "Chinese General & Audio · Male",
        "亚洲多语种 · 女声": "Asian Languages · Female",
        "亚洲多语种 · 男声": "Asian Languages · Male",
        "亚洲多语种 · 通用声": "Asian Languages · General",
        "普通话 · 女声": "Mandarin · Female",
        "普通话 · 男声": "Mandarin · Male",
        "普通话 · 童声与特色": "Mandarin · Kids & Character",
        "欧美多语种 · 女声": "European Languages · Female",
        "欧美多语种 · 男声": "European Languages · Male",
        "欧美多语种 · 通用声": "European Languages · General",
        "硅基流动 · 女声": "SiliconFlow · Female",
        "硅基流动 · 男声": "SiliconFlow · Male",
        "英语女声": "English Female",
        "英语男声": "English Male",
        "英语音色 · 女声": "English · Female",
        "英语音色 · 男声": "English · Male",
        "英语音色 · 男女声": "English · All",
        "客户端联动": "Client Sync",
        "豆包 · 推荐": "Doubao · Featured",
        "豆包 · 女声": "Doubao · Female",
        "豆包 · 男声": "Doubao · Male",
        "豆包 · 角色": "Doubao · Characters",
        "豆包 · 口音与方言": "Doubao · Accents & Dialects",
        "豆包 · 我的声音": "Doubao · My Voices",
    ]

    private static let tagEN: [String: String] = [
        "丝滑柔顺": "Silky",
        "乌克兰语": "Ukrainian",
        "低沉沙哑": "Gravelly",
        "低沉男声": "Deep Male",
        "俄语": "Russian",
        "博学沉着": "Knowledgeable",
        "印地语": "Hindi",
        "印尼语": "Indonesian",
        "友善亲切": "Friendly",
        "台湾女声": "Taiwan Female",
        "四川话": "Sichuanese",
        "土耳其语": "Turkish",
        "坚定干脆": "Firm",
        "墨西哥西语": "Mexican Spanish",
        "客服": "Support",
        "富有表现力": "Expressive",
        "巴西葡萄牙语": "Brazilian Portuguese",
        "希腊语": "Greek",
        "平和自然": "Calm",
        "平衡自然": "Balanced",
        "德语": "German",
        "意大利语": "Italian",
        "成熟知性": "Mature",
        "捷克语": "Czech",
        "播音男声": "Broadcast Male",
        "教学": "Tutorial",
        "教育": "Education",
        "新闻播音": "News",
        "日语": "Japanese",
        "明亮活力": "Bright",
        "明亮轻快": "Lively",
        "明快清澈": "Crisp",
        "普通话": "Mandarin",
        "有声阅读": "Audiobook",
        "松弛随性": "Casual",
        "柔和顺滑": "Soft",
        "欢快女声": "Cheerful Female",
        "欢快男声": "Cheerful Male",
        "沉稳女声": "Steady Female",
        "沉稳播音": "Steady News",
        "沉稳清晰": "Clear & Steady",
        "沉稳男声": "Steady Male",
        "沉静知性": "Thoughtful",
        "河南话": "Henan Dialect",
        "法语": "French",
        "波兰语": "Polish",
        "泰语": "Thai",
        "活力明亮": "Energetic",
        "活力男声": "Upbeat Male",
        "活泼女声": "Lively Female",
        "活泼昂扬": "Upbeat",
        "浑厚有力": "Resonant",
        "浑厚激情": "Excitable",
        "深沉浑厚": "Deep",
        "清亮坚定": "Confident",
        "清晰专业": "Professional",
        "清晰干练": "Crisp & Clear",
        "清朗少年": "Youthful",
        "清朗干净": "Clean",
        "清朗男声": "Clear Male",
        "清澈柔和": "Gentle",
        "清甜女声": "Sweet Female",
        "清脆直接": "Direct",
        "温婉轻盈": "Breezy",
        "温暖亲和": "Warm",
        "温暖对话": "Conversational",
        "温暖抒情": "Lyrical",
        "温柔女声": "Gentle Female",
        "温柔恬静": "Serene",
        "温润厚实": "Rich & Warm",
        "激情女声": "Expressive Female",
        "生动活泼": "Vibrant",
        "知性解说": "Informative",
        "磁性呼吸感": "Breathy",
        "磁性男声": "Warm Male",
        "稳重有力": "Authoritative",
        "粤语": "Cantonese",
        "罗马尼亚语": "Romanian",
        "美式英语": "US English",
        "美音": "US",
        "美音女声": "US Female",
        "美音男声": "US Male",
        "自然女声": "Natural Female",
        "自然清晰": "Natural",
        "芬兰语": "Finnish",
        "英式叙事": "British",
        "英式英语": "UK English",
        "英语": "English",
        "英音": "UK",
        "荷兰语": "Dutch",
        "菲律宾语": "Filipino",
        "葡萄牙语": "Portuguese",
        "西班牙语": "Spanish",
        "视频配音": "Voiceover",
        "角色扮演": "Roleplay",
        "解说男声": "Narrator Male",
        "越南语": "Vietnamese",
        "轻快女声": "Light Female",
        "轻柔温润": "Soft & Warm",
        "通用": "General",
        "长沙话": "Changsha Dialect",
        "阳光活力": "Sunny",
        "阿拉伯语": "Arabic",
        "阿拉伯语（埃及口音）": "Egyptian Arabic",
        "陪聊": "Companion",
        "随和日常": "Easygoing",
        "随和舒展": "Relaxed",
        "青春柔和": "Youthful & Soft",
        "韩语": "Korean",
        "顺滑均衡": "Smooth",
        "顺滑醇厚": "Mellow",
        "马来语": "Malay",
    ]
}

@inline(__always)
func L(_ en: String, _ zh: String) -> String {
    L10n.pick(en, zh)
}

@inline(__always)
func Lfmt(_ enTemplate: String, _ zhTemplate: String, _ args: [String]) -> String {
    L10n.format(enTemplate, zhTemplate, args)
}
