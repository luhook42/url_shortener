# URL Shortener

A small URL shortener: a Sinatra API backed by Postgres, with Redis caching the redirects. A React dashboard in `dashboard/` lists, creates and edits links. Production runs with Docker Compose on a single GCP VM, behind Caddy for HTTPS, and CI deploys to it on every push to `main`.

## Layout

| Path                             | What it is                                                                                                          |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `app.rb`, `models/`, `config.ru` | The Sinatra app and the `Link` model                                                                                |
| `config/`                        | Database settings and Puma settings (2 workers, 5–16 threads, port 4567)                                            |
| `db/`                            | ActiveRecord migrations and schema                                                                                  |
| `test/`                          | Minitest + Rack::Test tests                                                                                         |
| `dashboard/`                     | React + TypeScript + Vite front end                                                                                 |
| `Dockerfile`                     | Two-stage production image that runs Puma as a non-root `app` user                                                  |
| `docker-compose.yml`             | The `web`, `db` (Postgres 18), `redis` (Redis 8.12) and `caddy` services                                            |
| `Caddyfile`                      | Caddy config: serves `luke-links.com` over HTTPS and proxies to `web:4567`                                          |
| `k8s/`                           | Kubernetes manifests for running the app on a local kind cluster (not used in production)                           |
| `infra/`                         | Terraform for GCP, the VM's deploy/backup/health scripts, systemd timers (see [`infra/README.md`](infra/README.md)) |
| `.github/workflows/`             | CI (test, dashboard, build, deploy) and a manual rollback                                                           |
| `loadtest.js`                    | k6 load test                                                                                                        |

## API

| Method | Path           | Auth | What it does                                                             |
| ------ | -------------- | ---- | ------------------------------------------------------------------------ |
| `GET`  | `/health`      | no   | `ok` if Postgres and Redis both answer, otherwise `503 unhealthy`        |
| `GET`  | `/links`       | yes  | Your links as JSON, newest first (every link with the API token)         |
| `POST` | `/links`       | yes  | Creates a link from form param `url` (`201`), owned by whoever signed in |
| `PUT`  | `/links/:code` | yes  | Changes the link's `url` and writes the new URL to the cache             |
| `GET`  | `/:code`       | no   | `302` redirect to the long URL, or `404`                                 |

The `/links` routes need either a signed-in session (`POST /session`) or `Authorization: Bearer <API_TOKEN>`, and return `401` without one. A signed-in user only sees and changes their own links; `PUT` on anyone else's link returns `404`, the same as a link that doesn't exist. The API token is for scripts and manages every link, including ones with no owner (those made with the token, or before accounts existed). `POST` and `PUT` return `400` if `url` is missing or isn't an http(s) URL with a host.

Short codes are 7 random alphanumeric characters. Every redirect adds one to the link's `click_count`, whether or not it was cached. Redirects check Redis (`link:<code>`, 24-hour TTL) first and fall back to Postgres, filling the cache on a miss. If Redis is unreachable, redirects still work from Postgres alone.

```sh
curl -X POST -H "Authorization: Bearer $API_TOKEN" -d url=https://example.com http://localhost:4567/links
curl -i http://localhost:4567/<code>
```

## Running locally

### With Docker Compose

```sh
cp .env.example .env          # set POSTGRES_PASSWORD, POSTGRES_DB and API_TOKEN
docker compose up -d --build
docker compose exec web bundle exec rake db:create db:migrate
```

The API is then on http://localhost:4567. The `caddy` service starts too and will keep trying to get a certificate for `luke-links.com`; that's harmless locally, or run `docker compose up -d --build web` to skip it.

### With Kubernetes (kind)

`k8s/` runs the same three services on a local [kind](https://kind.sigs.k8s.io/) cluster. Production still uses Docker Compose on the VM; these manifests are for local use only.

| File               | What it creates                                                                                                      |
| ------------------ | -------------------------------------------------------------------------------------------------------------------- |
| `k8s/db.yaml`      | Postgres 18.7 Deployment (1 replica, `Recreate` strategy), a 1Gi `pgdata` PersistentVolumeClaim and the `db` Service |
| `k8s/redis.yaml`   | Redis 8.12.0 Deployment with the same `maxmemory` settings as Compose, and the `redis` Service. No disk              |
| `k8s/migrate.yaml` | A Job that runs `rake db:migrate` once and stops                                                                     |
| `k8s/web.yaml`     | The `web` Deployment (2 replicas, readiness and liveness probes on `/health`) and the `web` Service                  |

The manifests read `POSTGRES_PASSWORD` and `API_TOKEN` from a Secret called `shortener-secrets`, which isn't in the repo. The `web` and `migrate` Pods use a locally built `shortener-web:dev` image that has to be loaded into the cluster, since kind can't see images in your local Docker.

```sh
kind create cluster --name shortener
kubectl create secret generic shortener-secrets \
  --from-literal=POSTGRES_PASSWORD=change-me \
  --from-literal=API_TOKEN=change-me

docker build -t shortener-web:dev .
kind load docker-image shortener-web:dev --name shortener

kubectl apply -f k8s/db.yaml -f k8s/redis.yaml
kubectl rollout status deployment/db
kubectl apply -f k8s/migrate.yaml
kubectl wait --for=condition=complete job/migrate --timeout=120s
kubectl apply -f k8s/web.yaml
kubectl rollout status deployment/web

kubectl port-forward service/web 4567:4567
```

The API is then on http://localhost:4567, so the dashboard works against it unchanged. There's no `db:create` step: Postgres creates the `url_shortener` database on first start from `POSTGRES_DB`.

After changing the app, rebuild and reload the image, then restart the Pods (the tag stays `:dev`, so Kubernetes won't notice a new image on its own):

```sh
docker build -t shortener-web:dev .
kind load docker-image shortener-web:dev --name shortener
kubectl rollout restart deployment/web
```

A Job only runs once, so to run new migrations delete it and apply it again:

```sh
kubectl delete job migrate
kubectl apply -f k8s/migrate.yaml
```

Postgres data lives in the `pgdata` claim and survives the `db` Pod being replaced. `kind delete cluster --name shortener` removes everything, data included.

### Without Docker

Needs Ruby 4.0.10, plus Postgres and Redis running on localhost.

```sh
bundle install
bundle exec rake db:create db:migrate
API_TOKEN=change-me bundle exec puma -C config/puma.rb
```

Set `DATABASE_URL` and `REDIS_URL` if they aren't on the defaults (`config/database.yml` and `redis://localhost:6379`). Without `API_TOKEN`, every `/links` request is rejected.

### Dashboard

```sh
cd dashboard
echo "VITE_API_TOKEN=change-me" > .env.local   # the same value as the API's API_TOKEN
npm install
npm run dev
```

It runs on http://localhost:5173 and talks to the API at `http://localhost:4567` (set `VITE_API_URL` to change that). That origin is the only one allowed by CORS in `app.rb`.

The dashboard is for local `npm run dev` only. Vite puts `VITE_*` variables into the built JavaScript, so `npm run build` refuses to run while `VITE_API_TOKEN` is set.

## Tests

Tests need Postgres and Redis running locally. They use Redis database 1 and flush it on every test.

```sh
RACK_ENV=test bundle exec rake db:create db:migrate
bundle exec rake test
bundle exec rubocop
```

## Load testing

```sh
bundle exec rake db:seed_load_test   # makes 5,000 links and writes their codes to codes.json
k6 run -e API_TOKEN=change-me loadtest.js
```

The test runs 50 virtual users for 30 seconds. Most requests are redirects, the first 5 codes get far more traffic than the rest (so the cache gets exercised), and about 1 in 1,000 requests creates a link.

## Deployment

`.github/workflows/ci.yml` runs on every pull request and every push to `main`:

1. **test**: runs the test suite against Postgres 18 and Redis 8.12 service containers, then checks the gems against known advisories (`bundle-audit`). The audit runs last so that a newly published advisory doesn't hide the test results.
2. **dashboard**: checks npm packages for high or critical advisories (`npm audit --audit-level=high`), then lints and builds the dashboard.

The audits can fail on a day nothing changed, because a new advisory was published for a dependency already in use. The fix is usually to merge (or run) the update for that package.

Pushes to `main` then also run:

3. **build**: logs in to GCP through Workload Identity Federation, then builds the image and pushes it to Artifact Registry tagged with the commit SHA.
4. **deploy**: skips the deploy if a newer commit has landed on `main`. Otherwise it SSHes into the VM as `deploy <sha>` and then `health`. The SSH key is limited to `infra/vm/usr/local/bin/deploy.sh`, which:

   - pulls the image for that commit
   - runs migrations from the new image before changing the checkout, so a failed migration leaves the running version alone
   - checks out the commit and restarts the stack with `docker compose up -d --no-build`
   - recreates the `caddy` container if the `Caddyfile` changed, since the bind-mounted file isn't picked up otherwise
   - removes images older than 72 hours

   `health` polls `/health` for up to 30 seconds.

To roll back, run the **Rollback** workflow from the Actions tab and give it the SHA of a version that worked. It runs the same deploy and health check for that commit.

On the VM, systemd timers run `infra/bin/site-health.sh` every 5 minutes and `infra/bin/backup-db.sh` every night at 03:00. The backup dumps Postgres to the GCS backup bucket and keeps 7 days of copies on the VM. Both scripts ping a heartbeat URL so a missed run gets noticed.

All GCP resources are managed in Terraform, including an uptime check and alerts for site downtime and disk usage. See [`infra/README.md`](infra/README.md) for setup and things to watch for.
