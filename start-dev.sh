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
bind_addr="${bind_addr:-127.0.0.1}"

export PATH="${NODE22_BIN:-$HOME/.nvm/versions/node/v22.23.1/bin}:$PATH"
export AGENTFLOW_RUNNER_BINARY="$ROOT/.local/bin/agentflow-runner-{os}-{arch}"
export AGENTFLOW_GATE_MCP_BINARY="$ROOT/.local/bin/agentflow-gate-mcp-{os}-{arch}"
export LOOPFORGE_API="http://127.0.0.1:${http_port}"

mkdir -p .local/workspaces

pids=()
cleanup() {
  trap - EXIT INT TERM
  if ((${#pids[@]})); then
    kill "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

.local/bin/agentflow \
  -addr "${bind_addr}:${http_port}" \
  -workspaces "$ROOT/.local/workspaces" &
pids+=("$!")

npm --prefix chatbot run dev -- --host 127.0.0.1 &
pids+=("$!")

printf '主页面: %s/\n' "$LOOPFORGE_API"
printf '聊天前端: http://127.0.0.1:18769/chatbot/\n'
printf '停止: Ctrl+C\n'

while kill -0 "${pids[0]}" 2>/dev/null && kill -0 "${pids[1]}" 2>/dev/null; do
  sleep 1
done
