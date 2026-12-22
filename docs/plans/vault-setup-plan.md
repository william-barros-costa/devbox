# Planned Feature: `devbox setup <client> vault` (KeePassXC / Bitwarden)

> **Status:** Draft / Design Plan — ready to refine and implement.

---

## Original Request

> *"Is it possible to integrate with a secrets vault such as keepassXC/bitwarden to get ssh keys, PATs etc. I don't mind following a convention for these so you can auto import everything during setup vault command that would be added. For now just want to know plan and not apply it as I might need tokens to migrate you to another pc"*

---

## Proposed Plan

### 1. Command UX
Add a `vault` target to `devbox setup` in `bin/devbox` (`cmd_setup`):

- **KeePassXC:**
  ```sh
  devbox setup <client> vault --keepass ~/vaults/work.kdbx [--keyfile ~/work.keyx] [--group devbox/<client>]
  ```
- **Bitwarden (cloud or self-hosted Vaultwarden):**
  ```sh
  devbox setup <client> vault --bitwarden [--folder devbox/<client>]
  ```
- **Shared flags:**
  - `--dry-run` — lists every entry found under `devbox/<client>` and what would be configured, without writing anything.
  - `--only ssh,gitlab,harness` — selectively re-sync specific items when rotating a token or adding a key.

---

### 2. Vault Naming Convention (`devbox/<client>/`)

Create one folder/group per consulting client named **`devbox/<client>`** (overridable via `--group` / `--folder`). Every entry inside is **optional** — whatever exists gets imported, whatever is missing is cleanly skipped:

| Entry name | KeePassXC / Bitwarden fields or attachments | Imported into |
| --- | --- | --- |
| `git` | Custom fields: `name`, `email` | `profiles/<client>/git/profile.gitconfig` |
| `ssh` *(or `ssh-*`, e.g. `ssh-gitlab`, `ssh-bitbucket`)* | Attachment (or note/field): private key (`id_ed25519`), optional `.pub`, optional custom field `host` (writes `~/.ssh/config` block) | `profiles/<client>/ssh/` (`0600`) + loaded into container `ssh-agent` |
| `gpg` | Attachment (or note): armored private key (`.asc`), optional custom field `email` | Imported into `profiles/<client>/gnupg/` + Git signing enabled |
| `gitlab` | `url` / `host`, `password` (or `token` field) | `glab auth login` inside `profiles/<client>/glab-cli/` |
| `aws` | `profile`, `region`, `sso_start_url`, `sso_region`, `sso_account_id`, `sso_role_name` *(or static `access_key_id` + `secret_access_key`)* | `profiles/<client>/aws/config` (+ `credentials` if static) |
| `jira` | `url`, `username` (email), `password` (API token), `project`, `type` (`cloud`/`local`) | `profiles/<client>/state/jira/config.yml` + `JIRA_API_TOKEN` in `env` |
| `harness` | `url` (`api_url`), `account_id`, `password` (PAT), `org`, `project` | `harness auth login` / `profiles/<client>/harness/` |
| `drone` | `url` (`DRONE_SERVER`), `password` (`DRONE_TOKEN`) | `profiles/<client>/env` (`0600`) |
| `junie` | `password` (`JUNIE_API_KEY`, optional), `skills_repo` (Bitbucket URL) | `profiles/<client>/env` + runs `junie-sync` |
| `ca` | One or more `.crt` / `.pem` attachments | `profiles/<client>/ca/` (rebuilt into container CA bundle) |
| `env` | Any custom key/value fields (e.g. `DEVBOX_MOUNTS`, `DEVBOX_DNS`, `DEVBOX_DNS_SEARCH`, `DEVBOX_EXTRA_PORTS`) | `profiles/<client>/env` (`0600`) |

---

### 3. Architecture & Portability

1. **Adapter layer (one small POSIX `sh` interface per vault):**
   - `vault_keepass`: uses `keepassxc-cli` (`ls`, `show -s`, `attachment-export`). Prompts once for the DB master password (held in a local variable / stdin pipe for the single run).
   - `vault_bitwarden`: uses `bw` (official Bitwarden CLI). Uses existing `BW_SESSION` if set, otherwise runs `bw unlock --raw` once and exports `BW_SESSION` only for the subprocess lifetime, then `bw list items --folderid ...` + `bw get attachment ...`.
   - *(Same adapter pattern makes adding `1password` (`op`) trivial later — `1password-cli` is already baked in `mise.toml`.)*

2. **Zero-host-dependency fallback (optional):**
   - If `keepassxc-cli` or `bw` is installed on the host (e.g. `brew` / `apt`), `bin/devbox` uses it directly.
   - Optionally bake `keepassxc-cli` (apt) and/or `bw` (`mise`/`npm`) into `Containerfile`, allowing `devbox setup <client> vault` to run the read-only export inside an ephemeral container (mounting `.kdbx` read-only for that one command) when the host lacks the vault CLI.

3. **Reuses existing `setup_*` handlers in `bin/devbox`:**
   - Extracts secrets into a `0700` temp directory (`mktemp -d` with `trap 'rm -rf "$tmpdir"' EXIT INT TERM`) and delegates non-interactively to existing `setup_git`, `setup_ssh`, `setup_gitlab`, `setup_gpg`, `setup_aws`, `setup_jira`, `setup_harness`, `setup_drone`, and `setup_junie` handlers.
   - Fully **idempotent** — safe to re-run whenever rotating a PAT, adding a new SSH key, or onboarding a fresh machine.

---

### 4. Security Properties
- Master password / `BW_SESSION` is **never written to disk** and never persisted in `profiles/<client>/env` or inside the container.
- Temp extraction directory is `chmod 0700` and always removed via `trap` on `EXIT INT TERM`.
- Imported keys preserve strict `0600` / `0700` permissions (`ssh/`, `gnupg/`, `harness/`, `junie/`, `env`).
- Vault remains the single source of truth; each container only ever receives scoped credentials for that one client profile.

---

### 5. Existing Code Touchpoints
- `bin/devbox`:
  - `cmd_setup()` (currently dispatches `git|ssh|gitlab|gpg|aws|jira|harness|drone|junie|all`)
  - Existing non-interactive flags on `setup_*` functions (verify each handler accepts non-interactive flags or stdin for tokens/paths so `setup_vault` never blocks on interactive prompts)
  - `set_env_var()` / `read_env_var()` helpers for `profiles/<client>/env` (`0600`)
  - `profiles/<client>/` layout: `aws/`, `kube/`, `ssh/`, `gnupg/`, `harness/`, `junie/`, `glab-cli/`, `git/`, `ca/`, `recipes/`, `state/`, `env`
- `Containerfile` / `mise.toml` (only if container fallback for `keepassxc-cli` / `bw` is chosen)
- `README.md` (document the `devbox/<client>/` vault convention and examples)

---

### 6. Open Design Questions to Refine Before Implementing
1. **Which backend(s) first?** KeePassXC, Bitwarden, or both?
2. **Zero-host-install fallback?** Bake `keepassxc-cli` and/or `bw` into the `devbox` image so a fresh PC needs nothing extra installed?
3. **Passphrase-protected SSH keys?** Support an optional `passphrase` field on `ssh-*` entries (to auto-unlock into `ssh-agent` via `SSH_ASKPASS` during setup), or prefer passphrase-less client keys since the vault already encrypts them at rest?
4. **Multiple items / overrides?** E.g., multiple GitLab instances, multiple AWS profiles in one client, or kubeconfig attachments (`kube` entry)?
