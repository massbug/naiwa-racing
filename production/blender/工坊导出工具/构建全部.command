#!/bin/zsh
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
if command -v uv >/dev/null; then
  exec uv run --script export_models.py "$@"
elif [[ -x .venv/bin/python ]]; then
  exec .venv/bin/python export_models.py "$@"
else
  echo "找不到 uv 或工具目录内的 .venv。请参照 README.md 准备 Python 3.11 环境。"
  exit 1
fi
