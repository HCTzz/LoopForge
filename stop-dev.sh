#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dev_pid_file="$ROOT/.local/dev.pids"

# hehaifeng 2026-12-02: 读取端口配置时去掉 CR，兼容 Windows 编辑过的 .env。
read_env_value() {
  local key="$1" line value
  [[ -f "$ROOT/.env" ]] || return 0
  line="$(grep -m1 "^${key}=" "$ROOT/.env" || true)"
  value="${line#*=}"
  value="${value%$'\r'}"
  if [[ "$value" == \'*\' || "$value" == \"*\" ]]; then
    value="${value:1:${#value}-2}"
  fi
  printf '%s' "$value"
}

http_port="${AGENTFLOW_HTTP_PORT:-$(read_env_value AGENTFLOW_HTTP_PORT)}"
http_port="${http_port:-8090}"
chat_port=18769
pids=()
foreign_pids=()

# hehaifeng 2026-12-02: PID 去重并清理 CR/空白，防止 CRLF 导致数字校验失败。
add_pid() {
  local pid="$1" existing
  pid="${pid//$'\r'/}"
  pid="${pid//[[:space:]]/}"
  [[ "$pid" =~ ^[0-9]+$ ]] || return 0
  kill -0 "$pid" 2>/dev/null || return 0
  for existing in "${pids[@]:-}"; do
    [[ "$existing" == "$pid" ]] && return 0
  done
  pids+=("$pid")
}

# hehaifeng 2026-12-02: 读取进程工作目录，避免清理已复用的无关 PID。
process_cwd() {
  local pid="$1"
  if [[ -e "/proc/${pid}/cwd" ]]; then
    readlink "/proc/${pid}/cwd" 2>/dev/null
    return
  fi
  lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1
}

# hehaifeng 2026-12-02: 校验 PID 仍属于当前仓库启动的开发进程。
process_belongs_to_root() {
  local pid="$1" cwd command
  cwd="$(process_cwd "$pid")"
  [[ "$cwd" == "$ROOT" || "$cwd" == "$ROOT/chatbot" ]] || return 1
  command="$(ps -p "$pid" -o command= 2>/dev/null || true)"
  [[ "$command" == *agentflow* || "$command" == *npm* || "$command" == *node* ]]
}

# hehaifeng 2026-12-02: 递归收集子进程，确保 npm 和 Vite 等后代一并停止。
collect_descendants() {
  local parent="$1" child
  for child in $(pgrep -P "$parent" 2>/dev/null); do
    collect_descendants "$child"
    add_pid "$child"
  done
}

# hehaifeng 2026-12-02: 收集属于当前仓库的 PID，并在停止前包含全部后代进程。
add_project_pid() {
  local pid="$1"
  process_belongs_to_root "$pid" || return 0
  collect_descendants "$pid"
  add_pid "$pid"
}

# PID 文件是首选来源；端口监听用于兜底清理 PID 文件丢失或 Ctrl+C 留下的孤儿进程。
if [[ -f "$dev_pid_file" ]]; then
  while IFS='=' read -r _ pid; do
    add_project_pid "$pid"
  done < <(tr -d '\r' < "$dev_pid_file")
fi

for port in "$http_port" "$chat_port"; do
  while read -r pid; do
    [[ -n "$pid" ]] || continue
    if process_belongs_to_root "$pid"; then
      add_project_pid "$pid"
    else
      foreign_pids+=("$pid")
    fi
  done < <(lsof -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true)
done

if ((${#pids[@]} == 0)); then
  rm -f "$dev_pid_file"
  if ((${#foreign_pids[@]})); then
    printf '端口 %s 或 %s 被其他进程占用：%s\n' "$http_port" "$chat_port" "${foreign_pids[*]}" >&2
    exit 1
  fi
  printf '开发进程未运行，已清理过期记录。\n'
  exit 0
fi

kill "${pids[@]}" 2>/dev/null || true
for _ in {1..20}; do
  running=0
  for pid in "${pids[@]}"; do
    kill -0 "$pid" 2>/dev/null && running=1
  done
  ((running == 0)) && break
  sleep 0.5
done

for pid in "${pids[@]}"; do
  kill -0 "$pid" 2>/dev/null || continue
  kill -KILL "$pid" 2>/dev/null || true
done

rm -f "$dev_pid_file"
printf 'LoopForge 开发进程已停止。\n'
