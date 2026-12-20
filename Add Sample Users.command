#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
python3 Backend/seed_samples.py
