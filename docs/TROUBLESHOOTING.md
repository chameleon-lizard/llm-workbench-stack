# Troubleshooting

## Installer Cannot Find A Model

Check:

```bash
ls -lh "$MODEL_DIR"
```

Then verify each `MODEL_N_FILENAME`, `MODEL_N_MODEL_PATH`, `MODEL_N_MMPROJ_FILENAME`, and `MODEL_N_MMPROJ_PATH` in `config.env`.

## systemctl --user Fails

Run the installer from the target user login session. Then check:

```bash
loginctl show-user "$USER" -p Linger
systemctl --user daemon-reload
```

If running over SSH, a full logout/login may be needed after Docker group changes.

## Docker Permission Denied

The installer adds `INSTALL_USER` to the `docker` group. Existing sessions may not see that group immediately. The generated local-command launcher tries `sg docker` when needed, but a fresh login is still the cleanest fix.

Verify:

```bash
id
docker ps
docker image inspect local-agent-runner:latest
```

## Nginx Returns 502

Check the loopback backend:

```bash
curl -I http://127.0.0.1:5173/
curl http://127.0.0.1:9292/health
curl http://127.0.0.1:8765/healthz
curl http://127.0.0.1:8766/healthz
```

Then inspect service logs with `journalctl --user -u SERVICE -f`.

## /api/v1/models Fails

Check `llama-swap` first:

```bash
curl http://127.0.0.1:9292/v1/models
journalctl --user -u llama-swap.service -n 100
```

If this is healthy locally but not through nginx, run:

```bash
sudo nginx -t
sudo systemctl reload nginx
```

## MCP Bridge Health Fails

For web search:

```bash
cd "$WEB_SEARCH_MCP_DIR"
npm run build
curl http://127.0.0.1:8765/healthz
```

For local command:

```bash
docker image inspect local-agent-runner:latest
curl http://127.0.0.1:8766/healthz
```

## Component Checkout Is Dirty

Installer-managed component directories are treated as reproducible checkouts. Commit or move local changes, or set a `*_SOURCE_DIR` override to a development checkout you own.

