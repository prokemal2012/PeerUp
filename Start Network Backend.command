#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
if [[ -f Backend/.env.local ]]; then
  set -a
  source Backend/.env.local
  set +a
fi
export PEERUP_HOST=0.0.0.0
PEERUP_ISSUER="$(python3 Backend/runtime_config.py)"
if [[ -n "$PEERUP_ISSUER" ]]; then export CLERK_ISSUER_URL="$PEERUP_ISSUER"; fi
if ! python3 Backend/check_server.py "${PEERUP_PORT:-8787}"; then
  python3 Backend/restart_server.py
fi
PEERUP_LOCAL_NAME="$(scutil --get LocalHostName)"
print "Network API: http://$PEERUP_LOCAL_NAME.local:${PEERUP_PORT:-8787}"
print 'Devices must be on the same network. Keep this Mac awake and this terminal open.'
exec ./"Start Backend.command"
