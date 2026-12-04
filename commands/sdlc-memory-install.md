---
description: Install the optional memory search libraries (about 220 MB) into this product, only when you ask
allowed-tools: Bash(${CLAUDE_PLUGIN_ROOT}/scripts/memory/bootstrap.sh:*), Bash(${CLAUDE_PLUGIN_ROOT}/scripts/memory/run.sh:*)
disable-model-invocation: true
---

The user asked to install the memory engine's search libraries. Nothing installs them automatically; without them, memory search uses keyword matching and works as before.

1. Run `"${CLAUDE_PLUGIN_ROOT}/scripts/memory/bootstrap.sh"`. It takes a few minutes and needs a network connection, so give the call a 600000 ms timeout. It installs into `.sdlc-memory/.venv` in this project only.
2. If it succeeds, run `"${CLAUDE_PLUGIN_ROOT}/scripts/memory/run.sh" "${CLAUDE_PLUGIN_ROOT}/scripts/memory/ingest.py" --all` so existing files are indexed with the new libraries.
3. Tell the user in plain language what was installed, how big it is, and how to remove it, from the script's own output. If it refused or failed, give its reason as it stands; do not install anything another way.
