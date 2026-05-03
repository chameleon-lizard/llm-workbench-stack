#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=installer/lib.sh
. "$SCRIPT_DIR/lib.sh"

CONFIG_FILE=""
ASSUME_YES="false"
DRY_RUN="false"
KEEP_RUNTIME="false"
KEEP_DOCKER_IMAGE="false"
SKIP_NGINX="false"
STOP_NGINX="false"

usage() {
  cat <<'EOF'
Usage: ./installer/teardown.sh --config ./config.env [options]

Stops and removes orchestrator-generated runtime state so install.sh can be run
again from a clean slate.

What it removes by default:
  - generated systemd user services for the stack
  - generated MCP configs and local-command audit/session state
  - generated llama-swap config
  - generated runtime tree under INSTALL_ROOT
  - nginx workbench site and htpasswd file
  - running local-command Docker session containers
  - local-command sandbox Docker image

What it does not remove:
  - config.env
  - model files
  - LLAMA_SERVER_BIN / llama.cpp builds
  - external component source overrides outside INSTALL_ROOT
  - system packages, Docker, UFW, or SSH

Options:
  --yes                 Do not prompt before teardown.
  --dry-run             Print actions without changing anything.
  --keep-runtime        Do not remove INSTALL_ROOT.
  --keep-docker-image   Do not remove LOCAL_COMMAND_SANDBOX_IMAGE.
  --skip-nginx          Do not remove nginx site/auth files.
  --stop-nginx          Stop nginx after removing the workbench site.
  -h, --help            Show this help.
EOF
}

while (($#)); do
  case "$1" in
    --config)
      CONFIG_FILE="${2:-}"
      shift 2
      ;;
    --yes)
      ASSUME_YES="true"
      shift
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    --keep-runtime)
      KEEP_RUNTIME="true"
      shift
      ;;
    --keep-docker-image)
      KEEP_DOCKER_IMAGE="true"
      shift
      ;;
    --skip-nginx)
      SKIP_NGINX="true"
      shift
      ;;
    --stop-nginx)
      STOP_NGINX="true"
      shift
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

SERVICES=(
  llama-swap.service
  llm-web-interface.service
  web-search-mcp-http.service
  local-command-run-mcp-http.service
)

TEARDOWN_BACKUP_ROOT="${TEARDOWN_BACKUP_ROOT:-$TARGET_HOME/llm-workbench-teardowns}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
TEARDOWN_BACKUP_DIR="$TEARDOWN_BACKUP_ROOT/teardown-$STAMP"

run() {
  if [[ "$DRY_RUN" == "true" ]]; then
    printf '[dry-run] '
    printf '%q ' "$@"
    printf '\n'
  else
    "$@"
  fi
}

run_sudo() {
  if [[ "$DRY_RUN" == "true" ]]; then
    printf '[dry-run] sudo '
    printf '%q ' "$@"
    printf '\n'
  else
    sudo_run "$@"
  fi
}

copy_for_backup() {
  local src="$1"
  local rel="$2"
  [[ -e "$src" ]] || return 0
  if [[ "$DRY_RUN" == "true" ]]; then
    log "would back up $src -> $TEARDOWN_BACKUP_DIR/$rel"
    return 0
  fi
  mkdir -p "$TEARDOWN_BACKUP_DIR/$(dirname "$rel")"
  if [[ -r "$src" ]]; then
    cp -aL "$src" "$TEARDOWN_BACKUP_DIR/$rel"
  else
    sudo_run cp -aL "$src" "$TEARDOWN_BACKUP_DIR/$rel"
    sudo_run chown "$INSTALL_USER:$INSTALL_USER" "$TEARDOWN_BACKUP_DIR/$rel"
  fi
}

remove_path() {
  local path="$1"
  [[ -n "$path" ]] || return 0
  [[ -e "$path" || -L "$path" ]] || return 0
  run rm -rf -- "$path"
}

remove_root_path() {
  local path="$1"
  [[ -n "$path" ]] || return 0
  [[ -e "$path" || -L "$path" ]] || return 0
  run_sudo rm -rf -- "$path"
}

confirm_teardown() {
  [[ "$ASSUME_YES" == "true" || "$DRY_RUN" == "true" ]] && return 0
  cat <<EOF
This will stop and remove the generated LLM Workbench runtime.

Backup will be written to:
  $TEARDOWN_BACKUP_DIR

Runtime root to remove:
  $INSTALL_ROOT

External models and llama.cpp builds will not be removed.
EOF
  printf 'Type "teardown" to continue: '
  read -r reply
  [[ "$reply" == "teardown" ]] || die "teardown cancelled"
}

make_backup() {
  log "creating teardown backup at $TEARDOWN_BACKUP_DIR"
  run mkdir -p "$TEARDOWN_BACKUP_DIR"

  copy_for_backup "$CONFIG_FILE" "config/config.env"
  copy_for_backup "$REPO_ROOT/components/component-lock.env" "repo/component-lock.env"
  copy_for_backup "$LLAMA_SWAP_CONFIG" "runtime/llama-swap/config.yaml"
  copy_for_backup "$LOCAL_COMMAND_RUN_MCP_CONFIG" "runtime/local-command-run-mcp/config.json"
  copy_for_backup "$MCP_CLIENT_CONFIG" "runtime/mcp/mcp.json"
  copy_for_backup "$NGINX_PASSWORD_FILE" "secrets/nginx-basic-auth.txt"
  copy_for_backup "$NGINX_SITE_AVAILABLE" "nginx/llm-workbench"
  copy_for_backup "$NGINX_HTPASSWD_FILE" "nginx/$(basename "$NGINX_HTPASSWD_FILE")"

  local service
  for service in "${SERVICES[@]}"; do
    copy_for_backup "$USER_SYSTEMD_DIR/$service" "systemd-user/$service"
  done

  if [[ "$DRY_RUN" != "true" ]]; then
    systemctl --user status "${SERVICES[@]}" --no-pager >"$TEARDOWN_BACKUP_DIR/user-services-before.txt" 2>&1 || true
    ss -ltnp >"$TEARDOWN_BACKUP_DIR/listeners-before.txt" 2>&1 || true
    docker ps --filter label=local_workspace_agent=true >"$TEARDOWN_BACKUP_DIR/local-command-docker-containers-before.txt" 2>&1 || true
  fi
}

stop_user_services() {
  log "stopping and disabling user services"
  if [[ "$DRY_RUN" == "true" ]]; then
    run systemctl --user disable --now "${SERVICES[@]}"
    run systemctl --user reset-failed "${SERVICES[@]}"
  else
    systemctl --user disable --now "${SERVICES[@]}" || true
    systemctl --user reset-failed "${SERVICES[@]}" || true
  fi
}

remove_user_runtime_files() {
  log "removing generated user units and config files"
  local service
  for service in "${SERVICES[@]}"; do
    remove_path "$USER_SYSTEMD_DIR/$service"
    remove_path "$USER_SYSTEMD_DIR/default.target.wants/$service"
  done
  remove_path "$MCP_CLIENT_CONFIG"
  remove_path "$LOCAL_COMMAND_RUN_MCP_CONFIG"
  remove_path "$LLAMA_SWAP_CONFIG"
  remove_path "$LOCAL_COMMAND_AUDIT_LOG"
  remove_path "$TARGET_HOME/.local/share/local-workspace-agent/docker-sessions.json"
  remove_path "$TARGET_HOME/.local/share/local-workspace-agent/docker-sessions.lock"
  run systemctl --user daemon-reload
}

remove_nginx_runtime_files() {
  [[ "$SKIP_NGINX" == "true" ]] && return 0
  log "removing nginx workbench site and auth file"
  remove_root_path "$NGINX_SITE_ENABLED"
  remove_root_path "$NGINX_SITE_AVAILABLE"
  remove_root_path "$NGINX_HTPASSWD_FILE"
  if [[ "$DRY_RUN" != "true" ]]; then
    if command -v nginx >/dev/null 2>&1; then
      sudo_run nginx -t
    fi
    if systemctl is-active --quiet nginx; then
      if [[ "$STOP_NGINX" == "true" ]]; then
        sudo_run systemctl stop nginx
      else
        sudo_run systemctl reload nginx || sudo_run systemctl restart nginx
      fi
    fi
  else
    log "would test and reload nginx"
  fi
}

remove_docker_runtime() {
  log "removing local-command Docker sessions"
  if [[ "$DRY_RUN" == "true" ]]; then
    printf '[dry-run] docker rm -f $(docker ps -q --filter label=local_workspace_agent=true)\n'
  else
    local ids
    ids="$(docker ps -q --filter label=local_workspace_agent=true 2>/dev/null || true)"
    if [[ -n "$ids" ]]; then
      # shellcheck disable=SC2086
      docker rm -f $ids
    fi
  fi

  if [[ "$KEEP_DOCKER_IMAGE" == "true" ]]; then
    return 0
  fi
  log "removing sandbox Docker image $LOCAL_COMMAND_SANDBOX_IMAGE"
  if [[ "$DRY_RUN" == "true" ]]; then
    printf '[dry-run] docker image rm %q\n' "$LOCAL_COMMAND_SANDBOX_IMAGE"
  else
    docker image rm "$LOCAL_COMMAND_SANDBOX_IMAGE" >/dev/null 2>&1 || true
  fi
}

remove_install_root() {
  [[ "$KEEP_RUNTIME" == "true" ]] && return 0
  if [[ -z "$INSTALL_ROOT" || "$INSTALL_ROOT" == "/" || "$INSTALL_ROOT" == "$TARGET_HOME" ]]; then
    die "refusing to remove unsafe INSTALL_ROOT: $INSTALL_ROOT"
  fi
  case "$INSTALL_ROOT" in
    "$TARGET_HOME"/*|/opt/llm-workbench-stack|/opt/llm-workbench-runtime)
      log "removing install runtime root $INSTALL_ROOT"
      remove_path "$INSTALL_ROOT"
      ;;
    *)
      die "refusing to remove unexpected INSTALL_ROOT: $INSTALL_ROOT"
      ;;
  esac
}

write_report() {
  [[ "$DRY_RUN" == "true" ]] && return 0
  cat >"$TEARDOWN_BACKUP_DIR/TEARDOWN_REPORT.md" <<EOF
# LLM Workbench Teardown Report

Timestamp: $STAMP

Removed generated runtime for:

- INSTALL_ROOT: $INSTALL_ROOT
- systemd user units: ${SERVICES[*]}
- MCP config: $MCP_CLIENT_CONFIG
- local-command config: $LOCAL_COMMAND_RUN_MCP_CONFIG
- nginx site: $NGINX_SITE_AVAILABLE
- nginx auth file: $NGINX_HTPASSWD_FILE
- sandbox image: $LOCAL_COMMAND_SANDBOX_IMAGE

Not removed:

- config.env
- model files under MODEL_DIR
- LLAMA_SERVER_BIN
- system packages
- Docker, UFW, SSH

Reinstall with:

\`\`\`bash
cd $REPO_ROOT
./installer/install.sh --config $CONFIG_FILE
\`\`\`
EOF
}

main() {
  confirm_teardown
  make_backup
  stop_user_services
  remove_user_runtime_files
  remove_nginx_runtime_files
  remove_docker_runtime
  remove_install_root
  write_report
  log "teardown complete"
  log "backup directory: $TEARDOWN_BACKUP_DIR"
}

main "$@"
