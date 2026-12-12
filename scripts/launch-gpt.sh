#!/bin/bash
# 双击图标时执行：切回 GPT → 重启 Codex 桌面 App
LOG="$HOME/.codex/launch.log"
{
  echo "===== $(date '+%Y-%m-%d %H:%M:%S') 启动 GPT 模式 ====="
  "$HOME/.codex/switch-model.sh" gpt
  echo "--- 重启 App ---"
  pkill -x ChatGPT 2>/dev/null && echo "已发送退出信号" || echo "App 未在运行"
  sleep 3
  /usr/bin/python3 "$HOME/.codex/fix-model-memory.py" gpt-6.2-sol ultra
  /usr/bin/python3 "$HOME/.codex/sort-threads.py" --apply
  open -a ChatGPT
  echo "已发起启动"
} >> "$LOG" 2>&1
