#!/bin/zsh
set -eu
PEERUP_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$PEERUP_DIR"
if ! command -v npx >/dev/null; then
  print 'Install Node.js/npm to use the Clerk CLI, then run this file again.'
  read '?Press Return to close.'
  exit 1
fi
npx --yes clerk@latest auth login
print 'This is an existing SwiftUI project. Do not scaffold a web app if the CLI does not support this framework.'
npx --yes clerk@latest init --app app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq || print 'Native fallback: follow Clerk-Setup.md. The Swift packages are already integrated.'
npx --yes clerk@latest doctor || print 'Review the CLI diagnostics above and Clerk-Setup.md.'
print 'Use Configure Clerk.command to enter the public publishable key. Never put a secret key in the iOS project.'
read '?Press Return to close.'
