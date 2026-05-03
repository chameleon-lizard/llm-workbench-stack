#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=installer/lib.sh
. "$REPO_ROOT/installer/lib.sh"

CONFIG_FILE=""

usage() {
  cat <<'EOF'
Usage: ./installer/verify.sh --config ./config.env

Runs static and runtime checks for an installed LLM Workbench stack.
EOF
}

while (($#)); do
  case "$1" in
    --config)
      CONFIG_FILE="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
done

[[ -n "$CONFIG_FILE" ]] || die "--config is required"
CONFIG_FILE="$(abs_path "$CONFIG_FILE")"
load_stack_config "$CONFIG_FILE"

FAILURES=0

pass() {
  printf 'ok - %s\n' "$1"
}

fail() {
  printf 'not ok - %s\n' "$1" >&2
  FAILURES=$((FAILURES + 1))
}

check() {
  local label="$1"
  shift
  if "$@" >/tmp/llm-workbench-verify.out 2>/tmp/llm-workbench-verify.err; then
    pass "$label"
  else
    fail "$label"
    sed 's/^/  stderr: /' /tmp/llm-workbench-verify.err >&2
    sed 's/^/  stdout: /' /tmp/llm-workbench-verify.out >&2
  fi
}

check_shell() {
  local label="$1"
  local command="$2"
  if bash -c "$command" >/tmp/llm-workbench-verify.out 2>/tmp/llm-workbench-verify.err; then
    pass "$label"
  else
    fail "$label"
    sed 's/^/  stderr: /' /tmp/llm-workbench-verify.err >&2
    sed 's/^/  stdout: /' /tmp/llm-workbench-verify.out >&2
  fi
}

http_code() {
  curl -sS -o /dev/null -w '%{http_code}' "$@"
}

validate_stack_config >/tmp/llm-workbench-verify.out 2>/tmp/llm-workbench-verify.err && pass "config and model paths" || {
  fail "config and model paths"
  sed 's/^/  /' /tmp/llm-workbench-verify.err >&2
}

check_shell "bash syntax" "find '$REPO_ROOT/installer' '$REPO_ROOT/scripts' -name '*.sh' -print0 | xargs -0 -n1 bash -n"
if command -v shellcheck >/dev/null 2>&1; then
  check_shell "shellcheck" "shellcheck '$REPO_ROOT'/installer/*.sh '$REPO_ROOT'/scripts/*.sh"
else
  warn "shellcheck not installed; skipping shellcheck"
fi

if command -v systemd-analyze >/dev/null 2>&1; then
  check_shell "systemd user unit verification" "systemd-analyze --user verify '$USER_SYSTEMD_DIR'/llama-swap.service '$USER_SYSTEMD_DIR'/llm-web-interface.service '$USER_SYSTEMD_DIR'/web-search-mcp-http.service '$USER_SYSTEMD_DIR'/local-command-run-mcp-http.service"
else
  warn "systemd-analyze not installed; skipping user unit verification"
fi

if command -v nginx >/dev/null 2>&1; then
  check "nginx config" sudo_run nginx -t
else
  fail "nginx command exists"
fi

for service in llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service; do
  check "$service enabled" systemctl --user is-enabled "$service"
  check "$service active" systemctl --user is-active "$service"
done

check_shell "llm web UI loopback" "curl -fsS 'http://127.0.0.1:$LLM_WEB_PORT/' >/dev/null"
check_shell "llama-swap health" "curl -fsS 'http://127.0.0.1:$LLAMA_SWAP_PORT/health' >/dev/null"
check_shell "web-search MCP health" "curl -fsS 'http://127.0.0.1:$WEB_SEARCH_MCP_PORT/healthz' >/dev/null"
check_shell "local-command-run MCP health" "curl -fsS 'http://127.0.0.1:$LOCAL_COMMAND_RUN_MCP_PORT/healthz' >/dev/null"

unauth="$(http_code "http://127.0.0.1/" || true)"
if [[ "$unauth" == "401" ]]; then
  pass "nginx unauthenticated / returns 401"
else
  fail "nginx unauthenticated / returns 401 (got ${unauth:-curl-error})"
fi

if [[ -f "$NGINX_PASSWORD_FILE" ]]; then
  password="$(awk -F= '$1 == "password" {print substr($0, index($0, "=") + 1)}' "$NGINX_PASSWORD_FILE")"
  auth_code="$(http_code -u "$NGINX_BASIC_AUTH_USER:$password" "http://127.0.0.1/" || true)"
  if [[ "$auth_code" == "200" ]]; then
    pass "nginx authenticated / returns 200"
  else
    fail "nginx authenticated / returns 200 (got ${auth_code:-curl-error})"
  fi
  models_code="$(http_code -u "$NGINX_BASIC_AUTH_USER:$password" "http://127.0.0.1/api/v1/models" || true)"
  if [[ "$models_code" == "200" ]]; then
    pass "nginx authenticated /api/v1/models returns 200"
  else
    fail "nginx authenticated /api/v1/models returns 200 (got ${models_code:-curl-error})"
  fi
else
  fail "nginx password file exists at $NGINX_PASSWORD_FILE"
fi

if command -v ss >/dev/null 2>&1; then
  for port in "$LLM_WEB_PORT" "$LLAMA_SWAP_PORT" "$WEB_SEARCH_MCP_PORT" "$LOCAL_COMMAND_RUN_MCP_PORT"; do
    check_shell "port $port has no wildcard listener" "! ss -ltn | awk '{print \$4}' | grep -E '(^0\\.0\\.0\\.0:|^\\[::\\]:)$port$'"
    check_shell "port $port has loopback listener" "ss -ltn | awk '{print \$4}' | grep -E '^(127\\.0\\.0\\.1|\\[::1\\]):$port$' >/dev/null"
  done
else
  warn "ss not installed; skipping bind check"
fi

rm -f /tmp/llm-workbench-verify.out /tmp/llm-workbench-verify.err

if ((FAILURES > 0)); then
  printf '\n%d verification check(s) failed.\n' "$FAILURES" >&2
  exit 1
fi

printf '\nAll verification checks passed.\n'
