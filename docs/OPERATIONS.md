# Operations

## URLs

- UI: `http://SERVER_IP/`
- API: `http://SERVER_IP/api/v1`
- web-search MCP: `http://SERVER_IP/mcp/web-search`
- local-command-run MCP: `http://SERVER_IP/mcp/local-command-run`
- llama-swap UI: `http://SERVER_IP/llama/ui/`

All public URLs go through nginx and Basic auth. Backends should remain loopback-only.

## Service Commands

```bash
systemctl --user status llm-web-interface.service
systemctl --user status llama-swap.service
systemctl --user status web-search-mcp-http.service
systemctl --user status local-command-run-mcp-http.service

systemctl --user restart llm-web-interface.service
systemctl --user restart llama-swap.service
systemctl --user restart web-search-mcp-http.service
systemctl --user restart local-command-run-mcp-http.service
```

Logs:

```bash
journalctl --user -u llama-swap.service -f
journalctl --user -u web-search-mcp-http.service -f
journalctl --user -u local-command-run-mcp-http.service -f
```

Status helper:

```bash
./scripts/status.sh --config ./config.env
```

## Backups

```bash
./installer/backup-local-config.sh --config ./config.env
```

Backups include local config, generated service/config files, component lock metadata, and the nginx Basic auth credential file when readable.

## Teardown And Reinstall

To remove generated runtime state and prepare for a clean reinstall:

```bash
./installer/teardown.sh --config ./config.env
./installer/install.sh --config ./config.env
```

Use `--dry-run` to preview actions and `--yes` for non-interactive teardown.
The teardown does not remove `config.env`, model files, `LLAMA_SERVER_BIN`,
system packages, Docker, UFW, or SSH.

## Rotate Nginx Password

```bash
./scripts/rotate-nginx-password.sh --config ./config.env
```

Set a specific password:

```bash
./scripts/rotate-nginx-password.sh --config ./config.env --password 'new-password'
```

The current generated password is stored at `${INSTALL_ROOT}/secrets/nginx-basic-auth.txt` with mode `0600`.

## Reboot Expectations

The installer enables lingering for `INSTALL_USER`, so enabled user services start at boot without an interactive login. After reboot:

```bash
systemctl --user is-active llama-swap.service
systemctl --user is-active llm-web-interface.service
systemctl --user is-active web-search-mcp-http.service
systemctl --user is-active local-command-run-mcp-http.service
systemctl is-active nginx docker containerd
```

`llama-swap` can start before a model is loaded. The first request may lazily start the selected model.

## Browser Storage

If old image attachments filled browser storage, clear local storage for the workbench origin in the browser dev tools or site settings. This does not affect server-side models or configs.
