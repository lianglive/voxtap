# VoxTap

**Select any text → tap a modifier key → instant streaming read-aloud.**

A tiny (< 1 MB), zero-dependency, MIT-licensed native macOS menu-bar reader built in pure Swift + CoreAudio. Bring your own API key — including **xAI Grok TTS**, **OpenAI**, **Google Gemini**, **MiniMax**, **Volcengine Doubao**, local TTS servers, or macOS offline voices.

> [中文说明 ↓](#中文说明) · [Live Website](https://lianglive.com/voxtap/) · [Latest Release](https://github.com/lianglive/voxtap/releases/latest)

---

## Highlights

- **Zero friction**: Highlight text in any app, tap your trigger modifier key once (default: `Control`, configurable to `Control` / `Option` / `Shift` / `Command`, left / right / both), and hear it stream immediately. Tap again to stop.
- **Native & ultra-light**: Pure Swift + CoreAudio `AudioQueue` (TimePitch). Zero Electron, zero third-party dependencies, **< 1 MB** universal binary (`Apple Silicon` + `Intel`).
- **Real-time speed control**: Smooth `1.00× – 2.00×` playback rate (`0.01` step) with pitch preservation — adjust mid-sentence without restarting.
- **6-in-1 Streaming Engine Hub**:
  - **Grok (xAI) TTS** — Official `POST https://api.x.ai/v1/tts` streaming 24kHz PCM, built-in voices (`Eve`, `Ara`, `Rex`, `Sal`, `Leo`), auto language detection (`auto` / `zh` / `en` / `ja` / `ko`), plus custom voice IDs.
  - **OpenAI-Compatible** — OpenAI (`gpt-4o-mini-tts`, `tts-1`), SiliconFlow, or local servers (`Kokoro` / `Edge-TTS` on `127.0.0.1`), with one-click **`↻ Probe`** auto-discovery (`/v1/audio/voices`, `/v1/models`).
  - **Google Gemini TTS** — Streaming `gemini-3.8-flash-lite-tts` / `gemini-3.8-flash-tts` over `/v1beta/interactions` (30 official voices, warm HTTP/2 pool & jitter cushion).
  - **Volcengine Doubao Speech** — Dedicated `3.0` (`doubao-seed-tts-3.0`, 69 voices) & `2.0` (`seed-tts-2.0`, 473 voices) protocols.
  - **MiniMax Speech** — `speech-2.8-hd` / `turbo` on both global (`minimax.io`) and CN (`minimaxi.com`) endpoints (327 official voices).
  - **Custom Local Command Pipe** — Pipe UTF-8 `stdin` → 24kHz 16-bit mono PCM/WAV `stdout` for any local model.
  - **macOS System Voices** — Free, offline, works out of the box with zero configuration.
- **Smart audio & clipboard hygiene**: Strips URLs and numeric citations `[1, 2]`, trims silence with 5ms anti-click fades, restores your exact clipboard (marked transient so clipboard managers stay clean), and bounds memory with 10-second prefetch backpressure.

## Download & Install (macOS 13+)

1. Download **`VoxTap-macOS-v1.0.1.zip`** from [GitHub Releases](https://github.com/lianglive/voxtap/releases/latest) (Universal binary: Apple Silicon & Intel).
2. Unzip and drag `VoxTap.app` into `/Applications`.
3. **First launch** (ad-hoc signed, not Apple-notarized yet): **Right-click → Open**, or run:
   ```bash
   xattr -dr com.apple.quarantine /Applications/VoxTap.app
   ```
4. Grant **Accessibility** permission in **System Settings → Privacy & Security → Accessibility** so VoxTap can detect your modifier key tap and read selected text.

## Build from Source

Requires macOS 13+ and Xcode Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/lianglive/voxtap.git
cd voxtap/macos
bash build.sh          # Builds universal VoxTap.app (arm64 + x86_64)
bash build.sh --install # Builds and installs to /Applications
```

Run the built-in self-test suite:

```bash
./VoxTap.app/Contents/MacOS/VoxTap --smoketest
```

## Privacy & Security

- **100% local config**: All API keys are stored strictly on your machine at `~/Library/Application Support/VoxTap/config.json` with `0600` permissions.
- **Direct-to-provider**: Selected text is sent directly from your Mac to the TTS provider you choose — never through any relay or telemetry server.

## Roadmap

- [x] **macOS v1.0** — CoreAudio streaming engine, 6-in-1 providers including **xAI Grok TTS** (`/v1/tts`), universal binary.
- [ ] **xAI Grok Voice Enhancements** — Real-time WebSocket streaming (`wss://api.x.ai/v1/tts`), automatic custom-voice sync (`GET /v1/tts/voices`), and inline expressive speech tags.
- [ ] **Bilingual App UI** — In-app English / Chinese language switch.
- [ ] **Windows Native App** — Lightweight native Windows port with full engine & UX parity.

---

## 中文说明

**选中文字 → 轻点修饰键 → 立刻流式朗读。**

极小（< 1 MB）、零第三方依赖、MIT 开源的 macOS 原生菜单栏朗读工具（Apple 芯片 / Intel 通用，要求 macOS 13+）。

### 核心特性
- **选中即读**：任意应用选中文字，轻点一次修饰键（默认 `Control`，可自定义左右键位）立刻流式朗读，再点一次立即停止。
- **6 合 1 语音引擎**：
  - **Grok (xAI) 语音**：官方 `/v1/tts` 流式 24kHz PCM，内置 `Eve / Ara / Rex / Sal / Leo` 音色，自动识别中英多语，支持自定义音色 ID。
  - **OpenAI 兼容接口**：OpenAI、硅基流动、本机 `127.0.0.1`（Kokoro / Edge-TTS），支持「↻ 探测」自动拉取音色与模型。
  - **Google Gemini 语音**：支持 `gemini-3.8-flash-lite-tts` 流式朗读，内置 30 款官方男女声。
  - **火山引擎 · 豆包语音**：独立支持 3.0（69 款音色）与 2.0（473 款音色）。
  - **海螺语音 MiniMax**：支持国内站与国际站，内置 327 款官方音色。
  - **自定义本地命令管道** & **macOS 系统语音（免费离线）**。
- **实时变速**：`1.00× – 2.00×` 0.01 步进实时变速不跑调。
- **隐私安全**：API Key 仅保存于本机 `~/Library/Application Support/VoxTap/config.json`（权限 `0600`），不经过任何第三方中转。

### 安装步骤
1. 前往 [Releases](https://github.com/lianglive/voxtap/releases/latest) 下载 `VoxTap-macOS-v1.0.1.zip`，解压后把 `VoxTap.app` 拖入「应用程序」。
2. 因未做苹果公证，首次打开请 **右键 → 打开**，或在终端执行：
   `xattr -dr com.apple.quarantine /Applications/VoxTap.app`
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中勾选 VoxTap。

---

## License

MIT © [LIANG LIVE](https://lianglive.com)
