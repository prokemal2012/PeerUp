#!/bin/zsh
set -e
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
python3 Backend/server.py --create-admin
