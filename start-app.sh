#!/usr/bin/env bash
# Aekou Flutter macOS 开发版客户端一键启动脚本。
#
# 用法:
#   ./start-app.sh          # 智能重编译（仅当 dart/pubspec 比包内二进制新）+ 重启客户端
#   ./start-app.sh build    # 只编译 debug 包，不启动
#   ./start-app.sh open     # 不编译，直接重启现有包
#
# 说明:
#   - 自动补 PATH：flutter（$FLUTTER_ROOT 或 ~/flutter）、Homebrew（pod / ffmpeg），
#     并强制 UTF-8 locale（非交互 shell 下 pod 否则会误报未安装）；
#   - 启动前先停掉旧的 debug 实例，避免双开；
#   - 推理引擎嵌入 Flutter 进程，不再启动独立 core 端口。

set -u

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT/app"
APP_BUNDLE="$APP_DIR/build/macos/Build/Products/Debug/Aekou.app"
APP_BIN="$APP_BUNDLE/Contents/MacOS/Aekou"
APP_FW="$APP_BUNDLE/Contents/Frameworks/App.framework/Versions/A/App"

# ── 环境补齐 ────────────────────────────────────────────────
for brew_bin in /opt/homebrew/bin /usr/local/bin; do
  case ":$PATH:" in
    *":$brew_bin:"*) ;;
    *) [ -d "$brew_bin" ] && PATH="$brew_bin:$PATH" ;;
  esac
done
FLUTTER_ROOT="${FLUTTER_ROOT:-$HOME/flutter}"
if ! command -v flutter >/dev/null 2>&1; then
  [ -x "$FLUTTER_ROOT/bin/flutter" ] && PATH="$FLUTTER_ROOT/bin:$PATH"
fi
export PATH LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
# Flutter 的版本检查会执行 git fetch --tags；本机 SDK 远端是 SSH，
# VPN 下会长时间挂住。构建只需要本地 SDK，直接关掉版本检查。
export FLUTTER_SUPPRESS_ANALYTICS=true

if ! command -v flutter >/dev/null 2>&1; then
  echo "[app] ❌ 找不到 flutter，请设置 FLUTTER_ROOT 或把它加进 PATH" >&2
  exit 1
fi

# ── 动作 ────────────────────────────────────────────────────
need_build() {
  [ ! -x "$APP_BIN" ] && return 0
  [ -n "$(find "$APP_DIR/lib" "$APP_DIR/pubspec.yaml" "$ROOT/core" -newer "$APP_FW" \
      \( -name '*.dart' -o -name '*.py' -o -name 'pubspec.yaml' \) 2>/dev/null | head -1)" ] && return 0
  [ -n "$(find "$APP_DIR/macos/Runner" "$APP_DIR/macos/Flutter" -newer "$APP_FW" \
      \( -name '*.swift' -o -name '*.plist' -o -name '*.xcconfig' \
         -o -name 'project.pbxproj' \) 2>/dev/null | head -1)" ] && return 0
  return 1
}

do_build() {
  "$APP_DIR/scripts/pack-engine.sh"
  echo "[app] 编译 macOS debug 包 (flutter --no-version-check build macos --debug)..."
  (cd "$APP_DIR" && flutter --no-version-check build macos --debug 2>&1 \
    | grep --line-buffered -v -E 'unknown environment variable')
  if [ ! -x "$APP_BIN" ]; then
    echo "[app] ❌ 编译失败（产物不存在）" >&2
    exit 1
  fi
  echo "[app] ✅ 编译完成"
}

kill_old() {
  if pgrep -f "$APP_BIN" >/dev/null 2>&1; then
    pkill -f "$APP_BIN"
    sleep 1
    echo "[app] 已停止旧实例"
  fi
}

launch() {
  open "$APP_BUNDLE"
  local pid=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pid=$(pgrep -f "$APP_BIN" 2>/dev/null | head -1 || true)
    [ -n "$pid" ] && { echo "[app] ✅ 已启动 (pid $pid)"; return 0; }
    sleep 1
  done
  echo "[app] ❌ 10s 内未见到进程，请手动检查" >&2
  return 1
}

case "${1:-run}" in
  build)
    do_build
    ;;
  open)
    kill_old
    launch
    ;;
  run)
    if need_build; then
      do_build
    else
      echo "[app] 包已是最新，跳过编译"
    fi
    kill_old
    launch
    ;;
  *)
    echo "用法: ./start-app.sh [run|build|open]" >&2
    exit 1
    ;;
esac
