#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
python3 Backend/import_ai_key.py
