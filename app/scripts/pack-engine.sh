#!/usr/bin/env bash
# 把 ../core 推理引擎源码打包为 assets/engine/engine.tar.gz 并写入 engine.sha256，
# 使客户端安装包自带最新引擎源码，启动时按 sha256 自动同步到 Application Support/Aekou/engine。

set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CORE_DIR="$(cd "$APP_DIR/../core" && pwd)"
OUT_DIR="$APP_DIR/assets/engine"
TMP_STAGE="$(mktemp -d /tmp/aekou-engine-bundle.XXXXXX)"
trap 'rm -rf "$TMP_STAGE"' EXIT

mkdir -p "$OUT_DIR" "$TMP_STAGE/engine"

cp "$CORE_DIR/embedded_engine.py" "$CORE_DIR/endpoints.py" "$CORE_DIR/inference.py" "$TMP_STAGE/engine/"
rsync -a --exclude='__pycache__' --exclude='*.pyc' --exclude='*.pyo' --exclude='.DS_Store' \
  "$CORE_DIR/modules" "$CORE_DIR/configs" "$TMP_STAGE/engine/"

COPYFILE_DISABLE=1 tar -czf "$OUT_DIR/engine.tar.gz" -C "$TMP_STAGE/engine" .
SHA="$(shasum -a 256 "$OUT_DIR/engine.tar.gz" | awk '{print $1}')"
printf "%s\n" "$SHA" > "$OUT_DIR/engine.sha256"

echo "[pack-engine] bundled assets/engine/engine.tar.gz ($(du -h "$OUT_DIR/engine.tar.gz" | cut -f1 | tr -d ' ')) sha256=${SHA:0:12}..."
