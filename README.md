# ai-server-docker-config

Container with OpenCode, Claude Code, Python (uv), Git and LaTeX.

## Deploy (Portainer)

The image is built by GitHub Actions on every push to `main` (and weekly, to refresh the agents) and pushed to `ghcr.io/surajgoel5/ai-server-docker-config` (private).

1. Portainer > Registries > Add > Custom: `ghcr.io`, user `surajgoel5`, password = GitHub token with `read:packages`.
2. Stacks > Add stack > Web editor: paste `portainer-stack.yml`, set variables from `.env.example`.
3. To update: Actions > build-image > Run workflow (or push), then Stack > Update with "Re-pull image" on.

Building on the server instead: use `docker-compose.yml` (Repository stack or `docker compose up -d --build`).

## Compose example

```yaml
name: ai-server

services:
  workspace:
    image: ghcr.io/surajgoel5/ai-server-docker-config:latest
    pull_policy: always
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

The prebuilt image uses UID/GID 1000 and LaTeX `standard`. Change these via a server-side build or the workflow inputs.

## Use

- JupyterLab: `http://<host>:8888` (token `JUPYTER_TOKEN`). Chat: launcher > Chat, then `@Claude` or `@OpenCode`
- OpenCode: `http://<host>:4096` (user `opencode`) or `opencode --server http://<host>:4096`
- Claude Code: `docker exec -it ai-server claude`
- Shell: `docker exec -it ai-server bash`
- LaTeX: `latexmk -pdf main.tex`
- Python: venv at `/opt/venv`, add packages with `uv pip install <pkg>`

## Notes

- Agents only see `/workspace` and the `home` volume.
- Keep ports 4096 and 8888 on LAN or VPN only.
- `@Claude` in JupyterLab uses the Claude Code login (`docker exec -it ai-server claude auth login`). Claude Code in a terminal can also drive JupyterLab (open files, run cells) through the auto-registered `jupyter` MCP server.
- Update agents: set `AGENTS_REFRESH` to a new value (e.g. the date), then redeploy the stack.
- Claude subscription in OpenCode: `docker exec -it ai-server claude auth login`, then `docker exec -it ai-server opencode auth login claude-agent`.
