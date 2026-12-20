# PeerUp backend infrastructure

Updated in place on October 16, 2026. The iOS JSON contract, Clerk identities,
existing records, media IDs, booking idempotency keys and message pagination are
preserved. The native SwiftUI app does not need a backend-language migration.

The subsequent lightweight pass and final measurements are in
[Performance.md](Performance.md). The production dependency lock is now smaller,
the default database limit is six connections, AI defaults to one worker, and a
128 MiB Linux Docker workload has been verified locally.

## Request path

Uvicorn accepts HTTP connections and handles keep-alive on its event loop.
A bounded executor runs the existing authenticated domain operations. The event
loop never performs database or AI network I/O. Admission stays occupied when a
disconnected client's mutation is still running; overload receives retryable 503
responses instead of creating an unbounded work queue.

- SQLite defaults to two HTTP workers. Eight workers were slower under mixed
  load on the development Mac because of thread contention. PostgreSQL defaults
  to eight; override these values only after measuring the target host.
- Uvicorn caps connections/tasks at 64; at most 16 application requests are
  admitted by default. Request bodies are
  capped at 1.5 MB and have a 10-second receive deadline.
- Native URLSession can transparently decode gzip responses. Compression uses
  level 1, compact JSON and correct `Content-Length`/`Vary` headers.
- Every normal response has a server-generated request ID. Private responses
  remain `no-store`; no global response cache can reveal another user's state.
- Rate-limit windows use bounded deques. The limiter is instance-local; a
  multi-instance deployment needs an upstream/shared rate limiter.

## Database

A lazy, bounded connection pool reuses connections instead of opening a new
SQLite/PostgreSQL connection on every request. Each lease belongs to one caller.
Transactions commit or roll back before reuse, and broken PostgreSQL connections
are discarded. Pool waits time out after two seconds. PostgreSQL has 15-second
statement and 30-second idle-in-transaction limits; ambiguous writes are never
automatically retried.

SQLite uses WAL, foreign keys, a bounded page cache and **FULL** synchronous
durability. The changes do not trade committed-write durability for benchmark
speed. PostgreSQL retains transactional advisory locking for the existing
conflict-sensitive operations. This is conservative rather than maximal write
parallelism.

Tutor lists, session snapshots, the inbox, directory and leaderboard batch their
queries. New indexes cover participants, tutor ratings, social edges, media
ownership, conversations, call expiration and course results. Stable message
ordering and private reflection ownership are unchanged.

## Caches

- Successful Clerk JWT verification is cached for at most 20 seconds and never
  beyond token expiration. Cache keys include issuer, authorization policy and
  verification client. Cached claims are copied before use. Invalid tokens are
  not cached. Local identity/deletion checks still run on every request.
- Immutable media encodings have a 2 MB aggregate cache budget and five-minute
  TTL. Current ownership, discovery, blocking and DM permissions are checked
  **before** serving cached data. Deleted media is inaccessible immediately.
- Prepared lessons already remain in the database for repeat visits. Private
  prompts, quiz answers, messages and complete profile responses are not shared
  through a cross-user content cache.

## AI work

The durable `ai_jobs` table is dispatched by a fixed worker pool. A request no
longer starts a new thread per job. A separate lease table provides ownership,
heartbeats, a 90-second lease and at most three interrupted-run attempts.

Queued work survives a process restart. Expired running leases are reclaimed;
a new instance cannot cancel a healthy instance's work. Lease fencing prevents
a stale worker from publishing final domain writes. The final saved content and
successful job result commit together. Daily usage reservations and educator
review-start state intentionally commit before provider calls. Failed provider
responses leave a visible failed job for user retry. Deleting the account
cascades its jobs and revokes their leases.

An interrupted external OpenRouter call can be repeated after recovery and can
consume provider quota again. This is not an exactly-once billing guarantee.
Graceful shutdown waits for short work; an abruptly killed process relies on its
leases and the next process to recover outstanding jobs. An idle queue backs off
its polling and a new submission wakes workers immediately.

The iOS app uses the durable job endpoint for long AI work. Older synchronous AI
endpoints remain compatible, but an in-flight legacy provider call can delay
process shutdown; a hosting platform may terminate it at its stop deadline.

OpenRouter requests reuse HTTPS connections, have bounded concurrency, response
size and connect/read deadlines, and use a circuit breaker after repeated
provider outages. There is no automatic paid fallback. The requested
`nvidia/nemotron-3.5-lightning:free` model and independent teaching checks remain.
Generation time is still controlled largely by the external model/provider.

## Operate locally

Use `Start Internet Backend.command` for the approved public HTTPS tunnel; see
[Internet-Access.md](Internet-Access.md). `Start Network Backend.command` or
`Restart Backend.command` still starts the same local backend, reachable on the
LAN at `http://Kemal-MacBook-Air.local:8787`. Keep the Mac awake. The tunnel gives
cross-network access but is not an independent cloud deployment or paid plan.

Use the existing virtual environment for manual commands:

```sh
Backend/.venv/bin/python -m pip install -r Backend/requirements.lock.txt
Backend/.venv/bin/python Backend/backup_database.py
# The complete suite additionally exercises the optional legacy integrations:
Backend/.venv/bin/python -m pip install -r Backend/requirements-verification.txt
Backend/.venv/bin/python -m unittest discover -s Backend -p 'test_*.py'
Backend/.venv/bin/python Backend/benchmark_backend.py --output Validation/Backend-performance-after.json
Backend/.venv/bin/python Backend/benchmark_http.py --workers 2 --output Validation/Backend-http-performance.json
```

The backup command uses SQLite's online backup API, validates integrity and writes
a private, permission-restricted snapshot to the existing
`outputs/PeerUp-Private-Backups` sibling directory. It neither resets users nor
deletes old backups. Copy backups to an independent location and test restoration;
a same-machine backup does not protect against losing that machine.

PostgreSQL checks use a brand-new temporary localhost cluster:

```sh
Backend/.venv/bin/python Backend/validate_postgres.py --bin /path/to/postgresql/bin
```

That script accepts no remote database URL and never uses real account data.

## Hosting

Use the maintained Dockerfile and pinned runtime lockfile. `.dockerignore`
excludes databases, uploads, local secrets and the virtual environment. Firebase
source staging remains explicitly allowlisted. `compose.yaml` supplies a
persistent volume, memory/process limits, restart policy and health check.
The included GitHub Actions workflow runs dependency checks, SQLite/PostgreSQL
contracts and a container build when this project is used as a repository root.
It has read-only repository permissions and requires no account/provider secrets.
The workflow has been prepared locally; it has not been run on GitHub.

Configure Clerk/OpenRouter secrets through the host's environment settings. Keep
`PEERUP_ALLOW_LOCAL_TEST_AUTH` unset. `cloud_start.py` refuses test/emulator auth
and requires either a durable PostgreSQL `DATABASE_URL` or a persistent `/data`
volume acknowledged with `PEERUP_PERSISTENT_STORAGE=1`. Only set the flag after
actually attaching the volume. Do not store user accounts on an ephemeral disk.

Conservative starting limits for a small SQLite container:

```text
PEERUP_HTTP_WORKERS=2
PEERUP_PENDING_REQUESTS=16
PEERUP_AI_WORKERS=1
PEERUP_DB_CONNECTIONS=6
```

Use one process/replica with SQLite. For multiple replicas, use PostgreSQL, the
same AI worker limit across replicas, a shared/upstream rate limiter and managed
backups. The conservative PostgreSQL write lock limits high-volume write scaling;
move to entity-level locks/constraints only with concurrency tests for each flow.

- `/health`: cheap process liveness, independent of database capacity.
- `/ready`: verifies database/schema access. Configure the host to wait for it
  before routing normal traffic.
- `/admin/diagnostics`: authenticated coordinator-only aggregate latency,
  connection reuse, cache counters, peak process memory and job states. No
  account IDs, tokens, messages, database URLs or API keys are included.

Request logs omit bodies and credentials. Slow requests and server errors have
request IDs. Set `PEERUP_LOG_REQUESTS=1` for all normal request summaries. Alert on
503 rate, latency, disk usage, expired job leases and sustained queue depth on the
chosen host. No external alerting service is configured by this local update.

## Measurements and limits

Warm route + JSON serialization, same synthetic SQLite fixture: 201 users,
200 bookings, 600 booking messages, 80 conversations and 800 direct messages.
Fifteen measured requests per endpoint; these exclude internet/Clerk/model delay.

| Endpoint | Before median | After median | SQL statements before → after |
|---|---:|---:|---:|
| Account/session snapshot | 6.59 ms | 3.67 ms | 610 → 10 |
| Tutor listing | 8.52 ms | 2.17 ms | 1,204 → 3 |
| People directory | 59.20 ms | 6.91 ms | 5,204 → 18 |
| Inbox | 3.05 ms | 0.98 ms | 404 → 5 |
| Leaderboard | 62.55 ms | 1.17 ms | 5,443 → 4 |

The tuned production HTTP test completed 100/100 mixed requests with eight
concurrent clients: approximately 261 requests/second and 49.5 ms p95 on this Mac.
Peak process memory was approximately 53 MiB. This test used local fixture auth,
not live Clerk/JWKS or external AI, and is a short load check, not an uptime SLA or
a capacity promise for a free shared host. Repetitive fixture JSON compresses
particularly well; real photos and less repetitive payloads will compress less.

The original `/me` contract still returns full booking history and its messages.
Very large histories will eventually need a coordinated paginated iOS/API
change. SQLite media shares the host's storage budget; monitor growth and move
uploads to durable object storage when needed. Background worker polling can keep
a remote database active, so evaluate its free compute quota before choosing one.
Global video/voice relay, monitoring, restore drills, real-device networking and
long-duration hosted soak tests remain deployment work.

Evidence: `Validation/Backend-performance-before.json`,
`Validation/Backend-performance-after.json`, `Validation/Backend-http-performance.json`,
`Validation/Backend-infrastructure-tests.txt`,
`Validation/Backend-postgres-infrastructure-tests.txt`,
`Validation/Backend-record-preservation.json` and `Validation/Backend-live-health.json`.

Runtime references: [Uvicorn](https://www.uvicorn.org/),
[Psycopg concurrency](https://www.psycopg.org/psycopg3/docs/advanced/async.html),
[PyJWT verification](https://pyjwt.readthedocs.io/en/stable/api.html).
