#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=installer/lib.sh
. "$SCRIPT_DIR/lib.sh"

CONFIG_FILE=""
SKIP_SYSTEM_PACKAGES="false"
SKIP_UFW="false"
SKIP_START="false"
HARDEN_SSH="false"
ASSUME_YES="false"

usage() {
  cat <<'EOF'
Usage: ./installer/install.sh --config ./config.env [options]

Options:
  --skip-system-packages   Do not install apt packages.
  --skip-ufw               Do not configure UFW.
  --skip-start             Render/install files but do not start services.
  --harden-ssh             Offer SSH password-login hardening.
  --yes                    Non-interactive confirmation for supported prompts.
  -h, --help               Show this help.
EOF
}

while (($#)); do
  case "$1" in
    --config)
      CONFIG_FILE="${2:-}"
      shift 2
      ;;
    --skip-system-packages)
      SKIP_SYSTEM_PACKAGES="true"
      shift
      ;;
    --skip-ufw)
      SKIP_UFW="true"
      shift
      ;;
    --skip-start)
      SKIP_START="true"
      shift
      ;;
    --harden-ssh)
      HARDEN_SSH="true"
      shift
      ;;
    --yes)
      ASSUME_YES="true"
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

install_system_packages() {
  if [[ "$SKIP_SYSTEM_PACKAGES" == "true" ]]; then
    log "skipping apt package installation"
    return 0
  fi
  if [[ "$(id -u)" -ne 0 ]]; then
    require_cmd sudo
  fi
  require_cmd apt-get
  log "installing system packages"
  sudo_run apt-get update
  sudo_run apt-get install -y \
    apache2-utils \
    ca-certificates \
    containerd \
    curl \
    docker.io \
    git \
    nginx \
    openssl \
    python3 \
    python3-venv \
    tar \
    ufw
}

preflight() {
  is_debian_family || die "v1 supports Ubuntu/Debian-family systems only"
  require_cmd bash
  require_cmd curl
  require_cmd git
  require_cmd install
  require_cmd python3
  require_cmd sha256sum
  if [[ "$(id -u)" -ne 0 ]]; then
    require_cmd sudo
  fi
  require_cmd systemctl
  require_cmd loginctl
  require_cmd nginx
  require_cmd tar
  require_cmd htpasswd
  if [[ "$SKIP_UFW" != "true" ]]; then
    require_cmd ufw
  fi
  if [[ "$BUILD_DOCKER_SANDBOX" == "true" ]]; then
    require_cmd docker
  fi
  [[ -n "$NODE_BIN" && -x "$NODE_BIN" ]] || die "node is required; install Node.js and set NODE_BIN if needed"
  [[ -n "$NPM_BIN" && -x "$NPM_BIN" ]] || die "npm is required; install npm and set NPM_BIN if needed"
  validate_stack_config
}

install_components() {
  install_or_update_git_component "LLM_WEB_INTERFACE" "$LLM_WEB_INTERFACE_REPO" "$LLM_WEB_INTERFACE_REF" "$LLM_WEB_INTERFACE_DIR" "${LLM_WEB_INTERFACE_SOURCE_DIR:-}"
  install_or_update_git_component "WEB_SEARCH_MCP" "$WEB_SEARCH_MCP_REPO" "$WEB_SEARCH_MCP_REF" "$WEB_SEARCH_MCP_DIR" "${WEB_SEARCH_MCP_SOURCE_DIR:-}"
  install_or_update_git_component "LOCAL_COMMAND_RUN_MCP" "$LOCAL_COMMAND_RUN_MCP_REPO" "$LOCAL_COMMAND_RUN_MCP_REF" "$LOCAL_COMMAND_RUN_MCP_DIR" "${LOCAL_COMMAND_RUN_MCP_SOURCE_DIR:-}"

  if [[ -f "$LLM_WEB_INTERFACE_DIR/package.json" ]]; then
    log "llm-web-interface: installing npm dependencies"
    (cd "$LLM_WEB_INTERFACE_DIR" && "$NPM_BIN" ci)
  fi

  log "web-search-mcp: installing npm dependencies and building"
  (cd "$WEB_SEARCH_MCP_DIR" && "$NPM_BIN" ci && "$NPM_BIN" run build)
  if [[ "$INSTALL_PLAYWRIGHT_BROWSERS" == "true" ]]; then
    (cd "$WEB_SEARCH_MCP_DIR" && "$NPM_BIN" exec -- playwright install chromium firefox)
  fi

  log "supergateway: installing pinned version $SUPERGATEWAY_VERSION"
  "$NPM_BIN" install --prefix "$NODE_TOOLS_DIR" "supergateway@$SUPERGATEWAY_VERSION"
  patch_supergateway_loopback_bind

  install_llama_swap_binary
}

build_sandbox() {
  [[ "$BUILD_DOCKER_SANDBOX" == "true" ]] || return 0
  [[ -f "$LOCAL_COMMAND_RUN_MCP_DIR/Dockerfile.sandbox" ]] || die "Dockerfile.sandbox not found: $LOCAL_COMMAND_RUN_MCP_DIR"
  log "docker: enabling service and building sandbox image $LOCAL_COMMAND_SANDBOX_IMAGE"
  sudo_run systemctl enable --now containerd
  sudo_run systemctl enable --now docker
  sudo_run usermod -aG docker "$INSTALL_USER"
  if docker ps >/dev/null 2>&1; then
    docker build -t "$LOCAL_COMMAND_SANDBOX_IMAGE" -f "$LOCAL_COMMAND_RUN_MCP_DIR/Dockerfile.sandbox" "$LOCAL_COMMAND_RUN_MCP_DIR"
  else
    sudo_run docker build -t "$LOCAL_COMMAND_SANDBOX_IMAGE" -f "$LOCAL_COMMAND_RUN_MCP_DIR/Dockerfile.sandbox" "$LOCAL_COMMAND_RUN_MCP_DIR"
  fi
}

configure_user_services() {
  log "enabling linger for $INSTALL_USER"
  sudo_run loginctl enable-linger "$INSTALL_USER"
  systemctl --user daemon-reload
  if [[ "$SKIP_START" == "true" ]]; then
    systemctl --user enable llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service
  else
    systemctl --user enable llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service
    systemctl --user restart llama-swap.service llm-web-interface.service web-search-mcp-http.service local-command-run-mcp-http.service
  fi
}

configure_nginx() {
  log "configuring nginx reverse proxy"
  render_nginx_site
  sudo_run nginx -t
  if [[ "$SKIP_START" != "true" ]]; then
    sudo_run systemctl enable --now nginx
    sudo_run systemctl reload nginx
  fi
}

configure_ufw() {
  if [[ "$SKIP_UFW" == "true" ]]; then
    log "skipping UFW configuration"
    return 0
  fi
  [[ -n "$LAN_CIDR" ]] || die "LAN_CIDR is required unless --skip-ufw is used"
  log "configuring UFW LAN allowlist for $LAN_CIDR"
  sudo_run ufw default deny incoming
  sudo_run ufw default allow outgoing
  sudo_run ufw allow from "$LAN_CIDR" to any port 22 proto tcp
  sudo_run ufw allow from "$LAN_CIDR" to any port 80 proto tcp
  sudo_run ufw --force enable
}

configure_ssh_hardening() {
  [[ "$HARDEN_SSH" == "true" ]] || return 0
  if [[ "$ASSUME_YES" != "true" ]]; then
    printf 'Disable SSH password authentication? Ensure key login works first. Type "yes" to continue: '
    read -r reply
    [[ "$reply" == "yes" ]] || die "SSH hardening cancelled"
  fi
  local tmp
  tmp="$(mktemp)"
  cat >"$tmp" <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin prohibit-password
EOF
  sudo_run install -D -m 0644 "$tmp" /etc/ssh/sshd_config.d/99-llm-workbench-hardening.conf
  rm -f "$tmp"
  sudo_run sshd -t
  sudo_run systemctl reload ssh.service 2>/dev/null || sudo_run systemctl reload ssh.socket 2>/dev/null || true
}

main() {
  is_debian_family || die "v1 supports Ubuntu/Debian-family systems only"
  install_system_packages
  preflight
  ensure_layout
  install_components
  build_sandbox
  render_runtime_templates
  configure_user_services
  configure_nginx
  configure_ufw
  configure_ssh_hardening
  log "install complete"
  log "nginx Basic auth credential file: $NGINX_PASSWORD_FILE"
  log "LAN URL: http://$PUBLIC_HOST_OR_IP/"
}

main "$@"
