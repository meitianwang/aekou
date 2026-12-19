#!/usr/bin/env bash
# Aekou 本地引擎环境快照构建 — 产出免 pip 的 portable env tarball。
#
# 把依赖安装从用户机器挪到构建机：下载 python-build-standalone →
# 按锁定版本安装 Python 依赖 → 内置独立静态 ffmpeg/ffprobe →
# 冒烟验证 embedded_engine → 打包 runtime 目录。
# 用户侧安装 = 下载 + sha256 校验 + 解压，零 pip、零编译器、零 Homebrew 依赖。
#
# 外网依赖源可通过环境变量替换（内网镜像/代理场景）：
#   AEKOU_PBS_BASE     python-build-standalone 下载根
#   AEKOU_FFMPEG_BASE  静态 ffmpeg 下载根
#   PIP_INDEX_URL      PyPI index（如 https://mirrors.aliyun.com/pypi/simple/）
#
# 用法:
#   ./build-env.sh --platform macos-arm64
#   ./build-env.sh --platform macos-arm64 --tag 20261219

set -euo pipefail

PY_VERSION="3.11.15"
PBS_TAG="20260414"
PBS_BASE="${AEKOU_PBS_BASE:-https://github.com/astral-sh/python-build-standalone/releases/download}"
FFMPEG_BASE="${AEKOU_FFMPEG_BASE:-https://github.com/zackees/ffmpeg_bins/raw/main/v8.0}"

pbs_archive() {
  case "$1" in
    macos-arm64) echo "cpython-${PY_VERSION}+${PBS_TAG}-aarch64-apple-darwin-install_only.tar.gz" ;;
    macos-x64)   echo "cpython-${PY_VERSION}+${PBS_TAG}-x86_64-apple-darwin-install_only.tar.gz" ;;
    *) echo "" ;;
  esac
}

pbs_sha256() {
  case "$1" in
    macos-arm64) echo "a57ffd435652092d16b30e783f9826c55e9c64b0f0a72cbae0a9f39e663137fb" ;;
    macos-x64)   echo "317055d80e553764feeaef432d833dd8385c14b83465a8b3fa7c2b7819cba681" ;;
    *) echo "" ;;
  esac
}

ffmpeg_zip_key() {
  case "$1" in
    macos-arm64) echo "darwin_arm64" ;;
    macos-x64)   echo "darwin" ;;
    *) echo "" ;;
  esac
}

ffmpeg_sha256() {
  case "$1" in
    macos-arm64) echo "b2da44a8169c4d09a97db996250690c3346f72e4795521d23d3dbb1e72421207" ;;
    *) echo "" ;;
  esac
}

PLATFORM=""
TAG="$(date +%Y%m%d)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --platform) PLATFORM="$2"; shift 2 ;;
    --tag)      TAG="$2"; shift 2 ;;
    -h|--help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$PLATFORM" ]]; then
  echo "Usage: $0 --platform <macos-arm64|macos-x64> [--tag YYYYMMDD]" >&2
  exit 2
fi

ARCHIVE="$(pbs_archive "$PLATFORM")"
EXPECT_SHA="$(pbs_sha256 "$PLATFORM")"
if [[ -z "$ARCHIVE" ]]; then
  echo "Unsupported platform: $PLATFORM (windows-x64 uses build-env.ps1)" >&2
  exit 2
fi

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$HERE/build/env/$PLATFORM"
RUNTIME="$WORK/runtime"
OUT_NAME="aekou-env-${PLATFORM}-${TAG}.tar.gz"

rm -rf "$WORK"
mkdir -p "$WORK"

# ── Step 1: 下载并校验 python-build-standalone ────────────────────────────
echo "[build-env] downloading $ARCHIVE"
curl -fL --retry 3 "$PBS_BASE/$PBS_TAG/$ARCHIVE" -o "$WORK/$ARCHIVE"
ACTUAL_SHA="$(shasum -a 256 "$WORK/$ARCHIVE" | awk '{print $1}')"
if [[ "$ACTUAL_SHA" != "$EXPECT_SHA" ]]; then
  echo "[build-env] sha256 mismatch: expected $EXPECT_SHA, got $ACTUAL_SHA" >&2
  exit 1
fi

tar -xzf "$WORK/$ARCHIVE" -C "$WORK"
mv "$WORK/python" "$RUNTIME"
rm -f "$WORK/$ARCHIVE" "$RUNTIME/lib/python3.11/EXTERNALLY-MANAGED"

ARCH_PREFIX=()
if [[ "$PLATFORM" == "macos-x64" && "$(uname -m)" == "arm64" ]]; then
  ARCH_PREFIX=(arch -x86_64)
fi

PY="$RUNTIME/bin/python3"
echo "[build-env] python: $("${ARCH_PREFIX[@]}" "$PY" --version)"

# ── Step 2: 按锁定兼容版本装依赖 ──────────────────────────────────────────
PIP=("${ARCH_PREFIX[@]}" "$PY" -m pip install --no-cache-dir --disable-pip-version-check)
if [[ -n "${PIP_INDEX_URL:-}" ]]; then
  PIP+=(--index-url "$PIP_INDEX_URL")
fi

echo "[build-env] pip step 1/3: main deps"
"${PIP[@]}" \
  torch==2.4.0 torchaudio==2.4.0 torchvision==0.19.0 \
  transformers==4.46.3 'huggingface-hub>=0.28.1' accelerate \
  librosa==0.10.2 scipy==1.13.1 numpy==1.26.4 \
  soundfile==0.12.1 pydub==0.25.1 einops==0.8.0 munch==4.0.0 \
  hydra-core==1.3.2 pyyaml descript-audio-codec==1.0.0 \
  'fastapi>=0.110.0' 'httpx>=0.27.0' 'python-multipart>=0.0.9'

echo "[build-env] pip step 2/3: onnxruntime + audio-separator (numpy 1.26 ABI compatible)"
"${PIP[@]}" \
  'onnxruntime>=1.18.0' 'protobuf>=3.20,<5' \
  'ml-dtypes<0.5' 'onnx<1.17' \
  'audio-separator>=0.19.0,<0.31.0'

echo "[build-env] pip step 3/3: pin torch & numpy"
"${PIP[@]}" 'torch==2.4.0' 'torchaudio==2.4.0' 'torchvision==0.19.0' 'numpy==1.26.4'

# ── Step 3: 内置独立静态 ffmpeg + ffprobe ─────────────────────────────────
FF_KEY="$(ffmpeg_zip_key "$PLATFORM")"
if [[ -n "$FF_KEY" ]]; then
  echo "[build-env] bundling standalone ffmpeg/ffprobe ($FF_KEY)"
  FF_ZIP="$WORK/${FF_KEY}.zip"
  curl -fL --retry 3 "$FFMPEG_BASE/${FF_KEY}.zip" -o "$FF_ZIP"
  FF_EXPECT="$(ffmpeg_sha256 "$PLATFORM")"
  if [[ -n "$FF_EXPECT" ]]; then
    FF_ACTUAL="$(shasum -a 256 "$FF_ZIP" | awk '{print $1}')"
    if [[ "$FF_ACTUAL" != "$FF_EXPECT" ]]; then
      echo "[build-env] ffmpeg sha256 mismatch: expected $FF_EXPECT, got $FF_ACTUAL" >&2
      exit 1
    fi
  fi
  unzip -q -o "$FF_ZIP" -d "$WORK/ff_tmp"
  cp -f "$WORK/ff_tmp/$FF_KEY/ffmpeg" "$RUNTIME/bin/ffmpeg"
  cp -f "$WORK/ff_tmp/$FF_KEY/ffprobe" "$RUNTIME/bin/ffprobe"
  chmod +x "$RUNTIME/bin/ffmpeg" "$RUNTIME/bin/ffprobe"
  codesign -f -s - "$RUNTIME/bin/ffmpeg" "$RUNTIME/bin/ffprobe" 2>/dev/null || true
  rm -rf "$FF_ZIP" "$WORK/ff_tmp"
fi

# ── Step 4: 冒烟验证（关键 import + WhisperModel + pydub/ffmpeg）──────────
echo "[build-env] smoke test imports"
env -i HOME="$HOME" PATH="$RUNTIME/bin:/usr/bin:/bin" "${ARCH_PREFIX[@]}" "$PY" - <<'EOF'
import torch, torchaudio, torchvision, transformers, librosa, scipy, numpy
import soundfile, pydub, einops, fastapi, httpx, onnxruntime, onnx, ml_dtypes
from audio_separator.separator import Separator
from transformers import AutoFeatureExtractor, WhisperModel
from fastapi.testclient import TestClient
from pydub.utils import which
print(f"torch {torch.__version__}, numpy {numpy.__version__}, "
      f"onnxruntime {onnxruntime.__version__}, ffmpeg {which('ffmpeg')}, ffprobe {which('ffprobe')}")
assert torch.__version__.startswith("2.4."), f"unexpected torch: {torch.__version__}"
assert numpy.__version__.startswith("1.26"), f"unexpected numpy: {numpy.__version__}"
assert which("ffmpeg") and which("ffprobe"), "standalone ffmpeg/ffprobe missing"
EOF

# ── Step 5: 清理无谓体积 ──────────────────────────────────────────────────
echo "[build-env] pruning caches"
find "$RUNTIME" -type d -name "__pycache__" -prune -exec rm -rf {} +
rm -rf "$RUNTIME/share" 2>/dev/null || true

# ── Step 6: 打包 + 产出 manifest 条目片段 ─────────────────────────────────
echo "[build-env] packing $OUT_NAME"
tar -czf "$WORK/$OUT_NAME" -C "$WORK" runtime

SIZE=$(stat -f%z "$WORK/$OUT_NAME" 2>/dev/null || stat -c%s "$WORK/$OUT_NAME")
SHA=$(shasum -a 256 "$WORK/$OUT_NAME" | awk '{print $1}')

cat > "$WORK/env-info.json" <<EOF
{
  "path": "env/$OUT_NAME",
  "size": $SIZE,
  "sha256": "$SHA",
  "category": "env",
  "optional": false,
  "platform": "$PLATFORM",
  "install_root": "aekou",
  "extract": true
}
EOF

echo "[build-env] done:"
echo "  tarball: $WORK/$OUT_NAME ($(echo "$SIZE" | awk '{printf "%.2f GB", $1/1e9}'))"
echo "  sha256:  $SHA"
echo "  info:    $WORK/env-info.json"
