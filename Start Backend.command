#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
if ! command -v python3 >/dev/null; then
  print 'Python 3 is required. Install Python 3.11 or newer, then run this file again.'
  read '?Press Return to close.'
  exit 1
fi
# Local configuration stays on this Mac and is excluded from delivery archives.
if [[ -f Backend/.env.local ]]; then
  set -a
  source Backend/.env.local
  set +a
fi
# The publishable key is public. Resolve the same issuer even after extracting a fresh ZIP.
if ! PEERUP_ISSUER="$(python3 Backend/runtime_config.py)"; then
  read '?Configuration failed. Press Return to close.'
  exit 1
fi
if [[ -n "$PEERUP_ISSUER" ]]; then export CLERK_ISSUER_URL="$PEERUP_ISSUER"; fi
PEERUP_PORT="${PEERUP_PORT:-8787}"
PEERUP_HOST="${PEERUP_HOST:-127.0.0.1}"
if python3 Backend/check_server.py "$PEERUP_PORT"; then
  print "PeerUp is already running on port $PEERUP_PORT. Open PeerUp.xcodeproj and press Command-R."
  exit 0
else
  PEERUP_CHECK=$?
  if [[ "$PEERUP_CHECK" == 2 ]]; then
    print 'PeerUp is running with older API, AI or authentication settings. Use Restart Backend.command for this project, or stop the older project’s backend before retrying.'
    read '?Press Return to close.'
    exit 1
  fi
fi
if [[ -n "${CLERK_ISSUER_URL:-}" ]]; then
  if [[ ! -x Backend/.venv/bin/python ]]; then python3 -m venv Backend/.venv; fi
  if ! Backend/.venv/bin/python -c 'import jwt, cryptography, psycopg, uvicorn, httpx, httptools' 2>/dev/null; then
    Backend/.venv/bin/python -m pip install -r Backend/requirements.lock.txt
  fi
  PEERUP_PYTHON=Backend/.venv/bin/python
else
  print 'Clerk is not configured. Follow Clerk-Setup.md before starting. Local password accounts are disabled.'
  exit 1
fi
print "PeerUp API listening on $PEERUP_HOST:$PEERUP_PORT"
print 'Keep this window open while using the simulator. Control-C stops the server.'
"$PEERUP_PYTHON" Backend/server.py --host "$PEERUP_HOST" --port "$PEERUP_PORT" || {
  print 'Startup failed. Check the error above. Another service may be using this port.'
  read '?Press Return to close.'
  exit 1
}
