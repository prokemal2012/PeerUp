#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
if [[ -f Backend/.env.local ]]; then
  set -a
  source Backend/.env.local
  set +a
fi
python3 Backend/restart_server.py
exec ./"Start Backend.command"
