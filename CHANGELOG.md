# Changelog

All notable changes to `homemind-search` will be documented in this file.

## [Unreleased]

### Security
- Hardened Nginx `gateway` (`docker-compose.yml` and `gateway/default.conf.template`) so every endpoint and method except `GET /healthz` requires `Authorization: Bearer ${SEARXNG_API_TOKEN}` (`401` otherwise).
- Added strict gateway request size and timeout limits (`client_max_body_size 16k`, `5s` client header/body timeouts, `15s` send/proxy read timeouts, `X-Content-Type-Options: nosniff`, `proxy_hide_header X-Powered-By`) without logging `Authorization` headers.
- Added `tests/verify-gateway.sh` for static network-isolation/directive checks and live HTTP `401`/`200` verification, and documented expected Cloudflare `Full (strict)` + scoped WAF/cache configuration in `README.md`.

### Fixed
- Set `server.limiter: false` in `docker-compose.yml` (`searxng_settings`) and `searxng/settings.yml` to resolve HTTP `429 Too Many Requests` on direct and proxied JSON API requests (`format=json`), which previously triggered SearXNG's `botdetection` header checks (`http_user_agent`, `http_accept`, `http_accept_encoding`, `http_accept_language`) and hardcoded `ip_limit` (`API_MAX = 4` per hour), while preserving `gateway` Bearer authentication and `searxng_internal` network isolation.
- Added static config-sync/limiter checks and repeated JSON API `200` regression assertions to `tests/verify-gateway.sh`.
- Replaced relative file bind mounts (`./searxng/settings.yml` and `./gateway/default.conf.template`) with inline Docker Compose `configs` (`content:` + `mode: 0444`) so Coolify always mounts `/etc/searxng/settings.yml` and `/etc/nginx/templates/default.conf.template` as read-only regular files instead of creating host directories.

### Added
- Initial extraction of the portable SearXNG Docker Compose stack from HomeMind (`docker-compose.yml`, `.env.example`, `searxng/settings.yml`, `gateway/default.conf.template`).
- Internal-only `redis:7-alpine` persistence (`searxng_redis_data`) and `searxng` cache volume (`searxng_data`).
- Authenticated `nginx:1.27-alpine` gateway enforcing `Authorization: Bearer <SEARXNG_API_TOKEN>` with zero publicly exposed Redis or SearXNG ports.
- Health checks, restart policies (`unless-stopped`), and CPU/memory resource limits for all services.
- Coolify and standard Docker Compose deployment, backup, update, rollback, and security documentation.
