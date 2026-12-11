# VoxTap

**Select any text → tap once → instant streaming read-aloud. Tap again to stop.**

An ultra-light (< 1 MB), zero-dependency, MIT-licensed native desktop reader for **macOS** (pure Swift + CoreAudio) and **Windows** (pure Win32 C++ + WaveOut). Bring your own API key — including **xAI Grok TTS**, **OpenAI**, **Google Gemini 3.8**, **MiniMax Speech**, **Volcengine Doubao 3.0 / 2.0**, local TTS servers — or run completely offline with system voices.

> [中文说明 ↓](#中文说明) · [Official Website](https://lianglive.com/voxtap/) · [Latest Release (v1.2.0)](https://github.com/lianglive/voxtap/releases/latest)

---

## Highlights

- **macOS & Windows Native (< 1 MB)**: Zero Electron, zero third-party packages, zero telemetry.
  - **macOS (`macos/`)**: Pure Swift + CoreAudio `AudioQueue` TimePitch, universal binary (`Apple Silicon` + `Intel`), macOS 13+.
  - **Windows (`windows/`)**: Pure Win32 C++17 + `WinHTTP` + `WaveOut` with built-in WSOLA pitch-preserving time-stretcher, Per-Monitor V2 High-DPI scaling, full in-app engine & voice editor, unified shortcut recorder, update checker, portable single `VoxTap.exe` (`x64`), Windows 10/11.
- **Unified Trigger Key & Clipboard Relay**: Click one shortcut box to bind a single modifier tap (`Control` / `Option|Alt` / `Shift` / `Command|Win`, left / right / both), `F1–F19`, or any custom combo with built-in conflict detection. Includes 8-second `⌘C` / `Ctrl+C` fresh clipboard relay and optional Clipboard Shortcut for terminals and unselectable apps.
- **Studio Emerald UI & Live Speed Control**: Smooth `1.00× – 2.00×` playback (`0.01` precision) with pitch preservation — adjust mid-sentence without restarting. Dynamic auto-sizing popover/flyout and interactive speed slider.
- **10 Built-in UI Languages (`Follow System` default)**: English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français, Deutsch, Português, and Русский.
- **7-in-1 Voice Engine Hub**:
  - **Grok (xAI) TTS** — Official `POST https://api.x.ai/v1/tts` 24kHz PCM streaming (`Eve`, `Ara`, `Rex`, `Sal`, `Leo`, auto language detection, custom voice IDs).
  - **OpenAI-Compatible** — OpenAI (`gpt-4o-mini-tts`, `tts-1`), SiliconFlow, or localhost (`Kokoro` / `Edge-TTS` on `127.0.0.1`), with **`↻ Probe`** auto-discovery (`/v1/audio/voices`, `/v1/models`).
  - **Google Gemini TTS** — Streaming `gemini-3.8-flash-lite-tts` / `gemini-3.8-flash-tts` over `/v1beta/interactions` (30 official voices, warm HTTP/2 pool, sleep-aware zero-idle-traffic).
  - **Volcengine Doubao Speech** — Dedicated `3.0` (`doubao-seed-tts-3.0`, 69 voices) & `2.0` (`seed-tts-2.0`, 473 voices) streaming protocols.
  - **MiniMax Speech** — `speech-2.8-hd` / `turbo` on both Global (`minimax.io`) and CN (`minimaxi.com`) endpoints (327 official voices).
  - **Custom Local Command Pipe** — Pipe UTF-8 `stdin` → 24kHz 16-bit mono PCM/WAV `stdout` for any local model or CLI bridge. Supports automatic CLI voice discovery (`--list-voices` / `--sync-voices` JSON protocol with categorized dropdown & `↻ Sync Voices`) and passes the selected voice via `VOXTAP_VOICE` (`VOXTAP_SPEED`, `VOXTAP_CHUNK_INDEX`).
  - **Offline System Voices** — Free, zero-setup macOS `AVSpeechSynthesizer` (10-language auto-detect) and Windows `SAPI` voices.

## Download & Install

### macOS (13+, Apple Silicon & Intel)
1. Download **`VoxTap-macOS-v1.2.0.zip`** (`932 KB`) from [GitHub Releases](https://github.com/lianglive/voxtap/releases/latest).
2. Unzip and drag `VoxTap.app` into `/Applications`.
3. **First launch** (ad-hoc signed, not Apple-notarized yet): **Right-click → Open**, or run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/VoxTap.app
   ```
4. Grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility**.

### Windows (10 / 11, 64-bit)
1. Download **`VoxTap-Windows-v1.2.0.zip`** (`335 KB`) from [GitHub Releases](https://github.com/lianglive/voxtap/releases/latest).
2. Extract `VoxTap.exe` anywhere and double-click to run (single portable `.exe`, no installer required).
3. If SmartScreen prompts for an unsigned open-source binary, click **More info → Run anyway**.

## Build from Source

### macOS
Requires macOS 13+ and Xcode Command Line Tools (`xcode-select --install`):
```bash
git clone https://github.com/lianglive/voxtap.git
cd voxtap/macos
bash build.sh           # Builds universal VoxTap.app (arm64 + x86_64)
bash build.sh --install # Builds and installs to /Applications
./VoxTap.app/Contents/MacOS/VoxTap --smoketest
```

### Windows
Requires MinGW-w64 (`g++`), Zig (`zig c++`), or MSVC Build Tools (`cl.exe`):
```bat
cd voxtap\windows
build.bat
```
Cross-compile from macOS/Linux with Zig:
```bash
cd voxtap/windows
bash build_cross.sh
```

## Privacy & Security

- **100% local config**: All API keys stay strictly on your machine (`~/Library/Application Support/VoxTap/config.json` with `0600` permissions on macOS; `%APPDATA%\VoxTap\config.json` on Windows).
- **Direct-to-provider**: Selected text streams directly from your computer to the provider you choose — never through any relay or telemetry server.

## Roadmap

- [x] **v1.2** — Generic CLI voice discovery (`--list-voices` / `--sync-voices` / `VOXTAP_VOICE`) with categorized dropdowns on both platforms; full Windows parity (in-app profile & voice editor for all 6 engines, unified shortcut & clipboard key recorder, Per-Monitor V2 High-DPI scaling, in-app update checker, deadlock-free WaveOut reap queue, WinHTTP keep-alive, Gemini 429 fallback, non-destructive clipboard capture).
- [x] **v1.1** — Studio Emerald theme & icon, unified shortcut recorder with conflict guard, 10-language `Follow System` UI, interactive `0.01×` speed slider, Terminal & clipboard relay, native `< 1 MB` Windows port.
- [ ] **xAI Grok WebSocket Streaming** — Real-time bidirectional `wss://api.x.ai/v1/tts` and automatic custom-voice sync.

---

## 中文说明

**选中文字 → 轻点一下 → 立刻流式朗读，再点一下立即停止。**

极小（安装包均不到 1 MB）、零第三方依赖、MIT 开源的原生桌面划词朗读工具，同时支持 **macOS**（纯 Swift + CoreAudio，Apple 芯片 / Intel 通用）与 **Windows**（纯 Win32 C++ + WaveOut，单文件绿色版）。

### 核心特性
- **统一快捷键 + 终端接力**：顶部统一快捷键输入框，支持单击修饰键（默认 `Control`）、`F1–F19` 或组合快捷键，内置系统冲突检测；支持复制后 8 秒内按键直接朗读，解决终端与不可划词界面问题。
- **实时变速不跑调**：`1.00× – 2.00×` 0.01 精度实时变速，朗读中途拖动滑块即刻生效。
- **10 国语言跟随系统**：默认跟随系统语言，内置简/繁中文、英、日、韩、西、法、德、葡、俄 10 种界面语言。
- **7 合 1 语音引擎**：Grok (xAI)、OpenAI 兼容/硅基流动/本机 `127.0.0.1`（支持「↻ 探测」）、Google Gemini 3.8（30 款音色，429 自动降级）、火山引擎豆包 3.0 & 2.0（542 款音色）、海螺 MiniMax（327 款音色）、自定义本地命令管道（支持 `--list-voices` / `--sync-voices` 分类音色下拉选择与 `VOXTAP_VOICE` 透传）、以及免费离线系统语音。
- **双端一致体验（v1.2）**：Windows 版完整对齐应用内 6 引擎与音色编辑器、统一快捷键与剪贴簿快捷键录制、Per-Monitor V2 高分屏缩放、内置检查更新与无损剪贴簿恢复。
- **隐私安全**：所有密钥仅保存于本机配置文件，文字直连官方或本地接口，无中转、无追踪。

### 安装步骤
- **macOS**：前往 [Releases](https://github.com/lianglive/voxtap/releases/latest) 下载 `VoxTap-macOS-v1.2.0.zip`（`932 KB`），拖入「应用程序」；首次打开请 **右键 → 打开**（或执行 `xattr -dr com.apple.quarantine /Applications/VoxTap.app`），并在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 VoxTap。
- **Windows**：前往 [Releases](https://github.com/lianglive/voxtap/releases/latest) 下载 `VoxTap-Windows-v1.2.0.zip`（`335 KB`），解压出 `VoxTap.exe` 双击即可使用（绿色免安装）。

---

## License

MIT © [LIANG LIVE](https://lianglive.com)
