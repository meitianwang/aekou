# Aekou Core

Local inference engine for zero-shot singing/voice conversion, stem separation, and audio extraction. See the root [README.md](../README.md) ([简体中文](../README.zh-CN.md)) for the full architecture overview.

## In-Process Execution

`embedded_engine.py` exposes conversion, separation, mixing, and extraction entry points directly to the Flutter desktop client via Dart FFI (`libpython`) on a dedicated background isolate—no `uvicorn` process or localhost HTTP port is opened by the desktop app.

## Release & Packaging Tools

- `build-env.sh` / `build-env.ps1`: Builds a self-contained portable Python runtime archive (`python-build-standalone` + PyTorch + `audio-separator` + standalone static `ffmpeg`/`ffprobe`) for macOS `arm64` or Windows `x64`.
- `gen_manifest.py`: Generates `manifest.json` (schema `2.0`) with file sizes and SHA-256 digests across `convert`, `separate`, `engine`, and `env` categories.
- `publish_release.py`: Idempotently uploads model weights, runtime archives, and `manifest.json` to Cloudflare R2.
- `install-local.sh` & `verify_models.py`: Local developer helpers for virtualenv setup and model integrity verification.
