#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=installer/lib.sh
. "$REPO_ROOT/installer/lib.sh"

CONFIG_FILE=""

usage() {
  cat <<'EOF'
Usage: ./scripts/status.sh --config ./config.env

Prints service, port, and URL status for the stack.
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

printf 'Runtime root: %s\n' "$INSTALL_ROOT"
printf 'LAN URL: http://%s/\n' "$PUBLIC_HOST_OR_IP"
printf 'API URL: http://%s/api/v1\n' "$PUBLIC_HOST_OR_IP"
printf 'MCP web-search URL: http://%s/mcp/web-search\n' "$PUBLIC_HOST_OR_IP"
printf 'MCP local-command-run URL: http://%s/mcp/local-command-run\n\n' "$PUBLIC_HOST_OR_IP"

printf 'User services:\n'
for service in llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service; do
  printf '  %-36s enabled=%-8s active=%s\n' \
    "$service" \
    "$(systemctl --user is-enabled "$service" 2>/dev/null || true)" \
    "$(systemctl --user is-active "$service" 2>/dev/null || true)"
done

printf '\nSystem services:\n'
for service in nginx ufw docker containerd ssh.socket; do
  printf '  %-12s %s\n' "$service" "$(systemctl is-active "$service" 2>/dev/null || true)"
done

if command -v ss >/dev/null 2>&1; then
  printf '\nListeners:\n'
  ss -ltn | awk 'NR == 1 || $4 ~ /:('"$LLM_WEB_PORT"'|'"$LLAMA_SWAP_PORT"'|'"$WEB_SEARCH_MCP_PORT"'|'"$LOCAL_COMMAND_RUN_MCP_PORT"'|80|22)$/'
fi

