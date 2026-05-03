# Security Notes

Default posture:

- nginx is the only LAN app entrypoint.
- App backends bind `127.0.0.1`.
- nginx Basic auth is enabled.
- UFW denies incoming traffic by default.
- TCP 22 and 80 are allowed only from `LAN_CIDR`.
- local-command-run MCP runs commands in Docker with network disabled by default.
- Secrets and generated local config are excluded from git.

## SSH Hardening

The installer does not silently change SSH authentication. To write a small hardening drop-in, run:

```bash
./installer/install.sh --config ./config.env --skip-system-packages --harden-ssh
```

Confirm key-based SSH works before disabling password authentication.

## Component Source Policy

Patched components should be maintained as pinned forks or pinned first-party repos. This repo should not carry ad hoc patch queues against upstream sources.

Before publishing this repo, make sure:

- `components/component-lock.env` uses public clone URLs.
- every component ref is a full commit SHA or immutable release tag.
- hardened `web-search-mcp` and `llm-web-interface` changes exist in their pinned refs.

## Password Storage

The generated Basic auth password is stored locally so the verifier and operator can authenticate:

```text
${INSTALL_ROOT}/secrets/nginx-basic-auth.txt
```

The nginx htpasswd file is installed at:

```text
/etc/nginx/.htpasswd-llm-workbench
```
