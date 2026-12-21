#!/usr/bin/env bash
set -euo pipefail

# OpenCode server auth: v1 reads OPENCODE_SERVER_PASSWORD, v2 reads OPENCODE_PASSWORD
if [ -n "${OPENCODE_PASSWORD:-}" ] && [ -z "${OPENCODE_SERVER_PASSWORD:-}" ]; then
  export OPENCODE_SERVER_PASSWORD="$OPENCODE_PASSWORD"
fi

# Git identity
if [ -n "${GIT_USER_NAME:-}" ];  then git config --global user.name  "$GIT_USER_NAME";  fi
if [ -n "${GIT_USER_EMAIL:-}" ]; then git config --global user.email "$GIT_USER_EMAIL"; fi

# Mounted repos may be owned by another UID; trust them
if ! git config --global --get-all safe.directory 2>/dev/null | grep -qx '\*'; then
  git config --global --add safe.directory '*'
fi
git config --global init.defaultBranch main
git config --global pull.rebase false

# HTTPS git auth via GitHub token (preferred over SSH keys in a container)
if [ -n "${GH_TOKEN:-}" ]; then
  gh auth setup-git >/dev/null 2>&1 || echo "warn: gh auth setup-git failed" >&2
fi

# SSH keys, if you put them in the persisted home volume
if [ -d "$HOME/.ssh" ]; then
  chmod 700 "$HOME/.ssh"
  find "$HOME/.ssh" -type f -name 'id_*' ! -name '*.pub' -exec chmod 600 {} + 2>/dev/null || true
fi

# Let Claude Code drive JupyterLab (open files, run cells) via the Jupyter MCP server
if command -v jupyter-server-mcp-proxy >/dev/null 2>&1 && command -v claude >/dev/null 2>&1; then
  if ! grep -q '"jupyter"' "$HOME/.claude.json" 2>/dev/null; then
    claude mcp add --scope user jupyter -- jupyter-server-mcp-proxy >/dev/null 2>&1 \
      || echo "warn: could not register Jupyter MCP server with Claude Code" >&2
  fi
fi

# Warn if the mounted workspace isn't writable (host folder owned by another UID)
if [ ! -w /workspace ]; then
  echo "WARNING: /workspace is not writable by $(id -un) (uid $(id -u))." >&2
  echo "  Fix on the host: sudo chown -R $(id -u):$(id -g) <WORKSPACE_DIR>" >&2
fi

exec "$@"
