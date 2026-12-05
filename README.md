# VoxTap

**选中文字 → 轻点一下修饰键 → 立刻流式朗读。**
**Select text → tap a modifier key → instant streaming read-aloud.**

极小（< 1 MB）、零第三方依赖、MIT 开源的 macOS 菜单栏朗读工具。Windows 版即将推出。
A tiny (< 1 MB), zero-dependency, MIT-licensed macOS menu-bar reader. Windows version coming soon.

## 下载 / Download

👉 https://github.com/lianglive/voxtap/releases/latest

要求 macOS 13+（Apple 芯片 / Intel 通用）。Requires macOS 13+ (universal binary).

## 安装 / Install

1. 解压 `VoxTap-macOS-*.zip`，把 `VoxTap.app` 拖进「应用程序」。
2. 因为未做苹果公证，首次打开请 **右键 → 打开**，或执行：
   `xattr -dr com.apple.quarantine /Applications/VoxTap.app`
3. 到「系统设置 → 隐私与安全性 → 辅助功能」给 VoxTap 授权。

English: unzip, drag to Applications, right-click → Open on first launch (not notarized), then grant Accessibility permission.

## 特性 / Features

- 1.00×–2.00× 实时变速（保持音调）/ real-time pitch-preserving speed control
- 5 合 1 引擎 / 5-in-1 engine hub：
  - macOS 系统语音（免费离线）/ system voices (free, offline)
  - OpenAI 兼容接口：OpenAI、硅基流动、本机服务，支持 `↻ 探测` 自动发现音色 / OpenAI-compatible (OpenAI, SiliconFlow, local) with voice auto-discovery
  - 火山引擎 · 豆包语音 3.0 与 2.0（全部官方音色）/ Volcengine Doubao Speech 3.0 & 2.0
  - 海螺语音 MiniMax（国内站 / 国际站）/ MiniMax (CN / global)
  - Google Gemini 语音 / Google Gemini TTS
  - 自定义本地命令（stdin 文本 → stdout 24kHz PCM/WAV）/ custom local command pipe

## 从源码构建 / Build from source

```bash
cd macos && bash build.sh   # 需要 Xcode Command Line Tools
```

## 隐私 / Privacy

API Key 只保存在本机 `~/Library/Application Support/VoxTap/config.json`（权限 0600），文字仅发送到你自己配置的语音服务。
API keys stay on your machine only; text is sent only to the TTS service you configure.

## Roadmap

- [x] macOS v1.0
- [ ] Windows

## License

MIT © [LIANG LIVE](https://lianglive.com)
