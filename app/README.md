# Aekou App (`aekou_app`)

Offline-first Flutter client for Aekou. See the root [README.md](../README.md) ([简体中文](../README.zh-CN.md)) for full setup and architecture details.

## Development

```bash
# Bundle ../core into assets/engine/engine.tar.gz before running or building
./scripts/pack-engine.sh
flutter pub get
flutter run -d macos
```

On first launch, the app automatically extracts the bundled inference engine source and downloads the portable Python runtime and model weights over resumable HTTP `Range` requests with SHA-256 verification (or lets you import a local `manifest.json` offline package from **Settings → Local AI Engine**).

## Packaging & Checks

```bash
# Build a signed macOS DMG (app/build/Aekou-<version>-macos.dmg)
./build-dmg.sh

# Static analysis & unit tests
flutter analyze
flutter test
```
