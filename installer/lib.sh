#!/usr/bin/env bash

log() {
  printf '[llm-workbench-stack] %s\n' "$*"
}

warn() {
  printf '[llm-workbench-stack] warning: %s\n' "$*" >&2
}

die() {
  printf '[llm-workbench-stack] error: %s\n' "$*" >&2
  exit 1
}

repo_root_from() {
  local here
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  printf '%s\n' "$here"
}

sudo_run() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

require_cmd() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
}

is_debian_family() {
  [[ -r /etc/os-release ]] || return 1
  # shellcheck disable=SC1091
  . /etc/os-release
  case " ${ID:-} ${ID_LIKE:-} " in
    *" ubuntu "*|*" debian "*) return 0 ;;
    *) return 1 ;;
  esac
}

abs_path() {
  local path="$1"
  if [[ "$path" = /* ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  printf '%s/%s\n' "$(pwd)" "$path"
}

load_stack_config() {
  local config_file="$1"
  REPO_ROOT="${REPO_ROOT:-$(repo_root_from)}"
  COMPONENT_LOCK_FILE="${COMPONENT_LOCK_FILE:-$REPO_ROOT/components/component-lock.env}"

  [[ -r "$COMPONENT_LOCK_FILE" ]] || die "component lock file not readable: $COMPONENT_LOCK_FILE"
  [[ -r "$config_file" ]] || die "config file not readable: $config_file"

  # shellcheck disable=SC1090
  . "$COMPONENT_LOCK_FILE"
  # shellcheck disable=SC1090
  . "$config_file"

  INSTALL_USER="${INSTALL_USER:-$(id -un)}"
  [[ "$INSTALL_USER" == "$(id -un)" ]] || die "run installer as INSTALL_USER ($INSTALL_USER); current user is $(id -un)"

  TARGET_HOME="${TARGET_HOME:-$HOME}"
  INSTALL_ROOT="${INSTALL_ROOT:-$TARGET_HOME/llm-workbench-runtime}"
  INSTALL_ROOT="${INSTALL_ROOT%/}"
  BIN_DIR="${BIN_DIR:-$INSTALL_ROOT/bin}"
  COMPONENTS_DIR="${COMPONENTS_DIR:-$INSTALL_ROOT/components}"
  NODE_TOOLS_DIR="${NODE_TOOLS_DIR:-$INSTALL_ROOT/node-tools}"
  SECRETS_DIR="${SECRETS_DIR:-$INSTALL_ROOT/secrets}"
  BACKUP_DIR="${BACKUP_DIR:-$INSTALL_ROOT/backups}"

  LLM_WEB_PORT="${LLM_WEB_PORT:-5173}"
  LLAMA_SWAP_PORT="${LLAMA_SWAP_PORT:-9292}"
  WEB_SEARCH_MCP_PORT="${WEB_SEARCH_MCP_PORT:-8765}"
  LOCAL_COMMAND_RUN_MCP_PORT="${LOCAL_COMMAND_RUN_MCP_PORT:-8766}"

  LLM_WEB_INTERFACE_DIR="${LLM_WEB_INTERFACE_SOURCE_DIR:-$COMPONENTS_DIR/llm-web-interface}"
  WEB_SEARCH_MCP_DIR="${WEB_SEARCH_MCP_SOURCE_DIR:-$COMPONENTS_DIR/web-search-mcp}"
  LOCAL_COMMAND_RUN_MCP_DIR="${LOCAL_COMMAND_RUN_MCP_SOURCE_DIR:-$COMPONENTS_DIR/local-command-run-mcp}"

  LLAMA_SWAP_CONFIG_DIR="${LLAMA_SWAP_CONFIG_DIR:-$INSTALL_ROOT/llama-swap}"
  LLAMA_SWAP_CONFIG="${LLAMA_SWAP_CONFIG:-$LLAMA_SWAP_CONFIG_DIR/config.yaml}"
  LLAMA_SWAP_BIN="${LLAMA_SWAP_BIN:-$BIN_DIR/llama-swap}"

  NODE_BIN="${NODE_BIN:-$(command -v node || true)}"
  NPM_BIN="${NPM_BIN:-$(command -v npm || true)}"
  NODE_BIN_DIR="${NODE_BIN_DIR:-}"
  if [[ -n "$NODE_BIN" && -z "$NODE_BIN_DIR" ]]; then
    NODE_BIN_DIR="$(dirname "$NODE_BIN")"
  fi
  SUPERGATEWAY_BIN="${SUPERGATEWAY_BIN:-$NODE_TOOLS_DIR/node_modules/.bin/supergateway}"

  WEB_SEARCH_MCP_BIN="${WEB_SEARCH_MCP_BIN:-$BIN_DIR/web-search-mcp}"
  LOCAL_COMMAND_RUN_MCP_BIN="${LOCAL_COMMAND_RUN_MCP_BIN:-$BIN_DIR/local-command-run-mcp}"
  LOCAL_COMMAND_SANDBOX_IMAGE="${LOCAL_COMMAND_SANDBOX_IMAGE:-local-agent-runner:latest}"
  LOCAL_COMMAND_WORKSPACE_ROOT="${LOCAL_COMMAND_WORKSPACE_ROOT:-$LOCAL_COMMAND_RUN_MCP_DIR}"
  LOCAL_COMMAND_RUN_MCP_CONFIG="${LOCAL_COMMAND_RUN_MCP_CONFIG:-$TARGET_HOME/.config/local-command-run-mcp/config.json}"
  LOCAL_COMMAND_AUDIT_LOG="${LOCAL_COMMAND_AUDIT_LOG:-$TARGET_HOME/.local/share/local-workspace-agent/audit.jsonl}"
  MCP_CLIENT_CONFIG="${MCP_CLIENT_CONFIG:-$TARGET_HOME/.config/mcp/mcp.json}"

  USER_SYSTEMD_DIR="${USER_SYSTEMD_DIR:-$TARGET_HOME/.config/systemd/user}"
  NGINX_SITE_AVAILABLE="${NGINX_SITE_AVAILABLE:-/etc/nginx/sites-available/llm-workbench}"
  NGINX_SITE_ENABLED="${NGINX_SITE_ENABLED:-/etc/nginx/sites-enabled/llm-workbench}"
  NGINX_HTPASSWD_FILE="${NGINX_HTPASSWD_FILE:-/etc/nginx/.htpasswd-llm-workbench}"
  NGINX_GROUP="${NGINX_GROUP:-www-data}"
  NGINX_PASSWORD_FILE="${NGINX_PASSWORD_FILE:-$SECRETS_DIR/nginx-basic-auth.txt}"
  NGINX_BASIC_AUTH_USER="${NGINX_BASIC_AUTH_USER:-llm}"

  PUBLIC_HOST_OR_IP="${PUBLIC_HOST_OR_IP:-127.0.0.1}"
  LAN_CIDR="${LAN_CIDR:-}"
  INSTALL_PLAYWRIGHT_BROWSERS="${INSTALL_PLAYWRIGHT_BROWSERS:-true}"
  BUILD_DOCKER_SANDBOX="${BUILD_DOCKER_SANDBOX:-true}"

  LLAMA_SERVER_BIN="${LLAMA_SERVER_BIN:-}"
  MODEL_DIR="${MODEL_DIR:-}"
  MODEL_COUNT="${MODEL_COUNT:-0}"
  LLAMA_SERVER_BIN_DIR=""
  if [[ -n "$LLAMA_SERVER_BIN" ]]; then
    LLAMA_SERVER_BIN_DIR="$(dirname "$LLAMA_SERVER_BIN")"
  fi

  export REPO_ROOT INSTALL_ROOT BIN_DIR COMPONENTS_DIR NODE_TOOLS_DIR SECRETS_DIR BACKUP_DIR
  export LLM_WEB_PORT LLAMA_SWAP_PORT WEB_SEARCH_MCP_PORT LOCAL_COMMAND_RUN_MCP_PORT
  export LLM_WEB_INTERFACE_DIR WEB_SEARCH_MCP_DIR LOCAL_COMMAND_RUN_MCP_DIR
  export LLAMA_SWAP_CONFIG_DIR LLAMA_SWAP_CONFIG LLAMA_SWAP_BIN LLAMA_SERVER_BIN LLAMA_SERVER_BIN_DIR
  export NODE_BIN NODE_BIN_DIR NPM_BIN SUPERGATEWAY_BIN WEB_SEARCH_MCP_BIN LOCAL_COMMAND_RUN_MCP_BIN
  export LOCAL_COMMAND_SANDBOX_IMAGE LOCAL_COMMAND_WORKSPACE_ROOT LOCAL_COMMAND_RUN_MCP_CONFIG LOCAL_COMMAND_AUDIT_LOG
  export MCP_CLIENT_CONFIG USER_SYSTEMD_DIR NGINX_SITE_AVAILABLE NGINX_SITE_ENABLED NGINX_HTPASSWD_FILE NGINX_GROUP
  export NGINX_PASSWORD_FILE NGINX_BASIC_AUTH_USER PUBLIC_HOST_OR_IP LAN_CIDR MODEL_DIR
}

model_value() {
  local index="$1"
  local field="$2"
  local var="MODEL_${index}_${field}"
  printf '%s\n' "${!var-}"
}

model_file_path() {
  local index="$1"
  local explicit filename
  explicit="$(model_value "$index" MODEL_PATH)"
  if [[ -n "$explicit" ]]; then
    printf '%s\n' "$explicit"
    return 0
  fi
  filename="$(model_value "$index" FILENAME)"
  [[ -n "$filename" ]] || return 1
  printf '%s/%s\n' "$MODEL_DIR" "$filename"
}

model_mmproj_path() {
  local index="$1"
  local explicit filename
  explicit="$(model_value "$index" MMPROJ_PATH)"
  if [[ -n "$explicit" ]]; then
    printf '%s\n' "$explicit"
    return 0
  fi
  filename="$(model_value "$index" MMPROJ_FILENAME)"
  [[ -n "$filename" ]] || return 1
  printf '%s/%s\n' "$MODEL_DIR" "$filename"
}

shell_quote() {
  local quoted
  printf -v quoted '%q' "$1"
  printf '%s\n' "$quoted"
}

validate_stack_config() {
  [[ -n "$LLAMA_SERVER_BIN" ]] || die "LLAMA_SERVER_BIN is required"
  [[ -x "$LLAMA_SERVER_BIN" ]] || die "LLAMA_SERVER_BIN is not executable: $LLAMA_SERVER_BIN"
  [[ -n "$MODEL_DIR" ]] || die "MODEL_DIR is required"
  [[ -d "$MODEL_DIR" ]] || die "MODEL_DIR does not exist: $MODEL_DIR"
  [[ "$MODEL_COUNT" =~ ^[0-9]+$ ]] || die "MODEL_COUNT must be an integer"
  (( MODEL_COUNT > 0 )) || die "at least one model must be configured"

  local i alias context args model_path mmproj_path
  for ((i = 1; i <= MODEL_COUNT; i++)); do
    alias="$(model_value "$i" ALIAS)"
    context="$(model_value "$i" CONTEXT)"
    args="$(model_value "$i" ARGS)"
    [[ -n "$alias" ]] || die "MODEL_${i}_ALIAS is required"
    [[ "$context" =~ ^[0-9]+$ ]] || die "MODEL_${i}_CONTEXT must be an integer"
    [[ -n "$args" ]] || warn "MODEL_${i}_ARGS is empty"
    model_path="$(model_file_path "$i")" || die "MODEL_${i}_FILENAME or MODEL_${i}_MODEL_PATH is required"
    [[ -f "$model_path" ]] || die "model file not found for $alias: $model_path"
    if mmproj_path="$(model_mmproj_path "$i")"; then
      [[ -f "$mmproj_path" ]] || die "mmproj file not found for $alias: $mmproj_path"
    fi
  done
}

ensure_user_dir() {
  local mode="$1"
  local dir="$2"
  if install -d -m "$mode" "$dir" 2>/dev/null; then
    return 0
  fi
  sudo_run install -d -o "$INSTALL_USER" -g "$INSTALL_USER" -m "$mode" "$dir"
}

ensure_layout() {
  ensure_user_dir 0755 "$INSTALL_ROOT"
  ensure_user_dir 0755 "$BIN_DIR"
  ensure_user_dir 0755 "$COMPONENTS_DIR"
  ensure_user_dir 0755 "$NODE_TOOLS_DIR"
  ensure_user_dir 0700 "$SECRETS_DIR"
  ensure_user_dir 0755 "$BACKUP_DIR"
  ensure_user_dir 0755 "$LLAMA_SWAP_CONFIG_DIR"
  ensure_user_dir 0755 "$USER_SYSTEMD_DIR"
  ensure_user_dir 0755 "$(dirname "$LOCAL_COMMAND_RUN_MCP_CONFIG")"
  ensure_user_dir 0755 "$(dirname "$MCP_CLIENT_CONFIG")"
  ensure_user_dir 0755 "$(dirname "$LOCAL_COMMAND_AUDIT_LOG")"
}

render_template_to_file() {
  local src="$1"
  local dest="$2"
  local mode="${3:-0644}"
  local tmp
  tmp="$(mktemp)"
  python3 - "$src" >"$tmp" <<'PY'
import os
import re
import sys

src = sys.argv[1]
text = open(src, encoding="utf-8").read()

def repl(match):
    key = match.group(1)
    if key not in os.environ:
        raise SystemExit(f"missing template variable: {key}")
    return os.environ[key]

sys.stdout.write(re.sub(r"\{\{([A-Z0-9_]+)\}\}", repl, text))
PY
  install -D -m "$mode" "$tmp" "$dest"
  rm -f "$tmp"
}

render_template_to_root_file() {
  local src="$1"
  local dest="$2"
  local mode="${3:-0644}"
  local tmp
  tmp="$(mktemp)"
  python3 - "$src" >"$tmp" <<'PY'
import os
import re
import sys

src = sys.argv[1]
text = open(src, encoding="utf-8").read()

def repl(match):
    key = match.group(1)
    if key not in os.environ:
        raise SystemExit(f"missing template variable: {key}")
    return os.environ[key]

sys.stdout.write(re.sub(r"\{\{([A-Z0-9_]+)\}\}", repl, text))
PY
  if [[ -e "$dest" ]]; then
    sudo_run cp -a "$dest" "$dest.bak.$(date -u +%Y%m%dT%H%M%SZ)"
  fi
  sudo_run install -D -m "$mode" "$tmp" "$dest"
  rm -f "$tmp"
}

install_or_update_git_component() {
  local name="$1"
  local repo="$2"
  local ref="$3"
  local dest="$4"
  local source_dir="${5:-}"

  if [[ -n "$source_dir" ]]; then
    [[ -d "$source_dir" ]] || die "$name source dir does not exist: $source_dir"
    log "$name: using local source dir $source_dir"
    return 0
  fi

  [[ -n "$repo" ]] || die "$name repo is empty"
  [[ -n "$ref" ]] || die "$name ref is empty"
  [[ "$ref" != REPLACE_WITH_PINNED_COMMIT ]] || die "$name ref is still a placeholder; publish/pin the component or set ${name}_SOURCE_DIR"

  if [[ ! -d "$dest/.git" ]]; then
    log "$name: cloning $repo"
    git clone "$repo" "$dest"
  fi

  if [[ -n "$(git -C "$dest" status --porcelain)" ]]; then
    die "$name checkout has local changes: $dest"
  fi

  log "$name: checking out $ref"
  git -C "$dest" fetch --tags origin
  git -C "$dest" checkout --detach "$ref"
}

install_llama_swap_binary() {
  if [[ -x "$LLAMA_SWAP_BIN" ]]; then
    log "llama-swap: using existing binary $LLAMA_SWAP_BIN"
    return 0
  fi

  local arch url sha archive tmpdir found
  case "$(uname -m)" in
    x86_64|amd64)
      arch="amd64"
      url="${LLAMA_SWAP_LINUX_AMD64_URL:-}"
      sha="${LLAMA_SWAP_LINUX_AMD64_SHA256:-}"
      ;;
    aarch64|arm64)
      arch="arm64"
      url="${LLAMA_SWAP_LINUX_ARM64_URL:-}"
      sha="${LLAMA_SWAP_LINUX_ARM64_SHA256:-}"
      ;;
    *)
      die "unsupported architecture for llama-swap binary: $(uname -m)"
      ;;
  esac

  [[ -n "$url" && -n "$sha" ]] || die "missing llama-swap URL/SHA for linux_$arch"
  archive="$(mktemp)"
  tmpdir="$(mktemp -d)"
  log "llama-swap: downloading pinned release $LLAMA_SWAP_VERSION for linux_$arch"
  curl -fsSL "$url" -o "$archive"
  printf '%s  %s\n' "$sha" "$archive" | sha256sum -c -
  tar -xzf "$archive" -C "$tmpdir"
  found="$(find "$tmpdir" -type f -name llama-swap -print -quit)"
  [[ -n "$found" ]] || die "llama-swap binary not found in release archive"
  install -m 0755 "$found" "$BIN_DIR/llama-swap"
  rm -rf "$tmpdir" "$archive"
  LLAMA_SWAP_BIN="$BIN_DIR/llama-swap"
  export LLAMA_SWAP_BIN
}

patch_supergateway_loopback_bind() {
  local package_dir="$NODE_TOOLS_DIR/node_modules/supergateway"
  [[ -d "$package_dir" ]] || die "supergateway package not found at $package_dir"
  log "supergateway: forcing HTTP listeners to 127.0.0.1"
  python3 - "$package_dir" <<'PY'
from pathlib import Path
import sys

package_dir = Path(sys.argv[1])
files = [
    package_dir / "dist/gateways/stdioToStatefulStreamableHttp.js",
    package_dir / "dist/gateways/stdioToStatelessStreamableHttp.js",
    package_dir / "dist/gateways/stdioToSse.js",
    package_dir / "dist/gateways/stdioToWs.js",
]
replacements = {
    "app.listen(port, () => {": "app.listen(port, \"127.0.0.1\", () => {",
    "httpServer.listen(port, () => {": "httpServer.listen(port, \"127.0.0.1\", () => {",
}

changed = False
for path in files:
    if not path.exists():
        continue
    text = path.read_text(encoding="utf-8")
    original = text
    for before, after in replacements.items():
        text = text.replace(before, after)
    if text != original:
        path.write_text(text, encoding="utf-8")
        changed = True

if not changed:
    for path in files:
        if path.exists():
            text = path.read_text(encoding="utf-8")
            if "listen(port, \"127.0.0.1\"" in text:
                break
    else:
        raise SystemExit("supergateway listener pattern not found; cannot enforce loopback bind")
PY
}

generate_llama_swap_config() {
  local template="$REPO_ROOT/templates/llama-swap.config.yaml.tmpl"
  local i alias name context args model_path mmproj_path
  render_template_to_file "$template" "$LLAMA_SWAP_CONFIG" 0600

  for ((i = 1; i <= MODEL_COUNT; i++)); do
    alias="$(model_value "$i" ALIAS)"
    name="$(model_value "$i" NAME)"
    context="$(model_value "$i" CONTEXT)"
    args="$(model_value "$i" ARGS)"
    model_path="$(model_file_path "$i")"
    {
      printf '  "%s":\n' "$alias"
      printf '    name: "%s"\n' "${name:-$alias}"
      printf '    cmd: >\n'
      printf '      ${llama_server}\n'
      printf '      --model %s\n' "$(shell_quote "$model_path")"
      if mmproj_path="$(model_mmproj_path "$i")"; then
        printf '      --mmproj %s\n' "$(shell_quote "$mmproj_path")"
      fi
      printf '      --alias %s\n' "$(shell_quote "$alias")"
      printf '      -c %s\n' "$(shell_quote "$context")"
      printf '      %s\n' "$args"
      printf '      --host 127.0.0.1\n'
      printf '      --port ${PORT}\n'
      printf '\n'
    } >>"$LLAMA_SWAP_CONFIG"
  done
}

render_runtime_templates() {
  render_template_to_file "$REPO_ROOT/templates/launchers/web-search-mcp.tmpl" "$WEB_SEARCH_MCP_BIN" 0755
  render_template_to_file "$REPO_ROOT/templates/launchers/local-command-run-mcp.tmpl" "$LOCAL_COMMAND_RUN_MCP_BIN" 0755
  render_template_to_file "$REPO_ROOT/templates/local-command-run-mcp/config.json.tmpl" "$LOCAL_COMMAND_RUN_MCP_CONFIG" 0600
  render_template_to_file "$REPO_ROOT/templates/mcp/mcp.json.tmpl" "$MCP_CLIENT_CONFIG" 0600
  render_template_to_file "$REPO_ROOT/templates/systemd-user/llama-swap.service.tmpl" "$USER_SYSTEMD_DIR/llama-swap.service" 0644
  render_template_to_file "$REPO_ROOT/templates/systemd-user/llm-web-interface.service.tmpl" "$USER_SYSTEMD_DIR/llm-web-interface.service" 0644
  render_template_to_file "$REPO_ROOT/templates/systemd-user/web-search-mcp-http.service.tmpl" "$USER_SYSTEMD_DIR/web-search-mcp-http.service" 0644
  render_template_to_file "$REPO_ROOT/templates/systemd-user/local-command-run-mcp-http.service.tmpl" "$USER_SYSTEMD_DIR/local-command-run-mcp-http.service" 0644
  generate_llama_swap_config
}

install_nginx_password() {
  require_cmd htpasswd
  local password tmp
  if [[ -z "${NGINX_BASIC_AUTH_PASSWORD:-}" && -f "$NGINX_PASSWORD_FILE" ]]; then
    password="$(awk -F= '$1 == "password" {print substr($0, index($0, "=") + 1)}' "$NGINX_PASSWORD_FILE")"
  else
    password="${NGINX_BASIC_AUTH_PASSWORD:-}"
  fi

  if [[ -z "$password" ]]; then
    require_cmd openssl
    password="$(openssl rand -base64 24)"
  fi

  umask 077
  {
    printf 'username=%s\n' "$NGINX_BASIC_AUTH_USER"
    printf 'password=%s\n' "$password"
  } >"$NGINX_PASSWORD_FILE"
  chmod 0600 "$NGINX_PASSWORD_FILE"

  tmp="$(mktemp)"
  printf '%s\n' "$password" | htpasswd -i -B -c "$tmp" "$NGINX_BASIC_AUTH_USER" >/dev/null
  if getent group "$NGINX_GROUP" >/dev/null 2>&1; then
    sudo_run install -D -o root -g "$NGINX_GROUP" -m 0640 "$tmp" "$NGINX_HTPASSWD_FILE"
  else
    warn "nginx group '$NGINX_GROUP' not found; installing htpasswd as world-readable bcrypt hashes"
    sudo_run install -D -m 0644 "$tmp" "$NGINX_HTPASSWD_FILE"
  fi
  rm -f "$tmp"
}

render_nginx_site() {
  install_nginx_password
  render_template_to_root_file "$REPO_ROOT/templates/nginx/llm-workbench.conf.tmpl" "$NGINX_SITE_AVAILABLE" 0644
  sudo_run ln -sfn "$NGINX_SITE_AVAILABLE" "$NGINX_SITE_ENABLED"
  if [[ -L /etc/nginx/sites-enabled/default ]]; then
    sudo_run rm -f /etc/nginx/sites-enabled/default
  fi
}
