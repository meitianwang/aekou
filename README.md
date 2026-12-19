<div align="center">
  <img src="app/assets/images/logo.png" alt="Aekou Logo" width="96" />
  <h1>Aekou</h1>
  <p><strong>Local-first AI singing &amp; voice conversion studio for desktop</strong></p>
  <p>
    <a href="README.md">English</a> | <a href="README.zh-CN.md">简体中文</a>
  </p>
</div>

---

**Aekou** is a fully local, account-free desktop audio studio for zero-shot singing & voice conversion, vocal/instrumental stem separation, and multi-track mixing. All inference runs directly on your machine inside an embedded Python runtime—no sign-up, no cloud uploads, and no exposed local HTTP ports.

## Key Features

- **Zero-Shot Singing & Voice Conversion**: Powered by a 44.1 kHz Seed-VC pipeline (Diffusion Transformer + Flow Matching + Whisper + CAM++ + RMVPE + BigVGAN). Convert any song or vocal melody into a target voice from a short reference clip without per-speaker training, with fine-grained controls for pitch shift (semitones), speed, diffusion steps, and CFG rate.
- **Studio-Grade Stem Separation & Vocal Cleanup**: Built-in BS-RoFormer (high-quality) and UVR-MDX-NET (fast) separation presets, plus optional chained `UVR-DeNoise` and `UVR-De-Echo` post-processing to extract clean dry vocals from noisy recordings or video files.
- **100% Local & Privacy-First**: Every voice profile, target track template, conversion history entry, and mixed work stays on your local disk. Supports Apple Silicon (`mps`), NVIDIA GPUs (`cuda`), and CPU fallback.
- **In-Process Embedded Engine**: The Flutter desktop app loads `libpython` directly inside a dedicated background Dart isolate via FFI—zero background daemon processes and zero localhost port conflicts.
- **Lightweight App + Resumable Setup + Offline Package Fallback**:
  - The desktop installer (~50 MB) ships with the latest inference engine source bundled inside app assets.
  - On first launch, Aekou automatically downloads the portable Python runtime (including standalone `ffmpeg`/`ffprobe`) and model weights over HTTP `Range` resumable transfers with per-file SHA-256 verification.
  - For air-gapped machines, you can import a local offline package (`manifest.json`) directly from **Settings → Local AI Engine**.
- **Complete Audio Workflow**:
  - **Voice Library**: Record up to 30s in-app or import audio clips, organize with tags, and run one-click background vocal enhancement.
  - **Target Track Library**: Extract audio from local audio/video files and pre-separate vocal & instrumental stems once so you can audition multiple voices without re-separating.
  - **Tuning & Multi-Track Mixer**: Balance converted vocals against the original accompaniment with independent track faders, audition in an immersive player, and export finished works.
  - **Bilingual UI**: Full English and Simplified Chinese (`zh-CN`) localization.

## Repository Structure

| Directory | Description | Tech Stack |
| --- | --- | --- |
| [`app/`](app/) | Desktop & cross-platform client with FFI-embedded CPython bridge | Flutter, Riverpod, Dart FFI (macOS / Windows / iOS) |
| [`core/`](core/) | Local inference engine, model manifest generator, and portable runtime packager | Python, PyTorch, Seed-VC, audio-separator |
| [`web/`](web/) | Static product landing portal | Next.js (Static Export), React 19, Tailwind CSS 4 |

## System Requirements

- **macOS**: macOS 13.0+ on Apple Silicon (`arm64`, Metal `mps` acceleration)
- **Windows**: Windows 10/11 (`x64`, NVIDIA `cuda` recommended or CPU fallback)
- **Memory**: 16 GB RAM recommended (8 GB minimum)
- **Disk Space**: ~10 GB free space for the portable Python runtime and pretrained model weights

### Local Data Layout

All runtime assets and models are isolated inside the standard user application support directory:

- **macOS**: `~/Library/Application Support/Aekou/`
- **Windows**: `%APPDATA%\Aekou\`

```text
<Application Support>/Aekou/
├── engine/      # Bundled Python inference engine (auto-extracted & versioned by SHA-256)
├── runtime/     # Portable CPython + PyTorch + audio-separator + standalone ffmpeg/ffprobe
└── models/      # Pretrained weights (Seed-VC DiT, BigVGAN, Whisper, CAM++, RMVPE, BS-RoFormer, UVR5)
```

Exported and saved audio works are stored in `~/Documents/aekou_works/` alongside local metadata libraries.

## Getting Started (Development)

### Prerequisites

- **Flutter SDK** (stable channel, 3.24+) with desktop platform tooling enabled (Xcode on macOS; Visual Studio C++ workload on Windows)
- **Node.js 22+** and **pnpm 10+** (only needed if working on `web/`)

### 1. Run the Desktop App

On macOS, use the launcher script from the repository root (it packs `core/` into `app/assets/engine/engine.tar.gz`, builds the macOS app, and launches it):

```bash
./start-app.sh
```

Or run manually with Flutter:

```bash
cd app
./scripts/pack-engine.sh
flutter pub get
flutter run -d macos
```

On first launch, the setup modal will download and verify the portable runtime and model weights automatically, or let you import a local `manifest.json` offline bundle.

### 2. Build a Distributable macOS DMG

```bash
cd app
./build-dmg.sh
```

The packaged disk image is written to `app/build/Aekou-<version>-macos.dmg`. By default it applies an ad-hoc signature with `Release.entitlements`; set `AEKOU_SIGN_IDENTITY="Developer ID Application: ..."` to sign with an Apple Developer ID certificate.

### 3. Run Checks & Tests

```bash
# Flutter app static analysis & unit tests
cd app
flutter analyze
flutter test

# Core Python syntax & unit tests
cd ../core
python3 -m compileall -q .

# Static web portal checks
cd ../web
pnpm install
pnpm lint
pnpm typecheck
pnpm build
```

### 4. Self-Host or Build an Offline Runtime & Model Package

If you want to build an offline bundle for air-gapped distribution or host your own model mirror:

1. **Build the portable Python runtime archive**:
   - macOS (`arm64`): `cd core && ./build-env.sh`
   - Windows (`x64`): `cd core && powershell -ExecutionPolicy Bypass -File .\build-env.ps1`
2. **Generate `manifest.json`** (computes sizes and SHA-256 digests across models, engine files, and runtime archives):
   ```bash
   python3 core/gen_manifest.py \
     --model-dir "$HOME/Library/Application Support/Aekou/models" \
     --env-macos core/build/env-macos-arm64.tar.gz \
     --base-url https://your-cdn.example.com
   ```
3. **Import locally or publish to S3/Cloudflare R2**:
   - **Offline import**: Place `manifest.json`, the model files, and the `env/` archive in one folder, then select `manifest.json` in **Settings → Local AI Engine → Import Offline Package**.
   - **CDN publish**: Configure `R2_ACCOUNT_ID`, `R2_ACCESS_KEY`, `R2_SECRET_KEY`, and `R2_BUCKET`, then run `python3 core/publish_release.py`.

## Responsible Use

Aekou is built for creative music production, vocal prototyping, and personal audio experimentation. Only convert or clone voices for which you have explicit permission, and respect the copyright of original songs and performers.

## License & Acknowledgements

Aekou is licensed under the **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)**.

We gratefully acknowledge the upstream open-source research and libraries that make local singing voice conversion and stem separation possible, including [Seed-VC](https://github.com/Plachtaa/seed-vc), [NVIDIA BigVGAN](https://github.com/NVIDIA/BigVGAN), [python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator), [Ultimate Vocal Remover (UVR5)](https://github.com/Anjok07/ultimatevocalremovergui), [3D-Speaker (CAM++)](https://github.com/modelscope/3D-Speaker), [CosyVoice](https://github.com/FunAudioLLM/CosyVoice), [OpenVoice](https://github.com/myshell-ai/OpenVoice), and [OpenAI Whisper](https://github.com/openai/whisper). See **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)** for full license attributions.
