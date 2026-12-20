# PeerUp — Firebase hosting and database

Updated in place on 2026-10-15. The maintained project is `PeerUp.xcodeproj` in this folder.

## Current scope and status

- **Clerk** is the only account provider. Email signup verification and native code entry remain enabled. Verification emails are delivered by Clerk. No Resend configuration is required.
- **Firebase project:** `peerupdevelopment` (PeerUP).
- **Hosting:** Firebase Hosting provides the public HTTPS API origin and routes requests to the Python service on Google Cloud Run.
- **Database:** Google Cloud SQL PostgreSQL keeps the existing relational records and uploaded media durable across restarts. The tested migration preserves user IDs, Clerk links, photos and message order.
- **No Firebase phone verification or mobile analytics.** Their iOS SDKs, phone input screens, phone callback schemes, push registration and analytics toggle were removed. The Phone provider remains disabled in Firebase Console. No APNs key is needed for this setup.
- The real downloaded Google app configuration is preserved at `Deployment/Firebase/GoogleService-Info.plist` as a project record; it is not bundled into the iOS app. The native app uses the Clerk SDK and calls the backend over HTTPS.
- **Not deployed yet:** Firebase Console still shows Spark, and the Google/Firebase CLIs have no login. The existing backend remains local, with its current database and private configuration untouched.

## Two owner actions remain

1. Double-click **`Complete Firebase Login.command`** in this folder. Sign into the Google account that owns `peerupdevelopment`, and review Google's CLI permission screens. The installed tools are Google Cloud CLI, Cloud SQL proxy and a project-local Firebase CLI. Do not share account passwords or login codes in chat.
2. Upgrade the project from **Spark to Blaze** in the open Firebase tab and link your billing account. Set budget alerts. Removing SMS does not remove the billing requirement for this Python backend and Cloud SQL. The planned always-allocated Cloud Run instance and Cloud SQL storage have ongoing charges; budget alerts are not spending caps. Complete the billing commitment yourself.

Then tell Codex that CLI login and billing are complete so setup can continue on this Mac. No phone-provider terms or SMS configuration are needed.

Official reference: [Firebase Hosting with Cloud Run](https://firebase.google.com/docs/hosting/cloud-run).

## Deployment commands after login and billing

```sh
cd "/Users/kemaldemirsen/Documents/Codex/2026-10-10/us/outputs/PeerUp-Native"
export PEERUP_FIREBASE_PROJECT_ID="peerupdevelopment"
gcloud config set project "$PEERUP_FIREBASE_PROJECT_ID"
gcloud auth application-default set-quota-project "$PEERUP_FIREBASE_PROJECT_ID"
gcloud services enable \
  run.googleapis.com cloudbuild.googleapis.com artifactregistry.googleapis.com \
  sqladmin.googleapis.com secretmanager.googleapis.com \
  firebasehosting.googleapis.com firebase.googleapis.com \
  --project "$PEERUP_FIREBASE_PROJECT_ID"
```

In Google Cloud SQL, create a PostgreSQL instance named **peerup-db**, in **europe-west1**. Choose a tier within your approved budget, enable automated backups and point-in-time recovery, and create database **peerup** with a dedicated database user **peerup**. Keep its password private.

Create separate runtime and build identities:

```sh
gcloud iam service-accounts create peerup-api --project "$PEERUP_FIREBASE_PROJECT_ID"
gcloud iam service-accounts create peerup-build --project "$PEERUP_FIREBASE_PROJECT_ID"
gcloud projects add-iam-policy-binding "$PEERUP_FIREBASE_PROJECT_ID" \
  --member="serviceAccount:peerup-api@$PEERUP_FIREBASE_PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/cloudsql.client"
gcloud projects add-iam-policy-binding "$PEERUP_FIREBASE_PROJECT_ID" \
  --member="serviceAccount:peerup-build@$PEERUP_FIREBASE_PROJECT_ID.iam.gserviceaccount.com" \
  --role="roles/run.builder"
```

No Firebase Authentication administrator role is required. Cloud Run uses its attached service identity, so no service-account private key needs to be downloaded.

Store just the database password and the existing OpenRouter API key using hidden prompts:

```sh
python3 Deployment/Firebase/store_secrets.py
for peerup_secret in peerup-database-url peerup-openrouter-api-key; do
  gcloud secrets add-iam-policy-binding "$peerup_secret" \
    --project "$PEERUP_FIREBASE_PROJECT_ID" \
    --member="serviceAccount:peerup-api@$PEERUP_FIREBASE_PROJECT_ID.iam.gserviceaccount.com" \
    --role="roles/secretmanager.secretAccessor"
done
python3 Deployment/Firebase/deploy.py
```

The deploy script uploads only ten allowlisted backend source files. It excludes databases, private environment files, uploads, backups and local tools. It explicitly disables Firebase phone verification. One always-allocated Cloud Run instance preserves the current background AI job worker. Do not raise the instance limit until jobs/rate controls use a distributed queue.

## Preserve existing accounts during migration

Keep the native app on its current local API until migration and cloud health checks pass. Wait for AI jobs to finish, stop writes to the local backend, preserve a private database backup, and then run:

```sh
Backend/.venv/bin/python Deployment/Firebase/migrate_local.py
```

This starts a temporary localhost Cloud SQL proxy, prompts for the database password without echoing it, and imports a consistent snapshot of `Backend/data/peerup.sqlite`. It refuses populated destinations and rolls back on failure. Do not register cloud users before importing existing records. No account reset is part of this process.

Verify public health and authentication:

```sh
curl --fail "https://$PEERUP_FIREBASE_PROJECT_ID.web.app/health"
curl -i "https://$PEERUP_FIREBASE_PROJECT_ID.web.app/me/verification"
```

Expect `status: ok`, `auth: clerk`, `storage: postgresql`, the existing Clerk issuer, and `phoneConfigured: false`. Protected endpoints must return **401** without a Clerk session. The optional `emailDeliveryConfigured` flag describes the dormant custom-delivery webhook and may be false while Clerk delivers email normally.

Only after migration and health checks, update the maintained iOS API origin:

```sh
python3 Deployment/Firebase/configure_ios.py \
  Deployment/Firebase/GoogleService-Info.plist \
  --api-url "https://$PEERUP_FIREBASE_PROJECT_ID.web.app"
open PeerUp.xcodeproj
```

Build and run on your iPhone. Check existing account data, Clerk signup/reset email codes, booking, messages and AI lessons against the new backend. The current Clerk environment is development; switching to a Clerk production instance is a separate migration, not a reason to reset users.

This hosting setup does not add Internet media relays to the existing local-network audio/video calls.
