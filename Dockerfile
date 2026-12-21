# syntax=docker/dockerfile:1
# AI workspace: OpenCode 2 + Claude Code + Python (uv) + Git + LaTeX
FROM node:22-bookworm-slim

ARG UID=1000
ARG GID=1000
# none | standard (~1.5 GB) | full (texlive-full, ~5 GB)
ARG TEX_PROFILE=standard
ARG CLAUDE_CODE_VERSION=latest
ARG OPENCODE_VERSION=latest
# @opencode/cli = OpenCode 2 (Claude Agent provider) | opencode-ai = OpenCode 1 (runs on any CPU)
ARG OPENCODE_PACKAGE=@opencode/cli
# Change this value (e.g. today's date) to force a fresh install of the agents
ARG AGENTS_REFRESH=0

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8

# --- Base tools, git, python -------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates curl wget gnupg tini \
        git git-lfs openssh-client gh \
        python3 python3-venv python3-dev build-essential \
        ripgrep fd-find jq less nano vim-tiny tmux procps unzip make \
    && git lfs install --system \
    && rm -rf /var/lib/apt/lists/*

# --- LaTeX -------------------------------------------------------------------
RUN set -eux; \
    case "$TEX_PROFILE" in \
      none) exit 0 ;; \
      standard) PKGS="texlive-latex-base texlive-latex-recommended texlive-latex-extra \
                      texlive-fonts-recommended texlive-science \
                      texlive-pictures texlive-bibtex-extra texlive-plain-generic \
                      texlive-publishers lmodern biber latexmk chktex" ;; \
      full) PKGS="texlive-full biber latexmk chktex" ;; \
      *) echo "Unknown TEX_PROFILE=$TEX_PROFILE (use none|standard|full)"; exit 1 ;; \
    esac; \
    apt-get update; \
    apt-get install -y --no-install-recommends $PKGS; \
    rm -rf /var/lib/apt/lists/*

# --- uv ----------------------------------------------------------------------
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

# --- Agents (update by rebuilding the image) ---------------------------------
# Separate layers so a failure shows which tool broke.
RUN echo "agents refresh: ${AGENTS_REFRESH}" \
    && npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
    && claude --version
# OpenCode 2 ships a native binary; x86-64 CPUs need SSE4.2 + POPCNT
RUN echo "agents refresh: ${AGENTS_REFRESH}" \
    && grep -m1 '^flags' /proc/cpuinfo | grep -qw sse4_2 || echo "WARNING: CPU lacks SSE4.2 (common with VM CPU type kvm64/qemu64)" \
    ; npm install -g --foreground-scripts ${OPENCODE_PACKAGE}@${OPENCODE_VERSION} \
    && opencode --version \
    && npm cache clean --force
ENV DISABLE_AUTOUPDATER=1

# --- Non-root user matching host UID/GID (no root-owned files in your repo) --
RUN userdel -r node 2>/dev/null || true \
    && groupadd -o -g "${GID}" dev \
    && useradd -o -m -u "${UID}" -g "${GID}" -s /bin/bash dev

# --- Python venv (owned by dev so agents can `uv pip install` more) ----------
ENV VIRTUAL_ENV=/opt/venv \
    UV_PYTHON_DOWNLOADS=never \
    UV_LINK_MODE=copy
COPY requirements.txt /tmp/requirements.txt
RUN uv venv /opt/venv --python /usr/bin/python3 \
    && uv pip install --python /opt/venv/bin/python --no-cache -r /tmp/requirements.txt \
    && chown -R dev:dev /opt/venv \
    && rm /tmp/requirements.txt

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p /workspace && chown dev:dev /workspace

USER dev
ENV PATH=/opt/venv/bin:/home/dev/.local/bin:$PATH
WORKDIR /workspace

EXPOSE 4096 8888
ENTRYPOINT ["tini", "--", "entrypoint.sh"]
CMD ["opencode", "serve", "--hostname", "0.0.0.0", "--port", "4096"]
