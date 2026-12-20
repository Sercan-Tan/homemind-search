# Changelog

All notable changes to `homemind-search` will be documented in this file.

## [Unreleased]

### Fixed
- Replaced relative file bind mounts (`./searxng/settings.yml` and `./gateway/default.conf.template`) with inline Docker Compose `configs` (`content:` + `mode: 0444`) so Coolify always mounts `/etc/searxng/settings.yml` and `/etc/nginx/templates/default.conf.template` as read-only regular files instead of creating host directories.

### Added
- Initial extraction of the portable SearXNG Docker Compose stack from HomeMind (`docker-compose.yml`, `.env.example`, `searxng/settings.yml`, `gateway/default.conf.template`).
- Internal-only `redis:7-alpine` persistence (`searxng_redis_data`) and `searxng` cache volume (`searxng_data`).
- Authenticated `nginx:1.27-alpine` gateway enforcing `Authorization: Bearer <SEARXNG_API_TOKEN>` with zero publicly exposed Redis or SearXNG ports.
- Health checks, restart policies (`unless-stopped`), and CPU/memory resource limits for all services.
- Coolify and standard Docker Compose deployment, backup, update, rollback, and security documentation.
