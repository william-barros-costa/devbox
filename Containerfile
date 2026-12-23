# syntax=docker/dockerfile:1.7
# Multi-arch (linux/amd64, linux/arm64) portable terminal-only DevOps workstation.
# Base: Debian Trixie slim (glibc, stable, native amd64 + arm64).

FROM docker.io/library/debian:trixie-slim AS base

ARG TARGETARCH
ARG USERNAME=dev
ARG USER_UID=1000
ARG USER_GID=1000
ARG CHAWAN_VERSION=0.5.4
ARG NIM_VERSION=2.2.12
ARG HARNESS_CLI_VERSION=3.16.0
ARG DRONE_CLI_VERSION=1.9.0

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8 \
    MISE_DATA_DIR=/opt/mise \
    MISE_CONFIG_DIR=/etc/mise \
    MISE_CACHE_DIR=/tmp/mise-cache \
    MISE_GLOBAL_CONFIG_FILE=/etc/mise/config.toml \
    NPM_CONFIG_PREFIX=/opt/npm-global \
    UV_TOOL_DIR=/opt/uv-tools \
    UV_TOOL_BIN_DIR=/opt/uv-tools/bin \
    UV_PYTHON_INSTALL_DIR=/opt/uv-python \
    PATH="/home/dev/.local/bin:/opt/mise/shims:/opt/npm-global/bin:/opt/uv-tools/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# 1. Core OS packages (minimal base layer; CLI/TUI tools come from mise/uv/npm)
RUN apt-get update && apt-get install -y --no-install-recommends \
      aerc \
      build-essential \
      ca-certificates \
      curl \
      dbus \
      file \
      git \
      gnome-keyring \
      gnupg \
      kitty-terminfo \
      less \
      libsecret-tools \
      libxml2 \
      locales \
      man-db \
      openssh-client \
      podman-remote \
      procps \
      skopeo \
      tmux \
      unzip \
      xz-utils \
      zsh \
    && sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
    && locale-gen \
    && ln -sf /usr/bin/podman-remote /usr/local/bin/podman \
    && ln -sf /usr/bin/podman-remote /usr/local/bin/docker \
    && printf 'Host *\n    AddKeysToAgent yes\n' >/etc/ssh/ssh_config.d/99-devbox.conf \
    && chmod 0644 /etc/ssh/ssh_config.d/99-devbox.conf \
    && rm -rf /var/lib/apt/lists/*

# 2. Official AWS CLI v2 + AWS Session Manager plugin (multi-arch)
RUN set -eux; \
    case "${TARGETARCH}" in \
      amd64) AWS_ARCH="x86_64"; SSM_ARCH="ubuntu_64bit" ;; \
      arm64) AWS_ARCH="aarch64"; SSM_ARCH="ubuntu_arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}.zip" -o /tmp/awscliv2.zip; \
    unzip -q /tmp/awscliv2.zip -d /tmp; \
    /tmp/aws/install --bin-dir /usr/local/bin --install-dir /opt/aws-cli --update; \
    rm -rf /tmp/aws /tmp/awscliv2.zip; \
    curl -fsSL "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/${SSM_ARCH}/session-manager-plugin.deb" -o /tmp/ssm.deb; \
    dpkg -i /tmp/ssm.deb; \
    rm -f /tmp/ssm.deb

# 3. Official Harness CLI 3.0 + Drone CLI (multi-arch: amd64 & arm64)
RUN set -eux; \
    curl -fsSL "https://github.com/harness/cli/releases/download/v${HARNESS_CLI_VERSION}/harness-cli_${HARNESS_CLI_VERSION}_linux_${TARGETARCH}.deb" -o /tmp/harness-cli.deb; \
    dpkg -i /tmp/harness-cli.deb; \
    rm -f /tmp/harness-cli.deb; \
    harness --version; \
    curl -fsSL "https://github.com/harness/drone-cli/releases/download/v${DRONE_CLI_VERSION}/drone_linux_${TARGETARCH}.tar.gz" -o /tmp/drone.tar.gz; \
    tar -xzf /tmp/drone.tar.gz -C /usr/local/bin drone; \
    chmod 0755 /usr/local/bin/drone; \
    rm -f /tmp/drone.tar.gz; \
    drone --version

# 4. Chawan (cha) TUI web/docs browser + FiloSottile/passage (age-based password store)
RUN set -eux; \
    curl -fsSL "https://raw.githubusercontent.com/FiloSottile/passage/main/src/password-store.sh" -o /usr/local/bin/passage; \
    chmod 0755 /usr/local/bin/passage; \
    CHAWAN_TAG="$(echo "${CHAWAN_VERSION}" | tr '.' '-')" ; \
    if [ "${TARGETARCH}" = "amd64" ]; then \
      curl -fsSL "https://git.sr.ht/~bptato/chawan/refs/download/v${CHAWAN_VERSION}/chawan-${CHAWAN_TAG}-amd64.deb" -o /tmp/chawan.deb; \
      dpkg -i /tmp/chawan.deb; \
      rm -f /tmp/chawan.deb; \
    else \
      apt-get update && apt-get install -y --no-install-recommends \
        libbrotli1 libssh2-1t64 libssl3t64 \
        libcurl4-openssl-dev libssl-dev libbrotli-dev libssh2-1-dev pkg-config; \
      curl -fsSL "https://nim-lang.org/download/nim-${NIM_VERSION}-linux_${TARGETARCH}.tar.xz" -o /tmp/nim.tar.xz; \
      mkdir -p /tmp/nim && tar -xJf /tmp/nim.tar.xz -C /tmp/nim --strip-components=1; \
      curl -fsSL "https://git.sr.ht/~bptato/chawan/archive/v${CHAWAN_VERSION}.tar.gz" -o /tmp/chawan.tar.gz; \
      mkdir -p /tmp/chawan-src && tar -xzf /tmp/chawan.tar.gz -C /tmp/chawan-src --strip-components=1; \
      PATH="/tmp/nim/bin:${PATH}" make -C /tmp/chawan-src -j"$(nproc)"; \
      PATH="/tmp/nim/bin:${PATH}" make -C /tmp/chawan-src install; \
      rm -rf /tmp/nim /tmp/nim.tar.xz /tmp/chawan.tar.gz /tmp/chawan-src; \
      apt-get purge -y --auto-remove libcurl4-openssl-dev libssl-dev libbrotli-dev libssh2-1-dev pkg-config; \
      rm -rf /var/lib/apt/lists/*; \
    fi; \
    cha --version

# 4. Install mise and bake all pinned CLI/TUI tools & LSPs into read-only /opt/mise
RUN set -eux; \
    mkdir -p /opt/mise /etc/mise /tmp/mise-cache; \
    curl -fsSL https://mise.run | MISE_INSTALL_PATH=/usr/local/bin/mise sh

COPY mise.toml /etc/mise/config.toml

RUN --mount=type=secret,id=github_token \
    set -eu; \
    if [ -s /run/secrets/github_token ]; then \
      GITHUB_TOKEN="$(cat /run/secrets/github_token)"; \
      export GITHUB_TOKEN MISE_GITHUB_TOKEN="$GITHUB_TOKEN"; \
    fi; \
    export MISE_HTTP_TIMEOUT=60s MISE_FETCH_REMOTE_VERSIONS_TIMEOUT=30s; \
    attempt=1; \
    until mise install --yes; do \
      if [ "$attempt" -ge 3 ]; then \
        echo "mise install failed after ${attempt} attempts" >&2; \
        exit 1; \
      fi; \
      echo "mise install attempt ${attempt} failed; retrying in 5s..." >&2; \
      attempt=$((attempt + 1)); \
      sleep 5; \
    done; \
    mise reshim; \
    rm -rf /tmp/mise-cache; \
    chmod -R a+rX /opt/mise /etc/mise

# 5. Pre-seed latest OpenTofu via tenv into /opt/tenv-seed (copied to ~/.cache/tenv on first boot)
RUN --mount=type=secret,id=github_token \
    set -eu; \
    if [ -s /run/secrets/github_token ]; then \
      GITHUB_TOKEN="$(cat /run/secrets/github_token)"; \
      export GITHUB_TOKEN TENV_GITHUB_TOKEN="$GITHUB_TOKEN"; \
    fi; \
    mkdir -p /opt/tenv-seed; \
    TENV_ROOT=/opt/tenv-seed tenv tofu install latest; \
    chmod -R a+rX /opt/tenv-seed

# 6. Node-based DevOps LSPs (read-only /opt/npm-global; Mason disabled in Neovim)
RUN set -eux; \
    mkdir -p /opt/npm-global; \
    npm install -g --no-audit --no-fund \
      yaml-language-server \
      bash-language-server \
      dockerfile-language-server-nodejs \
      @ansible/ansible-language-server; \
    npm cache clean --force; \
    chmod -R a+rX /opt/npm-global

# 7. Python DevOps CLIs, TUIs & LSPs via uv (read-only /opt/uv-tools)
RUN set -eux; \
    mkdir -p /opt/uv-tools /opt/uv-python; \
    uv tool install posting; \
    uv tool install tftui; \
    uv tool install ansible-core; \
    uv tool install ansible-lint; \
    uv tool install basedpyright; \
    uv tool install ruff; \
    uv tool install mcp-atlassian; \
    rm -rf /root/.cache/uv; \
    chmod -R a+rX /opt/uv-tools /opt/uv-python

# 7b. Azure CLI (multi-arch: linux/amd64 & linux/arm64) in isolated Python 3.12 venv via uv
RUN set -eux; \
    uv venv --python 3.12 /opt/azure-cli; \
    uv pip install --python /opt/azure-cli/bin/python azure-cli; \
    printf '#!/bin/sh\nexec /opt/azure-cli/bin/python -Im azure.cli "$@"\n' >/usr/local/bin/az; \
    chmod 0755 /usr/local/bin/az; \
    az version; \
    rm -rf /root/.cache/uv /root/.azure; \
    chmod -R a+rX /opt/azure-cli /opt/uv-python

# 7c. KeePassX/KeePassXC runtime vault helper (pykeepass in isolated /opt/devbox-vault venv via uv)
RUN set -eux; \
    uv venv --python 3.12 /opt/devbox-vault; \
    uv pip install --python /opt/devbox-vault/bin/python pykeepass; \
    /opt/devbox-vault/bin/python -c "import pykeepass; print(pykeepass.__version__)"; \
    rm -rf /root/.cache/uv; \
    chmod -R a+rX /opt/devbox-vault /opt/uv-python

# 8. Bake christoomey/vim-tmux-navigator for seamless Ctrl-h/j/k/l between Neovim and tmux
RUN set -eux; \
    mkdir -p /opt/tmux-plugins; \
    git clone --depth 1 https://github.com/christoomey/vim-tmux-navigator.git /opt/tmux-plugins/vim-tmux-navigator; \
    rm -rf /opt/tmux-plugins/vim-tmux-navigator/.git; \
    chmod -R a+rX /opt/tmux-plugins

# 9. Create non-root dev user (works seamlessly with --userns=keep-id)
RUN groupadd --gid "${USER_GID}" "${USERNAME}" \
    && useradd --uid "${USER_UID}" --gid "${USER_GID}" --shell /usr/bin/zsh --create-home "${USERNAME}" \
    && mkdir -p \
         "/home/${USERNAME}/.aws" \
         "/home/${USERNAME}/.azure" \
         "/home/${USERNAME}/.kube" \
         "/home/${USERNAME}/.ssh" \
         "/home/${USERNAME}/.gnupg" \
         "/home/${USERNAME}/.harness" \
         "/home/${USERNAME}/.junie" \
         "/home/${USERNAME}/.jetbrains-central" \
         "/home/${USERNAME}/.local/bin" \
         "/home/${USERNAME}/.config/tmux" \
         "/home/${USERNAME}/.config/zsh" \
         "/home/${USERNAME}/.config/ezlo/specs" \
         "/home/${USERNAME}/.config/nvim" \
         "/home/${USERNAME}/.config/k9s" \
         "/home/${USERNAME}/.config/yazi" \
         "/home/${USERNAME}/.config/aerc" \
         "/home/${USERNAME}/.config/git/profile" \
         "/home/${USERNAME}/.config/glab-cli" \
         "/home/${USERNAME}/.local/state/devbox" \
         "/home/${USERNAME}/.local/share/devbox" \
         "/home/${USERNAME}/.local/share/nvim" \
         "/home/${USERNAME}/.cache" \
         "/home/${USERNAME}/src" \
         /etc/devbox/ca \
         /etc/devbox/profile-recipes \
         /usr/local/lib/devbox \
    && chmod 0700 "/home/${USERNAME}/.azure" "/home/${USERNAME}/.ssh" "/home/${USERNAME}/.gnupg" "/home/${USERNAME}/.harness" "/home/${USERNAME}/.junie" "/home/${USERNAME}/.jetbrains-central" \
    && chown -R "${USER_UID}:${USER_GID}" "/home/${USERNAME}"

# 10. Install JetBrains Junie CLI & Air CLI (multi-arch: linux-amd64 & linux-arm64) into /home/dev/.local
USER dev
RUN set -eux; \
    curl -fsSL https://junie.jetbrains.com/install.sh | bash; \
    /home/dev/.local/bin/junie --version; \
    curl -fsSL https://download.jetbrains.com/air-cli/stable/install.sh | bash; \
    /home/dev/.local/bin/air --version; \
    rm -rf /home/dev/.junie/logs /home/dev/.jetbrains-central/* /home/dev/.zshrc
USER root

# 11. Copy helper scripts and dotfiles
COPY --chmod=0755 bin/devbox-open /usr/local/bin/devbox-open
RUN ln -sf /usr/local/bin/devbox-open /usr/local/bin/xdg-open \
    && ln -sf /usr/local/bin/devbox-open /usr/local/bin/sensible-browser \
    && ln -sf /usr/local/bin/devbox-open /usr/local/bin/x-www-browser
COPY --chmod=0755 bin/junie-sync /usr/local/bin/junie-sync
COPY --chmod=0755 bin/devbox-repos /usr/local/bin/devbox-repos
COPY --chmod=0755 bin/devbox-vault /usr/local/bin/devbox-vault
COPY --chmod=0755 scripts/entrypoint.sh /usr/local/lib/devbox/entrypoint.sh
COPY --chmod=0755 scripts/doctor.sh /usr/local/lib/devbox/doctor.sh

COPY --chown=1000:1000 config/tmux/tmux.conf /home/dev/.config/tmux/tmux.conf
COPY --chown=1000:1000 config/zsh/zshrc /home/dev/.zshrc
COPY --chown=1000:1000 config/starship/starship.toml /home/dev/.config/starship.toml
COPY --chown=1000:1000 config/git/gitconfig /home/dev/.gitconfig
COPY --chown=1000:1000 config/nvim/ /home/dev/.config/nvim/
COPY --chown=1000:1000 config/k9s/ /home/dev/.config/k9s/
COPY --chown=1000:1000 config/yazi/ /home/dev/.config/yazi/
COPY --chown=1000:1000 config/aerc/ /home/dev/.config/aerc/
COPY --chown=1000:1000 --chmod=0644 config/ezlo/config.toml /home/dev/.config/ezlo/config.toml
COPY --chown=1000:1000 --chmod=0644 config/ezlo/specs/ /home/dev/.config/ezlo/specs/

# 10. Pre-bake Neovim plugins + Treesitter parsers, Zsh completion dump, tldr cache, and ezlo build gate
USER dev
WORKDIR /home/dev

ENV MISE_CACHE_DIR=/home/dev/.cache/mise \
    EZLO_CONFIG_DIR=/home/dev/.config/ezlo \
    EZLO_DATA_DIR=/home/dev/.local/state/devbox/ezlo \
    EZLO_CACHE_DIR=/home/dev/.cache/ezlo \
    EZLO_SOCKET=/tmp/ezlo-1000.sock \
    SSH_AUTH_SOCK=/tmp/devbox-ssh-agent.sock \
    XDG_RUNTIME_DIR=/tmp/devbox-runtime \
    DBUS_SESSION_BUS_ADDRESS=unix:path=/tmp/devbox-dbus.sock \
    TENV_ROOT=/home/dev/.cache/tenv \
    TENV_AUTO_INSTALL=true \
    SSL_CERT_FILE=/home/dev/.local/state/devbox/ca-bundle.pem \
    REQUESTS_CA_BUNDLE=/home/dev/.local/state/devbox/ca-bundle.pem \
    CURL_CA_BUNDLE=/home/dev/.local/state/devbox/ca-bundle.pem \
    AWS_CA_BUNDLE=/home/dev/.local/state/devbox/ca-bundle.pem \
    GIT_SSL_CAINFO=/home/dev/.local/state/devbox/ca-bundle.pem \
    NODE_EXTRA_CA_CERTS=/home/dev/.local/state/devbox/ca-bundle.pem \
    npm_config_cafile=/home/dev/.local/state/devbox/ca-bundle.pem \
    UV_NATIVE_TLS=1 \
    SHELL=/usr/bin/zsh \
    EDITOR=nvim \
    VISUAL=nvim \
    BROWSER=/usr/local/bin/devbox-open

RUN set -eux; \
    cp /etc/ssl/certs/ca-certificates.crt /home/dev/.local/state/devbox/ca-bundle.pem; \
    zsh -c 'autoload -Uz compinit && compinit -d ~/.zcompdump'; \
    mkdir -p /home/dev/.local/state/devbox/ezlo-recipes /home/dev/.local/state/devbox/ezlo /home/dev/.cache/mise; \
    ezlo check; \
    nvim --headless "+Lazy! sync" +qa; \
    nvim --headless -c "lua require('nvim-treesitter').install({'bash','dockerfile','go','hcl','helm','json','lua','markdown','markdown_inline','python','query','terraform','toml','vim','vimdoc','yaml'}):wait(300000)" +qa; \
    tldr --update || true

ENTRYPOINT ["/usr/local/lib/devbox/entrypoint.sh"]
CMD ["sleep", "infinity"]
