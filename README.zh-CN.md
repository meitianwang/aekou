<div align="center">
  <img src="app/assets/images/logo.png" alt="Aekou Logo" width="96" />
  <h1>Aekou</h1>
  <p><strong>纯本地离线的桌面 AI 歌声与音色转换工作台</strong></p>
  <p>
    <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a>
  </p>
</div>

---

**Aekou** 是一款运行在本地桌面端的 AI 歌声/音色转换、人声伴奏分离与多轨混音工作台。无需注册登录，不依赖任何云端推理接口，所有推理均在客户端进程内的嵌入式 Python 运行时中完成，音频与作品数据全程留在你自己的电脑上。

## 核心特性

- **零样本歌声与音色转换（Zero-Shot Singing & Voice Conversion）**：基于 44.1 kHz Seed-VC 推理管线（Diffusion Transformer + Flow Matching + Whisper + CAM++ + RMVPE + BigVGAN）。无需针对目标说话人训练模型，仅凭一段简短参考干声即可将任意歌曲旋律替换为目标音色，并支持半音升降调（Pitch Shift）、语速缩放、扩散步数与 CFG 强度调节。
- **录音棚级人声分离与降噪去混响**：内置 BS-RoFormer（高音质）与 UVR-MDX-NET（快速）两档人声/伴奏分离模型，并支持串联 `UVR-DeNoise` 降噪与 `UVR-De-Echo` 去混响/回声后处理，可直接从嘈杂录音或本地视频中提取干净人声。
- **100% 本地运行、隐私优先**：无需账号体系，音色库、目标曲库、转换历史与混音成品全部保存在本机磁盘；支持 Apple Silicon（Metal `mps` 加速）、NVIDIA 显卡（`cuda`）及 CPU 回退。
- **进程内嵌入式引擎架构**：Flutter 客户端在独立的后台 Dart Isolate 中通过 FFI 直接加载 `libpython` 执行推理，不启动独立守护进程，也不监听本地 HTTP 端口。
- **轻量安装包 + 断点续传初始化 + 离线包兜底**：
  - 安装包体积约 50 MB，已内置最新 Python 推理引擎源码。
  - 首次启动时自动从 CDN 断点续传（HTTP `Range`）下载便携 Python 运行时（含静态 `ffmpeg`/`ffprobe`）及模型权重，并逐文件校验 SHA-256，支持切入后台下载与断网重试。
  - 无外网环境可直接在 **设置 → 本地 AI 引擎 → 导入本地离线包** 中选择本地 `manifest.json` 一键完成离线部署或修复。
- **完整的桌面音乐工作流**：
  - **我的音色**：支持应用内麦克风直录（最长 30 秒）或导入音频文件、多标签分类管理，以及一键后台“音质提升”（自动剔除伴奏并降噪去回声）。
  - **目标曲库**：支持从本地音频或视频提取音轨，预先分离并缓存人声与伴奏模板，后续尝试不同音色翻唱时无需重复分离。
  - **调音台与多轨混音**：人声与伴奏独立推子实时平衡试听，内置沉浸式播放器，一键保存导出至本地作品库。
  - **中英双语界面**：完整支持简体中文与英文界面实时切换。

## 仓库结构

| 目录 | 说明 | 技术栈 |
| --- | --- | --- |
| [`app/`](app/) | 跨平台客户端与进程内 FFI CPython 桥接层 | Flutter, Riverpod, Dart FFI（macOS / Windows / iOS） |
| [`core/`](core/) | 本地 AI 推理引擎、模型清单生成与便携运行时打包工具 | Python, PyTorch, Seed-VC, audio-separator |
| [`web/`](web/) | 静态产品展示门户 | Next.js（静态导出）, React 19, Tailwind CSS 4 |

## 运行环境要求

- **macOS**：macOS 13.0 及以上，Apple Silicon 芯片（`arm64`，自动启用 Metal `mps` 加速）
- **Windows**：Windows 10/11（`x64`，推荐配备 NVIDIA 显卡开启 `cuda` 加速，亦支持 CPU 运行）
- **内存**：推荐 16 GB 及以上（最低 8 GB）
- **磁盘空间**：约需 10 GB 可用空间用于存放便携 Python 运行时与预训练模型权重

### 本地数据目录约定

运行时环境与模型统一存放在系统标准应用数据目录中，与安装包解耦（升级 App 无需重新下载模型）：

- **macOS**：`~/Library/Application Support/Aekou/`
- **Windows**：`%APPDATA%\Aekou\`

```text
<Application Support>/Aekou/
├── engine/      # 应用自动解包同步的内置推理引擎源码（按 SHA-256 自动校验更新）
├── runtime/     # 便携式 CPython + PyTorch + audio-separator + 独立静态 ffmpeg/ffprobe
└── models/      # 预训练权重（Seed-VC DiT、BigVGAN、Whisper、CAM++、RMVPE、BS-RoFormer、UVR5）
```

混音导出的音频作品默认保存在 `~/Documents/aekou_works/`。

## 本地开发与构建

### 前置工具

- **Flutter SDK**（Stable 通道，3.24+），并配置好桌面端编译环境（macOS 需安装 Xcode；Windows 需安装 Visual Studio C++ 桌面开发工作负载）
- **Node.js 22+** 与 **pnpm 10+**（仅在开发 `web/` 静态门户时需要）

### 1. 启动桌面客户端

在 macOS 上可直接运行根目录的一键启动脚本（自动把 `core/` 打包进 `app/assets/engine/engine.tar.gz`，编译并拉起应用）：

```bash
./start-app.sh
```

也可以手动使用 Flutter 命令运行：

```bash
cd app
./scripts/pack-engine.sh
flutter pub get
flutter run -d macos
```

首次启动时，应用会自动解包内置引擎并弹出初始化进度卡，拉取运行时与模型权重（也可切换为导入本地离线包）。

### 2. 打包 macOS 发行版 DMG

```bash
cd app
./build-dmg.sh
```

构建产物输出至 `app/build/Aekou-<版本号>-macos.dmg`。脚本默认携带 `Release.entitlements` 完成本地 ad-hoc 深度重签名；如需使用苹果开发者证书正式签名，可传入环境变量 `AEKOU_SIGN_IDENTITY="Developer ID Application: ..."`。

### 3. 代码检查与测试

```bash
# Flutter 静态分析与单元测试
cd app
flutter analyze
flutter test

# Python 引擎语法检查
cd ../core
python3 -m compileall -q .

# Web 静态门户检查与导出构建
cd ../web
pnpm install
pnpm lint
pnpm typecheck
pnpm build
```

### 4. 自建模型镜像或制作纯离线安装包

如果你希望在内网分发纯离线包，或将模型托管到自己的对象存储 / CDN：

1. **构建便携式 Python 运行时归档**：
   - macOS（`arm64`）：`cd core && ./build-env.sh`
   - Windows（`x64`）：`cd core && powershell -ExecutionPolicy Bypass -File .\build-env.ps1`
2. **生成 `manifest.json` 校验清单**（自动计算模型、引擎源码及运行时的字节大小与 SHA-256）：
   ```bash
   python3 core/gen_manifest.py \
     --model-dir "$HOME/Library/Application Support/Aekou/models" \
     --env-macos core/build/env-macos-arm64.tar.gz \
     --base-url https://your-cdn.example.com
   ```
3. **离线导入或上传至对象存储**：
   - **制作离线包**：将 `manifest.json`、模型文件夹及 `env/` 运行时压缩包放在同一目录下，在客户端 **设置 → 本地 AI 引擎 → 导入本地离线包** 中选中该 `manifest.json` 即可。
   - **发布至 Cloudflare R2**：配置环境变量 `R2_ACCOUNT_ID`、`R2_ACCESS_KEY`、`R2_SECRET_KEY`、`R2_BUCKET` 后执行 `python3 core/publish_release.py`。

## 合规使用声明

Aekou 旨在服务于音乐创作、唱腔 Demo 试听与个人音频技术研究。请仅对你拥有明确合法授权的人声音色和音乐曲目进行转换或混音，尊重原创音乐人与表演者的著作权及人格权。

## 开源协议与致谢

本项目基于 **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)** 协议开源。

感谢以下优秀开源项目与研究成果为本地歌声转换和人声分离提供的技术基石：[Seed-VC](https://github.com/Plachtaa/seed-vc)、[NVIDIA BigVGAN](https://github.com/NVIDIA/BigVGAN)、[python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator)、[Ultimate Vocal Remover (UVR5)](https://github.com/Anjok07/ultimatevocalremovergui)、[3D-Speaker (CAM++)](https://github.com/modelscope/3D-Speaker)、[CosyVoice](https://github.com/FunAudioLLM/CosyVoice)、[OpenVoice](https://github.com/myshell-ai/OpenVoice) 与 [OpenAI Whisper](https://github.com/openai/whisper)。各组件的详细版权与协议声明请参阅 **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)**。
