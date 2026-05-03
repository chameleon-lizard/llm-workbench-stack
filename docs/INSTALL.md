# Install Guide

## Target

v1 targets Ubuntu/Debian-family bare metal. Ubuntu 24.04 is the reference path.

Run the installer as the normal service user, not as root. The script uses `sudo` only for system package, nginx, UFW, Docker, and lingering changes.

## Prerequisites

Before running the installer:

- Build `llama.cpp` separately for the host and GPU.
- Put model files on disk.
- Install Node.js and npm. A user-managed Node install such as nvm is fine.
- Make sure the install user can use `sudo`.
- Publish or provide the component sources listed in `components/component-lock.env`.

The installer validates `LLAMA_SERVER_BIN`, `MODEL_DIR`, model files, and optional mmproj files. It does not download models and does not build `llama.cpp`.

## Configure

```bash
cp config.env.example config.env
$EDITOR config.env
```

Required values:

- `INSTALL_USER`
- `INSTALL_ROOT`
- `LAN_CIDR`
- `PUBLIC_HOST_OR_IP`
- `LLAMA_SERVER_BIN`
- `MODEL_DIR`
- `MODEL_COUNT` and the indexed `MODEL_N_*` entries

For unreleased component forks, point at local checkouts:

```bash
LLM_WEB_INTERFACE_SOURCE_DIR="${HOME}/llm-web-interface"
WEB_SEARCH_MCP_SOURCE_DIR="${HOME}/web-search-mcp"
LOCAL_COMMAND_RUN_MCP_SOURCE_DIR="${HOME}/local-command-run-mcp"
LLAMA_SWAP_BIN="${HOME}/.local/bin/llama-swap"
```

For public reproducibility, replace those local source overrides with pinned repo refs in `components/component-lock.env`.

## Install

```bash
./installer/install.sh --config ./config.env
```

Useful options:

- `--skip-system-packages` if apt packages are already installed.
- `--skip-ufw` if firewall policy is managed elsewhere.
- `--skip-start` to render configs and enable services without starting them.
- `--harden-ssh` to write SSH password-login hardening after confirmation.
- `--yes` for non-interactive supported confirmations.

## Verify

```bash
./installer/verify.sh --config ./config.env
```

The verifier checks shell syntax, optional shellcheck, systemd units, nginx config, service state, loopback health endpoints, nginx Basic auth behavior, `/api/v1/models`, and app port bind addresses.

## Update

Update the orchestrator and all component checkouts:

```bash
./installer/update.sh --config ./config.env
```

Apply the updated code to the running stack:

```bash
./installer/update.sh --config ./config.env --apply
```

The update command pulls local `*_SOURCE_DIR` overrides with `git pull --ff-only`.
Installer-managed components are fetched and checked out at the pinned refs in
`components/component-lock.env`.

## Teardown

Remove generated runtime and prepare for a clean reinstall:

```bash
./installer/teardown.sh --config ./config.env
./installer/install.sh --config ./config.env
```

The teardown creates a backup under `~/llm-workbench-teardowns/`, stops and
disables generated user services, removes generated configs, removes the nginx
workbench site/auth file, clears local-command Docker sessions, removes the
sandbox image, and removes `INSTALL_ROOT`. It does not remove model files,
`LLAMA_SERVER_BIN`, `config.env`, system packages, Docker, UFW, or SSH.

## Runtime Files

Generated files are intentionally outside the git repo:

- systemd user units: `~/.config/systemd/user/`
- MCP client config: `~/.config/mcp/mcp.json`
- local-command MCP config: `~/.config/local-command-run-mcp/config.json`
- llama-swap config: `${INSTALL_ROOT}/llama-swap/config.yaml`
- launchers and binaries: `${INSTALL_ROOT}/bin/`
- Basic auth credential: `${INSTALL_ROOT}/secrets/nginx-basic-auth.txt`
- nginx site: `/etc/nginx/sites-available/llm-workbench`
