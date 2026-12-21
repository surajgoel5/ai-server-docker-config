# ai-server-docker-config

Container with OpenCode, Claude Code, Python (uv), Git and LaTeX.

## Deploy (Portainer)

**Repository stack**
- URL: `https://github.com/surajgoel5/ai-server-docker-config`
- Reference: `refs/heads/main`
- Compose path: `docker-compose.yml`
- Authentication: on (GitHub token, read-only)
- Environment variables: see `.env.example`

**Web editor:** paste `portainer-stack.yml` and set the same variables plus `GITHUB_TOKEN`.

## Compose example

```yaml
name: ai-server

services:
  workspace:
    build:
      context: https://${GITHUB_TOKEN}@github.com/surajgoel5/ai-server-docker-config.git#main
      args:
        UID: ${UID:-1000}
        GID: ${GID:-1000}
        TEX_PROFILE: ${TEX_PROFILE:-standard}   # none | standard | full
        AGENTS_REFRESH: ${AGENTS_REFRESH:-0}    # bump to update OpenCode/Claude Code
    image: ai-server:latest
    pull_policy: build   # always build locally, never pull from a registry
    container_name: ai-server
    restart: unless-stopped
    tty: true
    stdin_open: true
    environment:
      OPENCODE_PASSWORD: ${OPENCODE_PASSWORD:?required}
      ANTHROPIC_API_KEY: ${ANTHROPIC_API_KEY:-}
      GH_TOKEN: ${GH_TOKEN:-}
    volumes:
      - ${WORKSPACE_DIR:?required}:/workspace
      - home:/home/dev
    ports:
      - "4096:4096"

volumes:
  home:
```

Local build instead: clone the repo, copy `.env.example` to `.env`, run `docker compose up -d --build`.

## Use

- OpenCode: `http://<host>:4096` (user `opencode`) or `opencode --server http://<host>:4096`
- Claude Code: `docker exec -it ai-server claude`
- Shell: `docker exec -it ai-server bash`
- LaTeX: `latexmk -pdf main.tex`
- Python: venv at `/opt/venv`, add packages with `uv pip install <pkg>`

## Notes

- Agents only see `/workspace` and the `home` volume.
- Keep port 4096 on LAN or VPN only.
- Update agents: set `AGENTS_REFRESH` to a new value (e.g. the date), then redeploy the stack.
- Claude subscription in OpenCode: `docker exec -it ai-server claude auth login`, then `docker exec -it ai-server opencode auth login claude-agent`.
