#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dev_pid_file="$ROOT/.local/dev.pids"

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
    pids+=("$child")
  done
}

if [[ ! -f "$dev_pid_file" ]]; then
  printf '未发现 start-dev.sh 的进程记录。\n'
  exit 0
fi

pids=()
while IFS='=' read -r _ pid; do
  [[ "$pid" =~ ^[0-9]+$ ]] || continue
  kill -0 "$pid" 2>/dev/null || continue
  process_belongs_to_root "$pid" || continue
  collect_descendants "$pid"
  pids+=("$pid")
done < "$dev_pid_file"

if ((${#pids[@]} == 0)); then
  rm -f "$dev_pid_file"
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
