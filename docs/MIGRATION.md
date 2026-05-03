# Migration Runbook

This runbook migrates the current host from ad hoc live checkouts under
`/home/chameleon` to the reproducible orchestrator layout.

## Completed Repo-Side Work

- `llm-web-interface` pinned commit is published:
  `ce877518132562b4a0950d56ae537b16b1860bc4`
- `web-search-mcp` pinned commit is published:
  `52fbf3733cf9214e621c7b72256990d8ef542c9c`
- `local-tool-calling-mcp` pinned commit is published:
  `f3e807e5fdb677a89b23b3fa74460a13f4eeb0bc`
- Local host config exists at `config.env`.

## Manual Step 1: Create Orchestrator GitHub Repo

Create this empty public repo on GitHub:

```text
chameleon-lizard/llm-workbench-stack
```

Then push from this directory:

```bash
cd /home/chameleon/llm-workbench-stack
git remote add origin git@github.com:chameleon-lizard/llm-workbench-stack.git
git push -u origin main
```

## Manual Step 2: Review Local Config

Check these values before the first install:

```bash
cd /home/chameleon/llm-workbench-stack
$EDITOR config.env
```

Pay special attention to:

- `LAN_CIDR`
- `PUBLIC_HOST_OR_IP`
- `LLAMA_SERVER_BIN`
- `MODEL_DIR`
- `MODEL_N_FILENAME`
- `MODEL_N_MMPROJ_FILENAME`

## Manual Step 3: Backup Current Local Config

```bash
cd /home/chameleon/llm-workbench-stack
./installer/backup-local-config.sh --config ./config.env
```

## Manual Step 4: Install From Orchestrator

Run this from an interactive terminal because sudo may prompt:

```bash
cd /home/chameleon/llm-workbench-stack
./installer/install.sh --config ./config.env --skip-system-packages
```

If you want to leave existing UFW rules untouched on the first pass:

```bash
./installer/install.sh --config ./config.env --skip-system-packages --skip-ufw
```

## Manual Step 5: Verify Runtime

```bash
cd /home/chameleon/llm-workbench-stack
./installer/verify.sh --config ./config.env
./scripts/status.sh --config ./config.env
```

## Manual Step 6: Reboot Acceptance

After a reboot:

```bash
cd /home/chameleon/llm-workbench-stack
./installer/verify.sh --config ./config.env
```

Expected:

- user services are enabled and active
- nginx, Docker, containerd, and UFW are active
- nginx returns 401 without auth
- authenticated `/` and `/api/v1/models` return 200
- app backends listen on loopback only

