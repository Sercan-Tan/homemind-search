# HomeMind Search (`homemind-search`)

Portable, production-ready Docker Compose stack for self-hosting **SearXNG** as a private, API-key-free web search backend for [HomeMind](https://github.com/Sercan-Tan/homemind).

This repository is independent of the HomeMind application source code and contains no Coolify-specific runtime dependencies. It deploys cleanly on **Coolify** (Docker Compose resource) or any standard Docker host behind a TLS reverse proxy.

## Architecture & Security Controls

| Service | Image | Network(s) | Exposure | Persistence & Limits |
| --- | --- | --- | --- | --- |
| `redis` | `redis:7-alpine` | `searxng_internal` (`internal: true`) | None (internal only) | `searxng_redis_data:/data` (AOF + RDB), `192M` RAM, `0.50` CPU |
| `searxng` | `${SEARXNG_IMAGE:-searxng/searxng:latest}` | `searxng_internal`, `searxng_egress` | None (internal only) | `searxng_data:/var/cache/searxng`, `512M` RAM, `1.00` CPU, `cap_drop: [ALL]` |
| `gateway` | `nginx:1.27-alpine` | `searxng_internal`, `searxng_edge` | `expose: 8080` only | `64M` RAM, `0.25` CPU, Bearer token auth |

- **Zero public database/backend ports**: Neither `redis` nor `searxng` publishes any host ports.
- **Authenticated gateway**: [gateway/default.conf.template](gateway/default.conf.template) rejects any request without `Authorization: Bearer ${SEARXNG_API_TOKEN}` with `401 Unauthorized`, while keeping `GET /healthz` (`200 ok`) available for container and reverse-proxy health checks.
- **JSON API enabled**: [searxng/settings.yml](searxng/settings.yml) inherits upstream defaults (`use_default_settings: true`) and enables `html` and `json` formats with the rate limiter active.
- **No host modifications**: Runs purely via containers, mounted config templates, and environment variables.

## Environment Variables & Secrets

Copy [`.env.example`](.env.example) to `.env` for local/standalone deployments, or configure the variables in Coolify's **Environment Variables** UI:

| Variable | Required | Description |
| --- | --- | --- |
| `SEARXNG_BASE_URL` | Yes | Public HTTPS URL terminated by Coolify Proxy / Caddy / Traefik (e.g., `https://search.example.com/`). |
| `SEARXNG_SECRET` | Yes | SearXNG session/CSRF signing secret (`openssl rand -hex 32`). |
| `SEARXNG_API_TOKEN` | Yes | Shared Bearer token required by `gateway` and sent by HomeMind (`openssl rand -hex 32`). |
| `SEARXNG_IMAGE` | No | Image tag or digest (defaults to `searxng/searxng:latest`). Pin to a tested tag or SHA256 digest in production for immutable rollbacks. |
| `SEARXNG_UWSGI_WORKERS` | No | uWSGI worker count (default `2`). |
| `SEARXNG_UWSGI_THREADS` | No | uWSGI thread count (default `4`). |

Configure the matching values in HomeMind's `.env`:

```env
SEARXNG_BASE_URL=https://search.example.com
SEARXNG_API_TOKEN=<same-64-char-hex-token-as-gateway>
```

> Never commit `.env`, `SEARXNG_SECRET`, or `SEARXNG_API_TOKEN` to Git.

## Coolify Deployment

1. In Coolify, create **New Resource → Docker Compose** and point it to `Sercan-Tan/homemind-search` (`docker-compose.yml`).
2. Assign your HTTPS domain (e.g., `https://search.example.com`) to the **`gateway`** service on internal port **`8080`**. Do not expose `redis` or `searxng`.
3. Set `SEARXNG_BASE_URL`, `SEARXNG_SECRET`, and `SEARXNG_API_TOKEN` in Coolify **Environment Variables** and deploy.
4. Verify:
   - Health check: `curl -fsS https://search.example.com/healthz` → `ok`
   - Unauthenticated rejection: `curl -i "https://search.example.com/search?q=test&format=json"` → `HTTP/2 401`
   - Authenticated JSON search: `curl -fsS -H "Authorization: Bearer $SEARXNG_API_TOKEN" "https://search.example.com/search?q=HomeMind&format=json"` → JSON with `results`

## Standard Docker Compose Deployment

On any Docker host behind a TLS-terminating reverse proxy (Caddy, Traefik, or Nginx):

```bash
cp .env.example .env
# Edit .env and set SEARXNG_BASE_URL, SEARXNG_SECRET, and SEARXNG_API_TOKEN
docker compose up -d
```

## Backup

Back up your secret environment variables securely and archive the two named Docker volumes:

```bash
mkdir -p backups
docker run --rm -v searxng_redis_data:/data -v "$(pwd)/backups:/backup" alpine \
  tar czf "/backup/searxng-redis-$(date +%F).tar.gz" -C /data .

docker run --rm -v searxng_data:/data -v "$(pwd)/backups:/backup" alpine \
  tar czf "/backup/searxng-data-$(date +%F).tar.gz" -C /data .
```

## Updates

1. Update `SEARXNG_IMAGE` to the target tested tag or digest (or keep `latest` if tracking upstream).
2. Back up volumes if needed, then pull and recreate:

```bash
docker compose pull
docker compose up -d
```

## Rollback

Revert `SEARXNG_IMAGE` to the previous known-good tag/digest in `.env` or Coolify and recreate only the `searxng` container (and restore volume archives if needed):

```bash
docker compose up -d --no-deps searxng
```
