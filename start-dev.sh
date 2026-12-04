#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

[[ -f .env ]] || {
  echo "缺少 .env" >&2
  exit 1
}

read_env_value() {
  local key="$1" line value
  line="$(grep -m1 "^${key}=" .env || true)"
  value="${line#*=}"
  value="${value%$'\r'}"
  if [[ "$value" == \'*\' || "$value" == \"*\" ]]; then
    value="${value:1:${#value}-2}"
  fi
  printf '%s' "$value"
}

http_port="${AGENTFLOW_HTTP_PORT:-$(read_env_value AGENTFLOW_HTTP_PORT)}"
http_port="${http_port:-8090}"
bind_addr="${LOOPFORGE_BIND:-$(read_env_value LOOPFORGE_BIND)}"
bind_addr="${bind_addr:-0.0.0.0}"

export PATH="${NODE22_BIN:-$HOME/.nvm/versions/node/v22.23.1/bin}:$PATH"
export AGENTFLOW_RUNNER_BINARY="$ROOT/.local/bin/agentflow-runner-{os}-{arch}"
export AGENTFLOW_GATE_MCP_BINARY="$ROOT/.local/bin/agentflow-gate-mcp-{os}-{arch}"
export LOOPFORGE_API="http://127.0.0.1:${http_port}"

# hehaifeng 2026-12-02: web 资源会编译进 agentflow；启动前重建主服务，避免使用旧的内嵌前端。
mkdir -p .local/bin .local/workspaces
printf '构建 agentflow...\n'
GOCACHE="${GOCACHE:-/tmp/agentflow-gocache}" go build -o .local/bin/agentflow ./cmd/agentflow

dev_pid_file="$ROOT/.local/dev.pids"

pids=()
# hehaifeng 2026-12-02: 退出时复用 stop-dev 清理完整进程树，避免后代进程残留。
cleanup() {
  trap - EXIT INT TERM
  bash "$ROOT/stop-dev.sh" >/dev/null 2>&1 || true
  rm -f "$dev_pid_file"
}
trap cleanup EXIT INT TERM

# hehaifeng 2026-12-02: 启动前清理 PID 文件丢失或 Ctrl+C 后残留的旧进程。
bash "$ROOT/stop-dev.sh"

.local/bin/agentflow \
  -addr "${bind_addr}:${http_port}" \
  -workspaces "$ROOT/.local/workspaces" &
pids+=("$!")

npm --prefix chatbot run dev -- --host 127.0.0.1 &
pids+=("$!")

printf 'agentflow=%s\nchatbot=%s\n' "${pids[0]}" "${pids[1]}" > "$dev_pid_file"

printf '主页面: %s/\n' "$LOOPFORGE_API"
printf '聊天前端: http://127.0.0.1:18769/chatbot/\n'
printf '停止: Ctrl+C 或 ./stop-dev.sh\n'

while kill -0 "${pids[0]}" 2>/dev/null && kill -0 "${pids[1]}" 2>/dev/null; do
  sleep 1
done
