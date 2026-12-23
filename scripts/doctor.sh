#!/usr/bin/env bash
# devbox doctor — automated health, TLS, Podman, ezlo, and auth verification inside the container.

set -uo pipefail

TLS_URL="${DEVBOX_DOCTOR_TLS_URL:-https://github.com}"
SHOW_VISUAL=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --tls)
      shift
      TLS_URL="${1:-$TLS_URL}"
      ;;
    --visual)
      SHOW_VISUAL=1
      ;;
    -h|--help)
      echo "Usage: doctor.sh [--tls <https-url>] [--visual]"
      exit 0
      ;;
  esac
  shift || true
done

PASS=0
WARN=0
FAIL=0

ok()   { printf '  [OK]   %s\n' "$*"; PASS=$((PASS + 1)); }
warn() { printf '  [WARN] %s\n' "$*"; WARN=$((WARN + 1)); }
fail() { printf '  [FAIL] %s\n' "$*"; FAIL=$((FAIL + 1)); }

echo "=== devbox doctor (profile: ${DEVBOX_PROFILE:-unset}) ==="

echo
echo "1. Terminal & Rendering"
if infocmp xterm-kitty >/dev/null 2>&1; then
  ok "xterm-kitty terminfo installed (TERM=${TERM:-unset}, COLORTERM=${COLORTERM:-unset})"
else
  fail "xterm-kitty terminfo missing"
fi
if tmux -V >/dev/null 2>&1; then
  ok "$(tmux -V)"
else
  fail "tmux not found"
fi
if [ "$SHOW_VISUAL" -eq 1 ]; then
  printf '  [VIS]  Truecolor: '
  for r in 0 32 64 96 128 160 192 224 255; do
    printf '\033[48;2;%d;100;%dm  \033[0m' "$r" "$((255 - r))"
  done
  printf '\n  [VIS]  Undercurl: \033[4:3m\033[58:2::243:139:168mred curly underline\033[0m\n'
  printf '  [VIS]  Hyperlink: \033]8;;%s\007%s\033]8;;\007 (Ctrl+Shift+Click in Kitty)\n' "$TLS_URL" "$TLS_URL"
fi

echo
echo "2. Core CLI / TUI Toolchain"
for bin in zsh ezlo nvim starship fzf fd rg bat eza zoxide direnv delta jq yq \
           lazygit glab devbox-repos harness drone air junie junie-sync kubectl kubie kubelogin k9s stern helm kustomize argocd flux \
           aws az assume session-manager-plugin podman docker podman-tui dive skopeo \
           tenv tofu tflint tftui ansible ansible-lint \
           sops age vault op passage devbox-vault \
           xh hurl grpcurl posting \
           yazi aerc himalaya jira mcp-atlassian iamb cha glow tldr; do
  if command -v "$bin" >/dev/null 2>&1; then
    ok "$bin -> $(command -v "$bin")"
  else
    fail "$bin missing from PATH"
  fi
done

echo
echo "3. Baked Neovim & DevOps LSPs"
for lsp in terraform-ls yaml-language-server helm_ls bash-language-server \
           docker-langserver ansible-language-server basedpyright-langserver \
           ruff lua-language-server shellcheck shfmt; do
  if command -v "$lsp" >/dev/null 2>&1; then
    ok "LSP/lint: $lsp"
  else
    fail "LSP/lint missing: $lsp"
  fi
done
if [ -d "${HOME}/.local/share/nvim/lazy/lazy.nvim" ]; then
  ok "Neovim lazy.nvim plugins baked (not shadowed by profile mounts)"
else
  fail "Neovim baked plugins missing or shadowed!"
fi

echo
echo "4. ezlo Specs & Subshell Env"
if ezlo check >/dev/null 2>&1; then
  ok "ezlo check passed (config.toml + DevOps specs valid)"
else
  fail "ezlo check failed (run: ezlo check)"
fi
if [ -d "${EZLO_DATA_DIR:-${HOME}/.local/state/devbox/ezlo}" ] && [ -w "${EZLO_DATA_DIR:-${HOME}/.local/state/devbox/ezlo}" ]; then
  ok "ezlo learning DB dir writable (${EZLO_DATA_DIR:-${HOME}/.local/state/devbox/ezlo})"
else
  fail "ezlo learning DB dir not writable"
fi
if zsh -c '[[ -n "$EZLO_DATA_DIR" && -n "$SSL_CERT_FILE" && -n "$TENV_ROOT" ]]'; then
  ok "subshell env preserved (kubie-compatible: EZLO_DATA_DIR, SSL_CERT_FILE, TENV_ROOT)"
else
  fail "subshell env missing required devbox variables"
fi

echo
echo "5. Podman Remote Connectivity"
if [ -n "${CONTAINER_HOST:-}" ] && podman info >/dev/null 2>&1; then
  ok "podman-remote connected (${CONTAINER_HOST})"
  if podman system connection list --format '{{.Name}}' 2>/dev/null | grep -qx host; then
    ok "podman-tui default connection 'host' registered"
  else
    warn "podman-tui default connection missing (run: podman system connection add --default host \$CONTAINER_HOST)"
  fi
else
  warn "podman-remote not connected (CONTAINER_HOST=${CONTAINER_HOST:-unset})"
fi

echo
echo "6. Corporate CA Bundle, Proxy & Multi-Ecosystem TLS (${TLS_URL})"
CA_BUNDLE="${HOME}/.local/state/devbox/ca-bundle.pem"
if [ -s "${CA_BUNDLE}" ]; then
  extra_count=0
  if [ -d /etc/devbox/ca ]; then
    extra_count=$(find /etc/devbox/ca -maxdepth 1 -type f \( -name '*.crt' -o -name '*.pem' \) | wc -l)
  fi
  ok "CA bundle assembled at ${CA_BUNDLE} (+${extra_count} custom cert(s))"
else
  fail "CA bundle missing at ${CA_BUNDLE}"
fi
if [ -n "${NO_PROXY:-}" ]; then
  ok "NO_PROXY=${NO_PROXY}"
else
  warn "NO_PROXY is unset"
fi

if timeout 8 curl -fsSI -o /dev/null "${TLS_URL}" 2>/dev/null; then
  ok "TLS (curl)     -> ${TLS_URL}"
else
  warn "TLS (curl) failed for ${TLS_URL} (offline, VPN down, or missing corporate CA)"
fi
if timeout 8 python3 -c "import urllib.request, ssl; ctx = ssl.create_default_context(cafile='${CA_BUNDLE}'); urllib.request.urlopen(urllib.request.Request('${TLS_URL}', method='HEAD'), timeout=6, context=ctx)" 2>/dev/null; then
  ok "TLS (python3)  -> ${TLS_URL}"
else
  warn "TLS (python3) failed for ${TLS_URL}"
fi
if timeout 8 node -e "fetch('${TLS_URL}', { method: 'HEAD' }).then(r => process.exit(r.status < 500 ? 0 : 1)).catch(() => process.exit(1))" 2>/dev/null; then
  ok "TLS (node)     -> ${TLS_URL}"
else
  warn "TLS (node) failed for ${TLS_URL}"
fi
if timeout 8 xh --headers --timeout 6 HEAD "${TLS_URL}" >/dev/null 2>&1; then
  ok "TLS (xh/rust)  -> ${TLS_URL}"
else
  warn "TLS (xh/rust) failed for ${TLS_URL}"
fi

echo
echo "7. Profile Mounts, SSH/GPG Agents, Git Identity & Client Auth"
for dir in "${HOME}/.aws" "${HOME}/.azure" "${HOME}/.kube" "${HOME}/.ssh" "${HOME}/.gnupg" "${HOME}/.harness" "${HOME}/.junie" "${HOME}/.jetbrains-central" "${HOME}/src" "${HOME}/.local/state/devbox"; do
  if [ -d "$dir" ] && [ -w "$dir" ]; then
    ok "writable: $dir"
  else
    fail "missing or not writable: $dir"
  fi
done
SSH_SOCK="/tmp/devbox-ssh-agent.sock"
if [ -S "${SSH_SOCK}" ]; then
  key_count="$(SSH_AUTH_SOCK="${SSH_SOCK}" ssh-add -l 2>/dev/null | grep -cv 'no identities' || true)"
  ok "ssh-agent running (${key_count} key(s) loaded)"
else
  warn "ssh-agent socket not running at ${SSH_SOCK}"
fi
if [ -S "/tmp/devbox-dbus.sock" ] && dbus-send --session --dest=org.freedesktop.secrets --type=method_call --print-reply /org/freedesktop/secrets org.freedesktop.DBus.Peer.Ping >/dev/null 2>&1; then
  ok "headless Secret Service active (D-Bus + gnome-keyring for JetBrains Air)"
else
  warn "headless Secret Service not active at /tmp/devbox-dbus.sock (started automatically by entrypoint.sh)"
fi
gpg_count="$(gpg --list-secret-keys --with-colons 2>/dev/null | grep -c '^sec:' || true)"
if [ "${gpg_count:-0}" -gt 0 ]; then
  ok "GPG keyring has ${gpg_count} secret key(s)"
else
  warn "No GPG secret keys configured yet (run: devbox setup ${DEVBOX_PROFILE:-<client>} gpg)"
fi
git_email="$(git config --get user.email 2>/dev/null || true)"
if [ -n "$git_email" ]; then
  ok "git user.email = ${git_email}"
else
  warn "git user.email not set yet (edit profiles/${DEVBOX_PROFILE:-<client>}/git/profile.gitconfig)"
fi

if [ -f "${HOME}/.aws/config" ] || [ -n "${AWS_PROFILE:-}" ]; then
  if arn="$(timeout 6 aws sts get-caller-identity --query Arn --output text 2>/dev/null)"; then
    ok "AWS authenticated (${arn})"
  else
    warn "AWS config present, but session expired or not logged in (run: aws sso login --use-device-code)"
  fi
else
  warn "AWS not configured yet for this profile"
fi

if [ -f "${HOME}/.azure/azureProfile.json" ]; then
  if az_sub="$(timeout 8 az account show --query 'name' -o tsv 2>/dev/null)"; then
    ok "Azure authenticated (subscription: ${az_sub})"
  else
    warn "Azure profile present, but session expired or not logged in (run: devbox setup ${DEVBOX_PROFILE:-<client>} azure)"
  fi
else
  warn "Azure CLI not configured yet for this profile"
fi

if [ -f "${HOME}/.kube/config" ] || [ -n "${KUBECONFIG:-}" ]; then
  ctx="$(kubectl config current-context 2>/dev/null || true)"
  if [ -n "$ctx" ] && timeout 6 kubectl auth can-i get pods >/dev/null 2>&1; then
    ok "Kubernetes reachable (context: ${ctx})"
  else
    warn "Kubeconfig present (context: ${ctx:-none}), but cluster unreachable or token expired"
  fi
else
  warn "Kubernetes kubeconfig not configured yet for this profile"
fi

if [ -f "${HOME}/.config/glab-cli/config.yml" ]; then
  if timeout 6 glab auth status >/dev/null 2>&1; then
    ok "GitLab CLI (glab) authenticated"
  else
    warn "GitLab CLI config present, but auth check failed (run: glab auth login)"
  fi
else
  warn "GitLab CLI (glab) not configured yet for this profile"
fi

if [ -n "${VAULT_ADDR:-}" ]; then
  if timeout 6 vault status >/dev/null 2>&1; then
    ok "Vault reachable (${VAULT_ADDR})"
  else
    warn "VAULT_ADDR set (${VAULT_ADDR}), but vault status failed"
  fi
fi

if [ -f "${HOME}/.harness/config.yaml" ] || [ -n "${HARNESS_API_KEY:-}" ]; then
  if timeout 6 harness auth status >/dev/null 2>&1; then
    ok "Harness CLI authenticated"
  else
    warn "Harness config present, but auth status failed (run: devbox setup ${DEVBOX_PROFILE:-<client>} harness)"
  fi
else
  warn "Harness CLI not configured yet for this profile"
fi

if [ -n "${DRONE_SERVER:-}" ]; then
  if timeout 6 drone info >/dev/null 2>&1; then
    ok "Drone CLI authenticated (${DRONE_SERVER})"
  else
    warn "DRONE_SERVER set (${DRONE_SERVER}), but drone info failed (run: devbox setup ${DEVBOX_PROFILE:-<client>} drone)"
  fi
fi

if [ -f "${HOME}/.jetbrains-central/tokens.enc" ]; then
  if timeout 6 air status >/dev/null 2>&1; then
    ok "JetBrains Air CLI authenticated & proxy ready"
  else
    warn "JetBrains Air tokens present, but air status failed (run: air repair or devbox setup ${DEVBOX_PROFILE:-<client>} air)"
  fi
else
  warn "JetBrains Air CLI not configured yet for this profile (run: devbox setup ${DEVBOX_PROFILE:-<client>} air)"
fi

if [ "${DEVBOX_VAULT_ENABLED:-0}" = "1" ]; then
  if out="$(devbox-vault status 2>/dev/null)"; then
    ok "${out}"
  else
    warn "KeePass vault linked but currently locked (run: vault-unlock or devbox unlock ${DEVBOX_PROFILE:-<client>})"
  fi
fi

junie_skills="$(find "${HOME}/.junie/skills" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l | tr -d ' ')"
junie_exts="$(find "${HOME}/.junie/extensions" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l | tr -d ' ')"
junie_mcps="$(python3 -c 'import json,os; p=os.path.expanduser("~/.junie/mcp/mcp.json"); print(len(json.load(open(p)).get("mcpServers",{}))) if os.path.isfile(p) else print(0)' 2>/dev/null || echo 0)"
ok "Junie CLI ready (${junie_skills} skill(s), ${junie_exts} extension(s), ${junie_mcps} MCP server(s) in ~/.junie)"

echo
echo "=== Summary: ${PASS} passed, ${WARN} warnings, ${FAIL} failed ==="
[ "$FAIL" -eq 0 ]
