# Planned Feature: Runtime KeePassXC Vault Integration (4h RAM-Only Session)

> **Status:** Implemented (`KeePassBackend` with 4h RAM-only TTL, single-unlock SSH + GPG + PATs + Junie MCP; pluggable `VaultBackend` ready for Bitwarden later).

---

## Goal & UX Model

Keep all client secrets encrypted inside your **KeePassX / KeePassXC `.kdbx`** vault on the host — **never persisted in plaintext** inside `profiles/<client>/`.

Instead of copying tokens/keys to disk once, `devbox` uses a **timed RAM-only session (default TTL: `4h`, ~twice per 8h workday)**:

1. **One-time link per client (host):**
   ```sh
   devbox setup <client> vault --keepass ~/vaults/work.kdbx [--keyfile ~/work.keyx] [--group devbox/<client>] [--ttl 4h]
   ```
   - Saves the `.kdbx` path, group name (`devbox/<client>`), and TTL (`14400` seconds) in `profiles/<client>/env`.
   - `devbox up` / `upgrade` mounts the `.kdbx` (and optional keyfile) **read-only** into the container at `/etc/devbox/vault.kdbx:ro`.
   - Non-secret metadata (`git` name/email, corporate CA `.crt`, `ssh/config` host mappings, proxy/DNS) is synced cleanly so the container works even when locked.

2. **Day-to-day workflow (prompted ~twice a workday):**
   - **Automatic on-demand unlock:** Running any credentialed command (`git`, `ssh`, `glab`, `jira`, `harness`, `drone`, `devbox-repos`, `junie`) while the vault is locked/expired automatically prompts once for your KeePass master password, unlocks everything into RAM for 4 hours, and immediately executes your command.
   - **Manual commands inside `tmux` (or host):**
     - `vault-unlock` *(or `devbox unlock <client>`)* — unlock immediately for 4 hours (or `--ttl 2h`)
     - `vault-lock` *(or `devbox lock <client>`)* — immediately wipe RAM secrets and flush `ssh-agent`
     - `vault-status` — show locked/unlocked state, time remaining, and loaded entries
     - `vault-unlock --dry-run` — inspect what entries exist under `devbox/<client>/` without loading
   - **Starship prompt indicator:** subtle `🔒` when vault is configured and locked (disappears while unlocked).

---

## Vault Group Convention (`devbox/<client>/`)

Every entry inside the client's group is **optional** — whatever exists gets loaded into RAM on unlock, whatever is missing is skipped cleanly:

| Entry name | KeePass fields / attachments | Loaded into (RAM-only, expires after TTL) |
| --- | --- | --- |
| `git` | Custom fields: `name`, `email` | Non-secret `profiles/<client>/git/profile.gitconfig` |
| `ssh` or `ssh-*` *(e.g. `ssh-bb`, `ssh-gl`)* | Attachment: private key (`id_ed25519`), optional `.pub`, optional `host` field, optional `password` (key passphrase) | Loaded into `ssh-agent -t <TTL>` via one-shot `SSH_ASKPASS` (zero extra prompt; private key never saved to disk) |
| `gpg` | Attachment: armored private key (`.asc`), optional `password` (GPG passphrase), optional `email` | Loaded into RAM-only `GNUPGHOME=/dev/shm/devbox-vault/gnupg` (`0700`) with `allow-preset-passphrase` + `gpg-preset-passphrase` (`ttl = <TTL>`) so `git commit -S` never prompts again |
| `gitlab` | `url` / `host`, `password` (PAT) | `GITLAB_TOKEN` + `GITLAB_HOST` in `/dev/shm/devbox-vault/env` |
| `repos-*` *(e.g. `repos-bb`, `repos-gh`)* | Custom fields: `type` (`bitbucket-cloud`, `bitbucket-server`, `github`, `gitlab`, `azure-devops`), `url` / `workspace`, `username`, `password` (PAT) | `/dev/shm/devbox-vault/git-sources.json` (`0600`) read by `devbox-repos` (`git clone` in `ezlo`) |
| `jira` | `url`, `username` (email), `password` (API token), optional `auth` (`basic`/`bearer`), optional `confluence_url` | `JIRA_API_TOKEN` in `/dev/shm/devbox-vault/env` + Junie Jira MCP config in `/dev/shm/devbox-vault/mcp.json` |
| `harness` | `url`, `account_id`, `org`, `project`, `password` (PAT) | `HARNESS_API_KEY` + Harness env vars in `/dev/shm/devbox-vault/env` |
| `drone` | `url` (`DRONE_SERVER`), `password` (`DRONE_TOKEN`) | `DRONE_SERVER` + `DRONE_TOKEN` in `/dev/shm/devbox-vault/env` |
| `aws` | Static `access_key_id` + `secret_access_key` + `region` *(or non-secret SSO fields)* | `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` in `/dev/shm/devbox-vault/env` |
| `junie` | Optional `password` (`JUNIE_API_KEY`), optional `skills_repo` | `JUNIE_API_KEY` in `/dev/shm/devbox-vault/env` |
| `kube` | Attachment: kubeconfig file | `/dev/shm/devbox-vault/kubeconfig` (`0600`, added to `KUBECONFIG`) |
| `ca` | Attachment(s): corporate `.crt` / `.pem` | Non-secret `profiles/<client>/ca/` (rebuilt into CA bundle) |
| `env` | Any custom key/value fields | Exported via `/dev/shm/devbox-vault/env` (`0600`) |

*(Browser OAuth / device-code tools like JetBrains `air`, `az login`, and `aws sso` continue using their own OAuth refresh flows untouched.)*

---

## Architecture & Security Properties

1. **Pure-Python KDBX Reader (`pykeepass` in `/opt/devbox-vault` via `uv`):**
   - Multi-arch (`linux/amd64` + `linux/arm64`), ~2 MB, zero Qt/GUI libraries.
   - Reads **both KDBX 3.1 (KeePassX) and KDBX 4 (KeePassXC + Argon2 + keyfiles)** in **one single decrypt (~0.5s)** instead of re-running Argon2 per entry.
   - Clean adapter design (`KeePassBackend`) so adding `BitwardenBackend` later requires zero changes to the session manager, TTL expiry, or `devbox/<client>/` schema.

2. **RAM-Only Storage & Hard Auto-Lock (`/dev/shm/devbox-vault/`):**
   - `/dev/shm` is an in-memory `tmpfs` inside Podman on both Linux and macOS Podman Machine — secrets are never written to host disk or container overlayfs.
   - Directory mode `0700`, secret files mode `0600`.
   - `ssh-agent` enforces the TTL natively (`ssh-add -t <TTL>`).
   - A background auto-lock watcher sleeps until `expires_at`, then wipes `/dev/shm/devbox-vault/`, flushes `ssh-agent` (`ssh-add -D`), stops the RAM `gpg-agent` (`gpgconf --kill gpg-agent`), and unsets session state.
   - Master password is only read via `getpass` into Python memory during unlock and is **never** saved anywhere.

3. **Seamless Zsh Integration (`config/zsh/zshrc`):**
   - Before each command (`preexec` / prompt hook), Zsh sources `/dev/shm/devbox-vault/env` if valid (and unsets vault vars if expired/locked, so already-open `tmux` panes immediately see new unlocked credentials AND immediately lose them when locked!).
   - Lightweight wrapper functions for `git`, `ssh`, `glab`, `jira`, `harness`, `drone`, `devbox-repos`, and `junie` check `DEVBOX_VAULT_ENABLED=1`: if locked/expired, they prompt to unlock once right in place, reload the env, and run your command seamlessly.
   - `devbox-repos` and Junie MCP read from `/dev/shm/devbox-vault/` automatically when present, falling back cleanly to `~/.local/state/devbox/` / `~/.junie/mcp/` for profiles that don't use a vault.

---

## Files to Add / Update When Implementing
- `Containerfile` — install `pykeepass` into `/opt/devbox-vault` via `uv`, copy `bin/devbox-vault` to `/usr/local/bin/devbox-vault`.
- `bin/devbox-vault` — Python CLI (`unlock`, `lock`, `status`, `sync-nonsecret`) with pluggable backend interface (`KeePassBackend` now, `BitwardenBackend` later).
- `bin/devbox` — add `devbox setup <client> vault`, `devbox unlock <client>`, `devbox lock <client>`, and read-only `:ro` mount of the configured `.kdbx` (+ optional keyfile) in `cmd_up()`.
- `bin/devbox-repos` — also check `/dev/shm/devbox-vault/git-sources.json` so Bitbucket/GitHub PATs stay RAM-only.
- `config/zsh/zshrc` — live `/dev/shm/devbox-vault/env` sourcing, unset-on-lock, `vault-unlock` / `vault-lock` / `vault-status` aliases, and auto-unlock-on-demand wrappers when `DEVBOX_VAULT_ENABLED=1`.
- `config/starship/starship.toml` — subtle `🔒` badge when vault is configured and locked.
- `config/ezlo/specs/iac-secrets.ezlo` — add `devbox-vault` / `vault-unlock` / `vault-lock` / `vault-status` specs & recipes.
- `scripts/doctor.sh`, `README.md`, `AGENTS.md` — add vault health checks and docs.
