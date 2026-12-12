#!/usr/bin/env python3
"""修正 Codex 桌面 App 的模型记忆。

用法：fix-model-memory.py <目标模型> [推理档位]

背景：
  App 的模型选择器把「最近使用的模型」存在 .codex-global-state.json 的
  composer-recent-model-configurations-v1 里，发请求时优先用这份记忆，
  会盖掉 config.toml 的 model。App 恢复旧会话时还会把该会话的旧模型名
  插到列表最前面（例如已下线的 gpt-5.6-sol / deepseek-v4-flash），
  导致请求带着错误模型名打到 DeepSeek 被拒。

  App 运行时会回写该文件，所以必须在 App 退出之后、启动之前执行。
"""
import json
import os
import shutil
import sys
from datetime import datetime

STATE = os.path.expanduser("~/.codex/.codex-global-state.json")
RECENT_KEY = "composer-recent-model-configurations-v1"

# 已下线的模型 ID → 现用 ID
OBSOLETE = {
    "deepseek-v4-flash": "deepseek-flash",
    "DeepSeek-V4-Flash": "DeepSeek-V4.1-Flash",
}

target_model = sys.argv[1] if len(sys.argv) > 1 else None
target_effort = sys.argv[2] if len(sys.argv) > 2 else None

if not os.path.exists(STATE):
    print("找不到 global-state，跳过")
    raise SystemExit(0)

with open(STATE, encoding="utf-8") as f:
    data = json.load(f)

stats = {"replaced": 0, "pinned": 0}


def patch(node):
    if isinstance(node, dict):
        for key in list(node.keys()):
            value = node[key]
            if key == RECENT_KEY and isinstance(value, list) and target_model:
                entry = {"model": target_model, "serviceTier": None}
                if target_effort:
                    entry["reasoningEffort"] = target_effort
                node[key] = [entry]
                stats["pinned"] += 1
            elif isinstance(value, str):
                new = value
                for old, now in OBSOLETE.items():
                    if old in new:
                        new = new.replace(old, now)
                if new != value:
                    node[key] = new
                    stats["replaced"] += 1
            else:
                patch(value)
    elif isinstance(node, list):
        for item in node:
            patch(item)


patch(data)

if not stats["replaced"] and not stats["pinned"]:
    print("无需修改")
    raise SystemExit(0)

ts = datetime.now().strftime("%Y%m%d-%H%M%S")
shutil.copy2(STATE, f"{STATE}.bak-{ts}")

with open(STATE, "w", encoding="utf-8") as f:
    json.dump(data, f, ensure_ascii=False)

print(
    f"模型记忆已固定为 {target_model}（{stats['pinned']} 处），"
    f"替换过期 ID {stats['replaced']} 处，备份 {STATE}.bak-{ts}"
)
