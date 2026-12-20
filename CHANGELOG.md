# Changelog

All notable changes to `homemind-search` will be documented in this file.

## [Unreleased]

### Added
- Initial extraction of the portable SearXNG Docker Compose stack from HomeMind (`docker-compose.yml`, `.env.example`, `searxng/settings.yml`, `gateway/default.conf.template`).
- Internal-only `redis:7-alpine` persistence (`searxng_redis_data`) and `searxng` cache volume (`searxng_data`).
- Authenticated `nginx:1.27-alpine` gateway enforcing `Authorization: Bearer <SEARXNG_API_TOKEN>` with zero publicly exposed Redis or SearXNG ports.
- Health checks, restart policies (`unless-stopped`), and CPU/memory resource limits for all services.
- Coolify and standard Docker Compose deployment, backup, update, rollback, and security documentation.
