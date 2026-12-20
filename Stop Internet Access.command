#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
exec python3 Deployment/stop_public_access.py
