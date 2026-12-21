# syntax=docker/dockerfile:1
# AI workspace: OpenCode 2 + Claude Code + Python (uv) + Git + LaTeX
# Build args are declared right before the step that uses them, so changing one
# only rebuilds from that step onward (no re-downloading LaTeX for an agent update).
FROM node:22-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# --- Network resilience (retries, IPv4 for apt) ------------------------------
RUN printf 'Acquire::Retries "5";\nAcquire::http::Timeout "60";\nAcquire::ForceIPv4 "true";\n' \
        > /etc/apt/apt.conf.d/80-retries \
    && npm config set --global fetch-retries 5 \
    && npm config set --global fetch-retry-mintimeout 20000 \
    && npm config set --global fetch-retry-maxtimeout 120000

# --- Base tools, git, python -------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl wget gnupg tini \
        git git-lfs openssh-client gh \
        python3 python3-venv python3-dev build-essential \
        ripgrep fd-find jq less nano vim-tiny tmux procps unzip make \
    && git lfs install --system \
    && rm -rf /var/lib/apt/lists/*

# --- LaTeX -------------------------------------------------------------------
# none | standard (~1.5 GB) | full (texlive-full, ~5 GB)
ARG TEX_PROFILE=standard
RUN set -eux; \
    case "$TEX_PROFILE" in \
      none) exit 0 ;; \
      standard) PKGS="texlive-latex-base texlive-latex-recommended texlive-latex-extra \
                      texlive-fonts-recommended texlive-science texlive-pictures \
                      texlive-bibtex-extra texlive-plain-generic texlive-publishers \
                      lmodern biber latexmk chktex" ;; \
      full) PKGS="texlive-full biber latexmk chktex" ;; \
      *) echo "Unknown TEX_PROFILE=$TEX_PROFILE (use none|standard|full)"; exit 1 ;; \
    esac; \
    apt-get update; \
    apt-get install -y --no-install-recommends $PKGS; \
    rm -rf /var/lib/apt/lists/*

# --- uv ----------------------------------------------------------------------
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

# --- Python venv -------------------------------------------------------------
ENV VIRTUAL_ENV=/opt/venv \
    UV_PYTHON_DOWNLOADS=never \
    UV_LINK_MODE=copy \
    UV_HTTP_TIMEOUT=120
COPY requirements.txt /tmp/requirements.txt
RUN uv venv /opt/venv --python /usr/bin/python3 \
    && uv pip install --python /opt/venv/bin/python --no-cache -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

# --- Agents (separate layers so a failure shows which tool broke) ------------
ARG AGENTS_REFRESH=0
ARG CLAUDE_CODE_VERSION=latest
RUN echo "agents refresh: ${AGENTS_REFRESH}" \
    && npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
    && claude --version \
    && (npm install -g @agentclientprotocol/claude-agent-acp \
        || echo "WARNING: claude-agent-acp not installed; @Claude in JupyterLab unavailable")
# Make the ACP adapter (JupyterLab @Claude) use this Claude Code and its login
ENV CLAUDE_CODE_EXECUTABLE=/usr/local/bin/claude

# @opencode/cli = OpenCode 2 (Claude Agent provider; x86-64 needs SSE4.2 + POPCNT)
# opencode-ai   = OpenCode 1 (runs on any CPU)
ARG OPENCODE_PACKAGE=@opencode/cli
ARG OPENCODE_VERSION=latest
RUN echo "agents refresh: ${AGENTS_REFRESH}"; \
    grep -m1 '^flags' /proc/cpuinfo | grep -qw sse4_2 \
      || echo "WARNING: CPU lacks SSE4.2 (VM CPU type kvm64/qemu64?)"; \
    npm install -g --foreground-scripts ${OPENCODE_PACKAGE}@${OPENCODE_VERSION} \
    && opencode --version \
    && npm cache clean --force
ENV DISABLE_AUTOUPDATER=1

# --- Non-root user matching host UID/GID (no root-owned files in your repo) --
ARG UID=1000
ARG GID=1000
RUN userdel -r node 2>/dev/null || true \
    && groupadd -o -g "${GID}" dev \
    && useradd -o -m -u "${UID}" -g "${GID}" -s /bin/bash dev \
    && chown -R dev:dev /opt/venv \
    && mkdir -p /workspace && chown dev:dev /workspace

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

USER dev
ENV PATH=/opt/venv/bin:/home/dev/.local/bin:$PATH
WORKDIR /workspace

EXPOSE 4096 8888
ENTRYPOINT ["tini", "--", "entrypoint.sh"]
CMD ["opencode", "serve", "--hostname", "0.0.0.0", "--port", "4096"]
