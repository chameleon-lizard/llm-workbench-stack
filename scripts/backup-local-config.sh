#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=installer/lib.sh
. "$REPO_ROOT/installer/lib.sh"

CONFIG_FILE=""

usage() {
  cat <<'EOF'
Usage: ./installer/backup-local-config.sh --config ./config.env

Creates a tar.gz backup of local config files and generated service config.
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
ensure_user_dir 0755 "$BACKUP_DIR"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
staging="$(mktemp -d)"
archive="$BACKUP_DIR/llm-workbench-config-$stamp.tar.gz"

copy_if_exists() {
  local src="$1"
  local rel="$2"
  if [[ -e "$src" && -r "$src" ]]; then
    install -D -m 0600 "$src" "$staging/$rel"
  fi
}

copy_if_exists "$CONFIG_FILE" "config/config.env"
copy_if_exists "$REPO_ROOT/components/component-lock.env" "repo/component-lock.env"
copy_if_exists "$LLAMA_SWAP_CONFIG" "runtime/llama-swap/config.yaml"
copy_if_exists "$LOCAL_COMMAND_RUN_MCP_CONFIG" "runtime/local-command-run-mcp/config.json"
copy_if_exists "$MCP_CLIENT_CONFIG" "runtime/mcp/mcp.json"
copy_if_exists "$NGINX_PASSWORD_FILE" "secrets/nginx-basic-auth.txt"

for service in llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service; do
  copy_if_exists "$USER_SYSTEMD_DIR/$service" "systemd-user/$service"
done

if [[ -r "$NGINX_SITE_AVAILABLE" ]]; then
  copy_if_exists "$NGINX_SITE_AVAILABLE" "nginx/llm-workbench"
fi

tar -C "$staging" -czf "$archive" .
chmod 0600 "$archive"
rm -rf "$staging"
log "backup written to $archive"

