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
  "${STATE_DIR}/keyrings" \
  "${HOME}/.config/git/profile"
chmod 0700 "${STATE_DIR}/keyrings" 2>/dev/null || true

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

# 2. Ensure SSH & GPG permissions, start persistent ssh-agent, autoload passphrase-less keys, configure pinentry
if [ -d "${HOME}/.ssh" ]; then
  chmod 0700 "${HOME}/.ssh" 2>/dev/null || true
  [ -f "${HOME}/.ssh/config" ] && chmod 0600 "${HOME}/.ssh/config" 2>/dev/null || true
fi
SSH_AGENT_SOCK="/tmp/devbox-ssh-agent.sock"
export SSH_AUTH_SOCK="${SSH_AGENT_SOCK}"
rc=0
ssh-add -l >/dev/null 2>&1 || rc=$?
if [ ! -S "${SSH_AGENT_SOCK}" ] || [ "$rc" -eq 2 ]; then
  rm -f "${SSH_AGENT_SOCK}"
  ssh-agent -a "${SSH_AGENT_SOCK}" >/dev/null 2>&1 || true
fi
if [ -S "${SSH_AGENT_SOCK}" ] && [ -d "${HOME}/.ssh" ]; then
  for key in "${HOME}/.ssh"/*; do
    [ -f "$key" ] || continue
    case "$key" in *.pub|*.bak|*.old|*/config|*/known_hosts*|*/authorized_keys) continue ;; esac
    grep -q "BEGIN .*PRIVATE KEY" "$key" 2>/dev/null || continue
    chmod 0600 "$key" 2>/dev/null || true
    SSH_AUTH_SOCK="${SSH_AGENT_SOCK}" SSH_ASKPASS_REQUIRE=never ssh-add "$key" </dev/null >/dev/null 2>&1 || true
  done
fi

if [ -d "${HOME}/.gnupg" ]; then
  chmod 0700 "${HOME}/.gnupg" 2>/dev/null || true
  if [ ! -f "${HOME}/.gnupg/gpg-agent.conf" ]; then
    cat >"${HOME}/.gnupg/gpg-agent.conf" <<'EOF'
pinentry-program /usr/bin/pinentry-curses
default-cache-ttl 28800
max-cache-ttl 86400
EOF
    chmod 0600 "${HOME}/.gnupg/gpg-agent.conf" 2>/dev/null || true
  fi
fi

if [ -d "${HOME}/.azure" ]; then
  chmod 0700 "${HOME}/.azure" 2>/dev/null || true
fi
if [ -d "${HOME}/.harness" ]; then
  chmod 0700 "${HOME}/.harness" 2>/dev/null || true
fi
if [ -d "${HOME}/.junie" ]; then
  chmod 0700 "${HOME}/.junie" 2>/dev/null || true
  mkdir -p "${HOME}/.junie/skills" "${HOME}/.junie/extensions" "${HOME}/.junie/commands" "${HOME}/.junie/agents" "${HOME}/.junie/repos" "${HOME}/.junie/mcp"
fi
if [ -d "${HOME}/.jetbrains-central" ]; then
  chmod 0700 "${HOME}/.jetbrains-central" 2>/dev/null || true
fi

# 3. Link per-client tool state into profile state WITHOUT touching ~/.local/share/nvim
mkdir -p "${HOME}/.local/state" "${HOME}/.local/share" "${HOME}/.config"
if [ ! -L "${HOME}/.local/state/nvim" ]; then
  rm -rf "${HOME}/.local/state/nvim"
  ln -s "${STATE_DIR}/nvim" "${HOME}/.local/state/nvim"
fi
if [ ! -L "${HOME}/.local/share/keyrings" ]; then
  rm -rf "${HOME}/.local/share/keyrings"
  ln -s "${STATE_DIR}/keyrings" "${HOME}/.local/share/keyrings"
fi
if [ ! -L "${HOME}/.config/.jira" ]; then
  rm -rf "${HOME}/.config/.jira"
  ln -s "${STATE_DIR}/jira" "${HOME}/.config/.jira"
fi
if [ ! -L "${HOME}/.config/granted" ]; then
  rm -rf "${HOME}/.config/granted"
  ln -s "${STATE_DIR}/granted" "${HOME}/.config/granted"
fi

# 3b. Headless D-Bus session bus + GNOME Keyring Secret Service (per-client isolated; required by JetBrains Air CLI)
export XDG_RUNTIME_DIR="/tmp/devbox-runtime"
mkdir -p "${XDG_RUNTIME_DIR}"
chmod 0700 "${XDG_RUNTIME_DIR}"
if [ ! -f "${STATE_DIR}/keyrings/default" ]; then
  printf 'Default_keyring' >"${STATE_DIR}/keyrings/default"
  cat >"${STATE_DIR}/keyrings/Default_keyring.keyring" <<'EOF'
[keyring]
display-name=Default keyring
ctime=0
mtime=0
lock-on-idle=false
lock-after=false
EOF
  chmod 0600 "${STATE_DIR}/keyrings/default" "${STATE_DIR}/keyrings/Default_keyring.keyring"
fi
DBUS_SOCK="/tmp/devbox-dbus.sock"
export DBUS_SESSION_BUS_ADDRESS="unix:path=${DBUS_SOCK}"
if command -v dbus-daemon >/dev/null 2>&1; then
  if [ ! -S "${DBUS_SOCK}" ] || ! dbus-send --session --dest=org.freedesktop.DBus --type=method_call --print-reply /org/freedesktop/DBus org.freedesktop.DBus.GetId >/dev/null 2>&1; then
    rm -f "${DBUS_SOCK}"
    dbus-daemon --session --address="unix:path=${DBUS_SOCK}" --fork >/dev/null 2>&1 || true
  fi
  if [ -S "${DBUS_SOCK}" ] && command -v gnome-keyring-daemon >/dev/null 2>&1; then
    if ! dbus-send --session --dest=org.freedesktop.secrets --type=method_call --print-reply /org/freedesktop/secrets org.freedesktop.DBus.Peer.Ping >/dev/null 2>&1; then
      gnome-keyring-daemon --daemonize --components=secrets --control-directory="${XDG_RUNTIME_DIR}/keyring" >/dev/null 2>&1 || true
    fi
  fi
fi

# 3c. Clean up stale JetBrains Air proxy PID and revive local proxy if profile is already authenticated
if [ -d "${HOME}/.jetbrains-central" ] && command -v air >/dev/null 2>&1; then
  air_pid_file="${HOME}/.jetbrains-central/proxy.pid"
  air_running=0
  if [ -f "${air_pid_file}" ]; then
    air_pid="$(tr -dc '0-9' <"${air_pid_file}" 2>/dev/null || true)"
    if [ -n "${air_pid}" ] && kill -0 "${air_pid}" 2>/dev/null; then
      air_running=1
    else
      rm -f "${air_pid_file}"
    fi
  fi
  if [ "${air_running}" -eq 0 ] && [ -f "${HOME}/.jetbrains-central/tokens.enc" ]; then
    air repair >/dev/null 2>&1 &
  fi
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
