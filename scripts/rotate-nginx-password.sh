#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=installer/lib.sh
. "$REPO_ROOT/installer/lib.sh"

CONFIG_FILE=""
NEW_PASSWORD=""

usage() {
  cat <<'EOF'
Usage: ./scripts/rotate-nginx-password.sh --config ./config.env [--password VALUE]

Generates or sets a new nginx Basic auth password and reloads nginx.
EOF
}

while (($#)); do
  case "$1" in
    --config)
      CONFIG_FILE="${2:-}"
      shift 2
      ;;
    --password)
      NEW_PASSWORD="${2:-}"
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

if [[ -n "$NEW_PASSWORD" ]]; then
  NGINX_BASIC_AUTH_PASSWORD="$NEW_PASSWORD"
else
  NGINX_BASIC_AUTH_PASSWORD=""
  rm -f "$NGINX_PASSWORD_FILE"
fi
export NGINX_BASIC_AUTH_PASSWORD

ensure_user_dir 0700 "$SECRETS_DIR"
install_nginx_password
sudo_run nginx -t
sudo_run systemctl reload nginx
log "nginx password rotated; credential file: $NGINX_PASSWORD_FILE"

