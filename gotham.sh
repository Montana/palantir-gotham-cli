#!/usr/bin/env bash
# =============================================================================
# Palantir Gotham API Client (Bash / cURL)
# =============================================================================
# Usage:
#   1. Export your credentials:
#        export GOTHAM_HOSTNAME="your-instance.palantirfoundry.com"
#        export GOTHAM_TOKEN="your-bearer-token"
#
#   2. Run a command:
#        ./gotham_api.sh get_object  <primary_key>
#        ./gotham_api.sh create_object <object_type> '<json_body>'
#        ./gotham_api.sh search_objects <object_type> '<query_json>'
#        ./gotham_api.sh resolve_objects <primary_key> <other_primary_key>
#        ./gotham_api.sh search_observations <observation_spec_id> '<query_json>'
#        ./gotham_api.sh raw <METHOD> <path> ['<body>']
#
# Docs: https://www.palantir.com/docs/gotham/api
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
HOSTNAME="${GOTHAM_HOSTNAME:?Set GOTHAM_HOSTNAME to your Palantir instance (e.g. myorg.palantirfoundry.com)}"
TOKEN="${GOTHAM_TOKEN:?Set GOTHAM_TOKEN to your Bearer token}"

BASE_URL="https://${HOSTNAME}/api/gotham/v1"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
_auth_header="Authorization: Bearer ${TOKEN}"
_json_header="Content-Type: application/json"

log()   { echo "[gotham] $*" >&2; }
error() { echo "[gotham] ERROR: $*" >&2; exit 1; }

# Pretty-print JSON if jq is available, otherwise cat
pp() {
  if command -v jq &>/dev/null; then
    jq .
  else
    cat
  fi
}

# Generic GET request
do_get() {
  local url="$1"
  log "GET ${url}"
  curl -sf \
    -H "${_auth_header}" \
    "${url}" | pp
}

# Generic POST request
do_post() {
  local url="$1"
  local body="$2"
  log "POST ${url}"
  curl -sf \
    -X POST \
    -H "${_auth_header}" \
    -H "${_json_header}" \
    "${url}" \
    -d "${body}" | pp
}

# Generic PUT request
do_put() {
  local url="$1"
  log "PUT ${url}"
  curl -sf \
    -X PUT \
    -H "${_auth_header}" \
    "${url}" | pp
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

# Get a single object by primary key
# Usage: get_object <primary_key>
cmd_get_object() {
  local pk="${1:?Usage: get_object <primary_key>}"
  do_get "${BASE_URL}/objects/${pk}"
}

# Create a new object of a given type
# Usage: create_object <object_type> '<json_body>'
# Example: create_object com.palantir.object.person '{"title": "Anna Smith-Doe"}'
cmd_create_object() {
  local obj_type="${1:?Usage: create_object <object_type> '<json_body>'}"
  local body="${2:?Provide a JSON body for the new object}"
  do_post "${BASE_URL}/objects/types/${obj_type}" "${body}"
}

# Search objects by type with a query
# Usage: search_objects <object_type> '<query_json>'
# Example: search_objects com.palantir.object.person \
#   '{"query":{"type":"eq","field":"com.palantir.property.name:FIRST_NAME","value":"John"}}'
#
# Supported query types: eq, and, or, gte, lte, gt, lt, prefix, exists, not
cmd_search_objects() {
  local obj_type="${1:?Usage: search_objects <object_type> '<query_json>'}"
  local query="${2:?Provide a search query JSON body}"
  do_post "${BASE_URL}/objects/types/${obj_type}/search?preview=true" "${query}"
}

# Resolve two or more objects together
# Usage: resolve_objects <primary_key> <other_primary_key>
cmd_resolve_objects() {
  local pk="${1:?Usage: resolve_objects <primary_key> <other_primary_key>}"
  local other_pk="${2:?Provide the other object's primary key}"
  do_put "${BASE_URL}/objects/${pk}/resolution?resolvedObjectPrimaryKeys=${other_pk}&preview=true"
}

# Search latest observations for a given observation spec
# Usage: search_observations <observation_spec_id> '<query_json>'
# Example: search_observations mySpecId \
#   '{"query":{"time":{"start":"2023-01-01T12:00:00Z","end":"2023-12-31T23:59:59Z"}}}'
cmd_search_observations() {
  local spec_id="${1:?Usage: search_observations <observation_spec_id> '<query_json>'}"
  local query="${2:?Provide a search query JSON body}"
  do_post "${BASE_URL}/observations/latest/${spec_id}/search?preview=true" "${query}"
}

# Raw / escape-hatch: call any Gotham API path directly
# Usage: raw <METHOD> <path> ['<body>']
# Example: raw GET /objects/ri.gotham.111111-0.object-internal.111111
# Example: raw POST /objects/types/com.palantir.object.person/search '{"query":{...}}'
cmd_raw() {
  local method="${1:?Usage: raw <METHOD> <path> ['<body>']}"
  local path="${2:?Provide an API path (e.g. /objects/...)}"
  local body="${3:-}"
  local url="${BASE_URL}${path}"

  log "${method} ${url}"
  if [[ -n "${body}" ]]; then
    curl -sf \
      -X "${method}" \
      -H "${_auth_header}" \
      -H "${_json_header}" \
      "${url}" \
      -d "${body}" | pp
  else
    curl -sf \
      -X "${method}" \
      -H "${_auth_header}" \
      "${url}" | pp
  fi
}

# ---------------------------------------------------------------------------
# Usage / Dispatch
# ---------------------------------------------------------------------------
usage() {
  cat <<'EOF'
Palantir Gotham API Client

Commands:
  get_object          <primary_key>                         Get an object by its primary key
  create_object       <object_type> '<json_body>'           Create a new object
  search_objects      <object_type> '<query_json>'          Search objects with a filter query
  resolve_objects     <primary_key> <other_primary_key>     Resolve two objects together
  search_observations <spec_id> '<query_json>'              Search latest geotime observations
  raw                 <METHOD> <path> ['<body>']            Call any API path directly

Environment variables (required):
  GOTHAM_HOSTNAME     Your Palantir instance hostname
  GOTHAM_TOKEN        Your Bearer authentication token

Examples:
  # Fetch a specific object
  ./gotham_api.sh get_object ri.gotham.111111-0.object-internal.111111

  # Search for people named John who are 24+
  ./gotham_api.sh search_objects com.palantir.object.person \
    '{"query":{"type":"and","value":[{"type":"eq","field":"com.palantir.property.name:FIRST_NAME","value":"John"},{"type":"gte","field":"com.palantir.property.age","value":24}]}}'

  # Create a new person object
  ./gotham_api.sh create_object com.palantir.object.person '{"title":"Anna Smith-Doe"}'

  # Search geotime observations in a time window
  ./gotham_api.sh search_observations mySpecId \
    '{"query":{"time":{"start":"2023-01-01T12:00:00Z","end":"2023-12-31T23:59:59Z"}}}'
EOF
  exit 0
}

main() {
  local cmd="${1:-}"
  shift 2>/dev/null || true

  case "${cmd}" in
    get_object)          cmd_get_object "$@" ;;
    create_object)       cmd_create_object "$@" ;;
    search_objects)      cmd_search_objects "$@" ;;
    resolve_objects)     cmd_resolve_objects "$@" ;;
    search_observations) cmd_search_observations "$@" ;;
    raw)                 cmd_raw "$@" ;;
    -h|--help|help|"")   usage ;;
    *)                   error "Unknown command: ${cmd}. Run with --help for usage." ;;
  esac
}

main "$@"
