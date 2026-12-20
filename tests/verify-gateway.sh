#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export SEARXNG_SECRET="${SEARXNG_SECRET:-verify-secret-placeholder}"
export SEARXNG_API_TOKEN="${SEARXNG_API_TOKEN:-verify-token-placeholder}"

echo "[1/3] Validating Docker Compose configuration..."
docker compose config -q

RENDERED="$(docker compose config)"

echo "[2/3] Verifying network isolation, auth directives, and request limits..."
python3 - <<'PY' "$RENDERED"
import sys, yaml

cfg = yaml.safe_load(sys.argv[1])
services = cfg.get("services", {})
networks = cfg.get("networks", {})

assert networks.get("searxng_internal", {}).get("internal") is True, "searxng_internal must be internal: true"

for name in ("redis", "searxng", "gateway"):
    svc = services.get(name, {})
    assert not svc.get("ports"), f"{name} must not publish host ports"

assert list(services["redis"].get("networks", {}).keys()) == ["searxng_internal"], "redis must only join searxng_internal"
assert services["gateway"].get("expose") == ["8080"], "gateway must expose only port 8080"

gw_tpl = cfg["configs"]["gateway_nginx_template"]["content"]
for required in (
    "client_max_body_size 16k;",
    "client_header_timeout 5s;",
    "client_body_timeout 5s;",
    "proxy_connect_timeout 5s;",
    "proxy_read_timeout 15s;",
    "if ($$request_method != GET)",
    'if ($$http_authorization != "Bearer $${SEARXNG_API_TOKEN}")',
    "return 401;",
):
    assert required in gw_tpl, f"Missing hardened gateway directive: {required}"

assert "$http_authorization" not in gw_tpl.replace("$$http_authorization", ""), "Unescaped $http_authorization found"

sx_raw = cfg["configs"]["searxng_settings"]["content"]
sx = yaml.safe_load(sx_raw)
assert sx.get("use_default_settings") is True, "searxng_settings must enable use_default_settings"
assert sx.get("server", {}).get("limiter") is False, "searxng_settings server.limiter must be false for private authenticated API gateway"
assert sx.get("server", {}).get("image_proxy") is False, "searxng_settings server.image_proxy must remain false"
assert sx.get("search", {}).get("formats") == ["html", "json"], "searxng_settings must enable html and json formats"

with open("searxng/settings.yml", "r", encoding="utf-8") as fh:
    assert yaml.safe_load(fh.read()) == sx, "searxng/settings.yml must match docker-compose.yml searxng_settings"

with open("gateway/default.conf.template", "r", encoding="utf-8") as fh:
    assert fh.read().strip() == gw_tpl.replace("$$", "$").strip(), "gateway/default.conf.template must match docker-compose.yml gateway_nginx_template"

print("STATIC_SECURITY_CHECKS_PASSED")
PY

if [[ -n "${GATEWAY_URL:-}" ]]; then
    echo "[3/3] Running live HTTP gateway security checks against ${GATEWAY_URL}..."
    base="${GATEWAY_URL%/}"

    code_health="$(curl -s -o /dev/null -w '%{http_code}' "${base}/healthz")"
    [[ "$code_health" == "200" ]] || { echo "Expected 200 for GET /healthz, got $code_health"; exit 1; }

    code_health_post="$(curl -s -o /dev/null -w '%{http_code}' -X POST "${base}/healthz")"
    [[ "$code_health_post" == "401" ]] || { echo "Expected 401 for POST /healthz, got $code_health_post"; exit 1; }

    code_unauth="$(curl -s -o /dev/null -w '%{http_code}' "${base}/search?q=test&format=json")"
    [[ "$code_unauth" == "401" ]] || { echo "Expected 401 for unauthenticated /search, got $code_unauth"; exit 1; }

    code_invalid="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer invalid-token" "${base}/search?q=test&format=json")"
    [[ "$code_invalid" == "401" ]] || { echo "Expected 401 for invalid token, got $code_invalid"; exit 1; }

    code_root="$(curl -s -o /dev/null -w '%{http_code}' "${base}/")"
    [[ "$code_root" == "401" ]] || { echo "Expected 401 for unauthenticated /, got $code_root"; exit 1; }

    code_auth="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer ${SEARXNG_API_TOKEN}" "${base}/search?q=HomeMind&format=json")"
    [[ "$code_auth" == "200" ]] || { echo "Expected 200 for authorized /search, got $code_auth"; exit 1; }

    # Regression check: repeated API/JSON requests with non-browser headers must not trigger SearXNG 429
    for i in 1 2 3 4 5; do
        code_api="$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer ${SEARXNG_API_TOKEN}" -H "Accept: application/json" "${base}/search?q=Laravel&format=json")"
        [[ "$code_api" == "200" ]] || { echo "Expected 200 on JSON API request #$i, got $code_api"; exit 1; }
    done

    echo "LIVE_HTTP_SECURITY_CHECKS_PASSED"
else
    echo "[3/3] Skipping live HTTP checks (set GATEWAY_URL to test a running gateway)."
fi
