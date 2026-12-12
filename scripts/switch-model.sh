#!/bin/bash
# Codex 模型快速切换 —— 改 config.toml 顶层键，对桌面 App 与 CLI 同时生效
#
# 用法：
#   switch-model.sh            # 查看当前模型
#   switch-model.sh ds         # 切到 DeepSeek
#   switch-model.sh gpt        # 切回 GPT（自动恢复上次用的 GPT 模型与推理档位）
#
# 说明：
#   - CLI 其实不必用本脚本，直接 `codex -p deepseek` 即可（走 deepseek.config.toml）
#   - 桌面 App 只读 config.toml 顶层，所以切换模型必须改文件，本脚本就是干这个的
#   - 每次修改前自动备份为 config.toml.bak-<时间戳>-switch

set -euo pipefail

CONFIG="$HOME/.codex/config.toml"
STATE="$HOME/.codex/.model-state.json"

python3 - "$CONFIG" "$STATE" "${1:-status}" <<'PY'
import json
import os
import re
import sys
from datetime import datetime

config_path, state_path, mode = sys.argv[1], sys.argv[2], sys.argv[3]

with open(config_path, encoding="utf-8") as f:
    lines = f.read().split("\n")

# 顶层键区域 = 第一个 [table] 之前
first_table = len(lines)
for i, line in enumerate(lines):
    if line.lstrip().startswith("["):
        first_table = i
        break
head, tail = lines[:first_table], lines[first_table:]


def get_key(key):
    for line in head:
        m = re.match(rf"^\s*{re.escape(key)}\s*=\s*(.+)$", line)
        if m:
            return m.group(1).strip().strip('"')
    return None


def set_key(key, raw_value):
    for i, line in enumerate(head):
        if re.match(rf"^\s*{re.escape(key)}\s*=", line):
            head[i] = f"{key} = {raw_value}"
            return
    insert_at = 0
    for j, line in enumerate(head):
        if re.match(r"^\s*[\w.-]+\s*=", line):
            insert_at = j + 1
    head.insert(insert_at, f"{key} = {raw_value}")


def del_key(key):
    for i, line in enumerate(head):
        if re.match(rf"^\s*{re.escape(key)}\s*=", line):
            del head[i]
            return


def set_desktop_efforts(value):
    """[desktop] 段的推理档位列表必须跟随模型能力，否则 App 里选不到对应档位。"""
    for i, line in enumerate(tail):
        if re.match(r"^\s*enabled-reasoning-efforts\s*=", line):
            tail[i] = f"enabled-reasoning-efforts = {value}"
            return


def save(tag):
    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = f"{config_path}.bak-{ts}-{tag}"
    with open(backup, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    with open(config_path, "w", encoding="utf-8") as f:
        f.write("\n".join(head + tail))
    return backup


cur_model = get_key("model") or "(未设置)"
cur_provider = get_key("model_provider") or "openai"
cur_effort = get_key("model_reasoning_effort") or "(默认)"

if mode == "status":
    print(f"当前模型    : {cur_model}")
    print(f"当前供应商  : {cur_provider}")
    print(f"推理档位    : {cur_effort}")
    sys.exit(0)

if mode in ("ds", "deepseek"):
    # 记住切换前的 GPT 配置，供切回时恢复
    if not cur_model.startswith("deepseek"):
        state = {}
        if os.path.exists(state_path):
            try:
                with open(state_path, encoding="utf-8") as f:
                    state = json.load(f)
            except Exception:
                state = {}
        state["gpt_model"] = cur_model
        state["gpt_effort"] = cur_effort
        with open(state_path, "w", encoding="utf-8") as f:
            json.dump(state, f, ensure_ascii=False, indent=2)

    set_key("model", '"deepseek-flash"')
    set_key("model_provider", '"deepseek"')
    set_key("model_catalog_json", '"~/.codex/models.json"')
    set_key("model_reasoning_effort", '"max"')
    set_desktop_efforts('["low", "high", "max"]')
    backup = save("ds")
    print("已切换到 DeepSeek")
    print("  模型      : deepseek-flash")
    print("  推理档位  : max")
    print(f"  备份      : {backup}")
    print("重启桌面 App 后生效；CLI 直接用 codex -p deepseek 也行")

elif mode in ("gpt", "openai"):
    state = {}
    if os.path.exists(state_path):
        try:
            with open(state_path, encoding="utf-8") as f:
                state = json.load(f)
        except Exception:
            state = {}
    gpt_model = state.get("gpt_model") or "gpt-6.2-sol"
    gpt_effort = state.get("gpt_effort") or "ultra"

    set_key("model", f'"{gpt_model}"')
    set_key("model_reasoning_effort", f'"{gpt_effort}"')
    set_desktop_efforts('["low", "medium", "high", "xhigh", "ultra", "max"]')
    del_key("model_provider")
    del_key("model_catalog_json")
    backup = save("gpt")
    print("已切回 GPT")
    print(f"  模型      : {gpt_model}")
    print(f"  推理档位  : {gpt_effort}")
    print(f"  备份      : {backup}")
    print("重启桌面 App 后生效")

else:
    print(f"未知参数：{mode}")
    print("用法：switch-model.sh [ds|gpt|status]")
    sys.exit(1)
PY
