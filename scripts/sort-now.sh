#!/bin/bash
# 立即把未分区的 Codex 对话按 provider 归入对应分区，无需重启 App
LOG="$HOME/.codex/sort-threads.log"
{
  echo "===== $(date '+%Y-%m-%d %H:%M:%S') 手动整理 ====="
  /usr/bin/python3 "$HOME/.codex/sort-threads.py" --apply
} >> "$LOG" 2>&1
