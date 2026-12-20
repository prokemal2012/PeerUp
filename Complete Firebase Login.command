#!/bin/zsh
# Owner completes the Google permission screens; no credentials go in this file.
set -e
cd "${0:A:h}"
export PATH="/opt/homebrew/bin:$PATH"
export CLOUDSDK_PYTHON="/opt/homebrew/bin/python3"
project="$(python3 -c 'import json; print(json.load(open("Deployment/Firebase/config.json"))["projectID"])')"
print "Connect the Google account that owns Firebase project $project."
print "Review the Google permission screens yourself. This does not upgrade billing or deploy resources."
gcloud auth login
gcloud auth application-default login
gcloud config set project "$project"
"./Deployment/Firebase/.tools/node_modules/.bin/firebase" login
print "Logins complete. Return to Codex to finish Firebase setup."
read -r "?Press Return to close."
