#!/bin/sh
# Container entrypoint (rootless, idempotent).
# Prepares per-profile CA bundle, persistent state links, and in-container ssh-agent.

set -eu

STATE_DIR="${HOME}/.local/state/devbox"
mkdir -p \
  "${STATE_DIR}/ezlo" \
  "${STATE_DIR}/zsh" \
  "${STATE_DIR}/nvim" \
  "${STATE_DIR}/jira" \
  "${STATE_DIR}/granted" \
  "${HOME}/.config/git/profile"

# 1. Assemble custom CA bundle (system roots + any corporate *.crt in /etc/devbox/ca)
CA_BUNDLE="${STATE_DIR}/ca-bundle.pem"
cp /etc/ssl/certs/ca-certificates.crt "${CA_BUNDLE}"
if [ -d /etc/devbox/ca ]; then
  for cert in /etc/devbox/ca/*.crt /etc/devbox/ca/*.pem; do
    [ -f "$cert" ] || continue
    printf '\n' >>"${CA_BUNDLE}"
    cat "$cert" >>"${CA_BUNDLE}"
  done
fi

# 2. Ensure SSH dir permissions & start a persistent per-container ssh-agent
if [ -d "${HOME}/.ssh" ]; then
  chmod 0700 "${HOME}/.ssh" 2>/dev/null || true
fi
SSH_AGENT_ENV="${STATE_DIR}/ssh-agent.env"
SSH_AGENT_SOCK="${STATE_DIR}/ssh-agent.sock"
if [ ! -S "${SSH_AGENT_SOCK}" ]; then
  rm -f "${SSH_AGENT_SOCK}"
  ssh-agent -a "${SSH_AGENT_SOCK}" >"${SSH_AGENT_ENV}" 2>/dev/null || true
fi

# 3. Link per-client tool state into profile state WITHOUT touching ~/.local/share/nvim
mkdir -p "${HOME}/.local/state" "${HOME}/.config"
if [ ! -L "${HOME}/.local/state/nvim" ]; then
  rm -rf "${HOME}/.local/state/nvim"
  ln -s "${STATE_DIR}/nvim" "${HOME}/.local/state/nvim"
fi
if [ ! -L "${HOME}/.config/.jira" ]; then
  rm -rf "${HOME}/.config/.jira"
  ln -s "${STATE_DIR}/jira" "${HOME}/.config/.jira"
fi
if [ ! -L "${HOME}/.config/granted" ]; then
  rm -rf "${HOME}/.config/granted"
  ln -s "${STATE_DIR}/granted" "${HOME}/.config/granted"
fi

# 4. Sync per-profile ezlo recipes with safe permissions (ezlo skips group/world-writable specs)
PROFILE_RECIPES="${STATE_DIR}/ezlo-recipes"
mkdir -p "${PROFILE_RECIPES}"
chmod 0700 "${PROFILE_RECIPES}"
rm -f "${PROFILE_RECIPES}"/*.ezlo 2>/dev/null || true
if [ -d /etc/devbox/profile-recipes ]; then
  for f in /etc/devbox/profile-recipes/*.ezlo; do
    [ -f "$f" ] || continue
    cp "$f" "${PROFILE_RECIPES}/$(basename "$f")"
    chmod 0600 "${PROFILE_RECIPES}/$(basename "$f")"
  done
fi

# 5. Seed tenv cache with baked OpenTofu on first boot so `tofu` works immediately offline
if [ -d /opt/tenv-seed ] && [ ! -d "${HOME}/.cache/tenv/OpenTofu" ]; then
  mkdir -p "${HOME}/.cache/tenv"
  cp -a /opt/tenv-seed/. "${HOME}/.cache/tenv/" 2>/dev/null || true
fi

# 6. Register default Podman remote connection so podman-tui v2 connects automatically
if [ -n "${CONTAINER_HOST:-}" ]; then
  podman system connection list --format '{{.Name}}' 2>/dev/null | grep -qx host \
    || podman system connection add --default host "${CONTAINER_HOST}" >/dev/null 2>&1 || true
fi

exec "$@"
