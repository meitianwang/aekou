#!/usr/bin/env bash
# 启动或停止 Aekou 静态 Web 门户的开发服务器。
# 推理引擎已嵌入 Flutter 进程，不再启动本地端口。

set -u

for brew_bin in /opt/homebrew/bin /usr/local/bin; do
  case ":$PATH:" in
    *":$brew_bin:"*) ;;
    *) [ -d "$brew_bin" ] && PATH="$brew_bin:$PATH" ;;
  esac
done

if ! command -v pnpm >/dev/null 2>&1; then
  _nvm_default="$(cat "$HOME/.nvm/alias/default" 2>/dev/null)"
  for _node_bin in "$HOME/.nvm/versions/node/v$_nvm_default/bin" "$HOME/.nvm/versions/node"/*/bin; do
    if [ -x "$_node_bin/pnpm" ]; then
      PATH="$_node_bin:$PATH"
      break
    fi
  done
  unset _nvm_default _node_bin
fi
export PATH

ROOT="$(cd "$(dirname "$0")" && pwd)"
RUN_DIR="$ROOT/.run"
LOG_DIR="$ROOT/.logs"
mkdir -p "$RUN_DIR" "$LOG_DIR"

WEB_PORT="${WEB_PORT:-3000}"
PID_FILE="$RUN_DIR/web.pid"
LOG_FILE="$LOG_DIR/web.log"

is_alive() { kill -0 "$1" 2>/dev/null; }

stop_web() {
  local pid orphans
  if [ -f "$PID_FILE" ]; then
    pid=$(cat "$PID_FILE")
    if is_alive "$pid"; then
      pkill -TERM -P "$pid" 2>/dev/null
      kill "$pid" 2>/dev/null
      for _ in 1 2 3 4 5 6 7 8; do is_alive "$pid" || break; sleep 0.4; done
      if is_alive "$pid"; then
        pkill -KILL -P "$pid" 2>/dev/null
        kill -9 "$pid" 2>/dev/null
      fi
    fi
    rm -f "$PID_FILE"
  fi
  orphans=$(lsof -ti tcp:"$WEB_PORT" 2>/dev/null || true)
  if [ -n "$orphans" ]; then
    echo "$orphans" | xargs kill 2>/dev/null
  fi
}

start_web() {
  stop_web
  cd "$ROOT/web"
  if [ ! -d node_modules ]; then
    pnpm install || return 1
  fi
  nohup pnpm dev >"$LOG_FILE" 2>&1 &
  echo $! >"$PID_FILE"
  echo "[web] 启动中：http://localhost:$WEB_PORT（日志：.logs/web.log）"
}

status_web() {
  local pid="-"
  [ -f "$PID_FILE" ] && pid=$(cat "$PID_FILE")
  if [ "$pid" != "-" ] && is_alive "$pid"; then
    echo "web: 运行中（pid $pid，端口 $WEB_PORT）"
  elif lsof -ti tcp:"$WEB_PORT" >/dev/null 2>&1; then
    echo "web: 端口 $WEB_PORT 被其他进程占用"
  else
    echo "web: 未运行"
  fi
}

case "${1:-web}" in
  web|all) start_web ;;
  stop) stop_web ;;
  status) status_web ;;
  logs) tail -f "$LOG_FILE" ;;
  *) echo "用法：./start.sh [web|stop|status|logs]"; exit 1 ;;
esac
