#!/usr/bin/env bash
# 从本地 wheelhouse 安装推理依赖，全程不访问软件源。
#
# 用法：
#   python3.11 -m venv .venv
#   AEKOU_WHEELHOUSE=/path/to/wheelhouse ./install-local.sh
#
# wheelhouse 必须包含下列锁定版本及其全部传递依赖。运行时安装请优先在
# App 设置页选择包含 runtime/、engine/、models/ 的离线包。

set -euo pipefail

PIP="${PIP:-.venv/bin/pip}"
WHEELHOUSE="${AEKOU_WHEELHOUSE:-$PWD/wheelhouse}"

if [ ! -x "$PIP" ]; then
  echo "[install-local] pip not found at $PIP" >&2
  exit 1
fi
if [ ! -d "$WHEELHOUSE" ]; then
  echo "[install-local] offline wheelhouse not found: $WHEELHOUSE" >&2
  echo "Set AEKOU_WHEELHOUSE to a local directory containing all wheels." >&2
  exit 1
fi

export PIP_NO_INDEX=1
export PIP_FIND_LINKS="$WHEELHOUSE"

$PIP install \
  torch==2.4.0 torchaudio==2.4.0 torchvision==0.19.0 \
  transformers==4.46.3 'huggingface-hub>=0.28.1' accelerate \
  librosa==0.10.2 scipy==1.13.1 numpy==1.26.4 \
  soundfile==0.12.1 pydub==0.25.1 einops==0.8.0 munch==4.0.0 \
  hydra-core==1.3.2 pyyaml descript-audio-codec==1.0.0 \
  'fastapi>=0.110.0' 'httpx>=0.27.0' 'python-multipart>=0.0.9'

$PIP install 'onnxruntime>=1.18.0' 'protobuf>=3.20,<5'
$PIP install 'audio-separator>=0.19.0'
$PIP install 'numpy==1.26.4'

echo "[install-local] offline installation complete"
