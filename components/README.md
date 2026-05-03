# Components

`component-lock.env` is the installer's source of truth for external component refs and release artifacts.

Use full commit SHAs or immutable release tags. Do not rely on moving branches for reproducible public installs.

During local migration work, `config.env` may set:

```bash
LLM_WEB_INTERFACE_SOURCE_DIR=/path/to/llm-web-interface
WEB_SEARCH_MCP_SOURCE_DIR=/path/to/web-search-mcp
LOCAL_COMMAND_RUN_MCP_SOURCE_DIR=/path/to/local-command-run-mcp
```

Those overrides are for development and host migration only. Remove them before treating the stack as publicly reproducible.

