#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=installer/lib.sh
. "$SCRIPT_DIR/lib.sh"

CONFIG_FILE=""
APPLY_INSTALL="false"
SKIP_ORCHESTRATOR="false"
SKIP_UFW="false"
SKIP_START="false"

usage() {
  cat <<'EOF'
Usage: ./installer/update.sh --config ./config.env [options]

Updates the orchestrator checkout and all component checkouts.

Default behavior:
  - git pull --ff-only this orchestrator repo when it has an upstream
  - git pull --ff-only local SOURCE_DIR component overrides
  - fetch and check out pinned component refs for installer-managed components

Options:
  --apply               Run install.sh --skip-system-packages after updating code.
  --skip-orchestrator   Do not pull the orchestrator repo itself.
  --skip-ufw            Pass --skip-ufw to install.sh when using --apply.
  --skip-start          Pass --skip-start to install.sh when using --apply.
  -h, --help            Show this help.
EOF
}

while (($#)); do
  case "$1" in
    --config)
      CONFIG_FILE="${2:-}"
      shift 2
      ;;
    --apply)
      APPLY_INSTALL="true"
      shift
      ;;
    --skip-orchestrator)
      SKIP_ORCHESTRATOR="true"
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

git_is_dirty() {
  local dir="$1"
  [[ -n "$(git -C "$dir" status --porcelain)" ]]
}

git_has_upstream() {
  local dir="$1"
  git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1
}

pull_git_repo() {
  local label="$1"
  local dir="$2"
  [[ -d "$dir/.git" ]] || die "$label is not a git checkout: $dir"
  if git_is_dirty "$dir"; then
    die "$label has uncommitted changes; commit/stash them before update: $dir"
  fi
  if ! git_has_upstream "$dir"; then
    warn "$label has no upstream; skipping git pull: $dir"
    return 0
  fi
  log "$label: git pull --ff-only"
  git -C "$dir" pull --ff-only
}

update_component() {
  local label="$1"
  local repo="$2"
  local ref="$3"
  local dest="$4"
  local source_dir="${5:-}"

  if [[ -n "$source_dir" ]]; then
    pull_git_repo "$label source override" "$source_dir"
    return 0
  fi

  install_or_update_git_component "$label" "$repo" "$ref" "$dest" ""
}

require_cmd git

if [[ "$SKIP_ORCHESTRATOR" != "true" ]]; then
  pull_git_repo "orchestrator" "$REPO_ROOT"
fi

ensure_layout
update_component "LLM_WEB_INTERFACE" "$LLM_WEB_INTERFACE_REPO" "$LLM_WEB_INTERFACE_REF" "$LLM_WEB_INTERFACE_DIR" "${LLM_WEB_INTERFACE_SOURCE_DIR:-}"
update_component "WEB_SEARCH_MCP" "$WEB_SEARCH_MCP_REPO" "$WEB_SEARCH_MCP_REF" "$WEB_SEARCH_MCP_DIR" "${WEB_SEARCH_MCP_SOURCE_DIR:-}"
update_component "LOCAL_COMMAND_RUN_MCP" "$LOCAL_COMMAND_RUN_MCP_REPO" "$LOCAL_COMMAND_RUN_MCP_REF" "$LOCAL_COMMAND_RUN_MCP_DIR" "${LOCAL_COMMAND_RUN_MCP_SOURCE_DIR:-}"

if [[ "$APPLY_INSTALL" == "true" ]]; then
  args=(--config "$CONFIG_FILE" --skip-system-packages)
  [[ "$SKIP_UFW" == "true" ]] && args+=(--skip-ufw)
  [[ "$SKIP_START" == "true" ]] && args+=(--skip-start)
  log "applying updated stack with install.sh ${args[*]}"
  "$SCRIPT_DIR/install.sh" "${args[@]}"
else
  log "update complete; run with --apply to rebuild, render configs, and restart services"
fi

