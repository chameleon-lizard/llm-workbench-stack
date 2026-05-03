# LLM Workbench Stack

Repeatable bare-metal deployment for a LAN-only LLM workbench on Ubuntu/Debian-family hosts.

This repo is an orchestrator. It does not vendor model weights or a `llama.cpp` build. It installs and wires together:

- LLM Workbench static web UI
- `llama-swap`
- `web-search-mcp` through a Streamable HTTP bridge
- `local-command-run-mcp` through a Streamable HTTP bridge and Docker sandbox
- nginx reverse proxy with Basic auth
- UFW allowlist rules
- systemd user services with lingering

The default runtime shape is:

- `http://SERVER_IP/` -> LLM Workbench UI
- `http://SERVER_IP/api/v1` -> `llama-swap` OpenAI-compatible API
- `http://SERVER_IP/mcp/web-search` -> web search MCP bridge
- `http://SERVER_IP/mcp/local-command-run` -> local command MCP bridge
- all app backends bind to `127.0.0.1`

## Quick Start

```bash
cp config.env.example config.env
$EDITOR config.env
./installer/install.sh --config ./config.env
./installer/verify.sh --config ./config.env
```

Update the orchestrator and component checkouts:

```bash
./installer/update.sh --config ./config.env
./installer/update.sh --config ./config.env --apply
```

Tear down generated runtime so the install can be rerun cleanly:

```bash
./installer/teardown.sh --config ./config.env
./installer/install.sh --config ./config.env
```

The installer expects `LLAMA_SERVER_BIN` and model files to already exist. See [docs/INSTALL.md](docs/INSTALL.md) and [docs/MODEL_MANIFEST.md](docs/MODEL_MANIFEST.md).

## Repository Layout

- `installer/` - idempotent installer, shared Bash library, verification and backup entrypoints
- `templates/` - systemd user units, nginx site, launchers, MCP configs
- `components/` - pinned component refs and release metadata
- `scripts/` - operational scripts for status, backup, password rotation, and checks
- `docs/` - install, model, operations, security, and troubleshooting guides

## Non-Goals

- No model downloads.
- No `llama.cpp` build automation in v1.
- No whole-stack Docker deployment. Docker is only used for the local-command MCP sandbox.
- No secrets or local model paths are committed.
