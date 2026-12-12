#!/bin/bash
# 一键安装：把脚本放进 ~/.codex，并在桌面生成两个双击切换图标
#
# 用法：bash install.sh
# 卸载：bash install.sh --uninstall

set -euo pipefail

CODEX_HOME="${CODEX_HOME:-$HOME/.codex}"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SCRIPTS=(switch-model.sh sort-threads.py fix-model-memory.py sort-now.sh launch-ds.sh launch-gpt.sh)
APPS=("Codex DeepSeek" "Codex GPT" "整理 Codex 分区")

say() { printf '%s\n' "$*"; }

if [ "${1:-}" = "--uninstall" ]; then
  for a in "${APPS[@]}"; do
    rm -rf "$HOME/Desktop/$a.app"
  done
  for s in "${SCRIPTS[@]}"; do
    rm -f "$CODEX_HOME/$s"
  done
  rm -f "$HOME/bin/codex-switch"
  say "已移除桌面图标与脚本（配置和数据库未动）"
  exit 0
fi

[ -d "$CODEX_HOME" ] || { say "找不到 $CODEX_HOME，请先安装并运行一次 Codex"; exit 1; }
command -v python3 >/dev/null || { say "需要 python3"; exit 1; }

for s in "${SCRIPTS[@]}"; do
  cp "$REPO_DIR/scripts/$s" "$CODEX_HOME/$s"
  chmod +x "$CODEX_HOME/$s"
done
say "脚本已安装到 $CODEX_HOME"

mkdir -p "$HOME/bin"
ln -sf "$CODEX_HOME/switch-model.sh" "$HOME/bin/codex-switch"
say "已创建命令 codex-switch（需 ~/bin 在 PATH 中）"

osacompile -o "$HOME/Desktop/Codex DeepSeek.app" -e 'do shell script "/bin/bash ~/.codex/launch-ds.sh"' 2>/dev/null
osacompile -o "$HOME/Desktop/Codex GPT.app" -e 'do shell script "/bin/bash ~/.codex/launch-gpt.sh"' 2>/dev/null
osacompile -o "$HOME/Desktop/整理 Codex 分区.app" -e 'do shell script "/bin/bash ~/.codex/sort-now.sh"' 2>/dev/null
say "已在桌面生成 3 个图标"

cat <<'EOF'

接下来还要手工做两件事：

1. 给 DeepSeek 填 API Key —— 编辑 ~/.codex/config.toml，在
   [model_providers.deepseek] 段里设置 experimental_bearer_token；
   或者把 config/deepseek.config.toml.example 复制成
   ~/.codex/deepseek.config.toml 并改掉其中的占位符。

2. 如果你的 GPT 默认模型不是 gpt-6.2-sol，改一下
   ~/.codex/switch-model.sh 顶部的 DEFAULT_GPT_MODEL。

之后双击「Codex DeepSeek」即可切换。第一次切换会自动记录你当时的
GPT 模型与推理档位，切回来时原样恢复。
EOF
