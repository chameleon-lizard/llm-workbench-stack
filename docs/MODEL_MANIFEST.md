# Model Manifest

The installer uses an env-compatible indexed manifest so aliases can contain dots and hyphens.

Each model needs:

- `MODEL_N_ALIAS`
- `MODEL_N_NAME`
- `MODEL_N_FILENAME` or `MODEL_N_MODEL_PATH`
- `MODEL_N_CONTEXT`
- `MODEL_N_ARGS`

Optional multimodal projector:

- `MODEL_N_MMPROJ_FILENAME` or `MODEL_N_MMPROJ_PATH`

Example:

```bash
MODEL_COUNT="1"

MODEL_1_ALIAS="gemma-4-26b"
MODEL_1_NAME="Gemma 4 26B A4B IT UD-Q4_K_M GGUF"
MODEL_1_FILENAME="gemma-4-26B-A4B-it-UD-Q4_K_M.gguf"
MODEL_1_MMPROJ_FILENAME="mmproj-gemma-4-26B-A4B-it-BF16.gguf"
MODEL_1_CONTEXT="80000"
MODEL_1_ARGS="-np 1 --fit on --fit-target 3072 -ngl auto --no-mmap -fa on --temp 0.6 --top-p 0.95 --top-k 20 --min-p 0.0 --reasoning-budget -1 --image-min-tokens 300 --image-max-tokens 512 --webui-mcp-proxy"
```

The installer adds these flags automatically for every model:

- `--model`
- `--mmproj` when configured
- `--alias`
- `-c`
- `--host 127.0.0.1`
- `--port ${PORT}`

Do not duplicate host or port in `MODEL_N_ARGS`.

## Adding Or Changing A Model

1. Put the model file and optional mmproj file under `MODEL_DIR`, or set absolute paths.
2. Edit `config.env`.
3. Re-run:

```bash
./installer/install.sh --config ./config.env --skip-system-packages
```

`llama-swap` runs with `-watch-config`, so changes to the generated config are picked up without a full reboot. Restart the service if you want an immediate clean state:

```bash
systemctl --user restart llama-swap.service
```

