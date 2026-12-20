#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
print 'Configure the public Clerk key for app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq.'
print 'Use the publishable key from that application. Never paste a secret key here.'
python3 Backend/configure_clerk.py
print 'Stop an old backend with Control-C, then run Start Backend.command and rebuild in Xcode.'
read '?Press Return to close.'
