# devbox — Project Context & Agent Guidelines

This repository builds a portable, terminal-only DevOps workstation (`devbox`) packaged as a multi-arch (`linux/amd64` + `linux/arm64`) **Podman** image (`ghcr.io/william-barros-costa/devbox:latest`) paired with a POSIX `sh` host launcher (`bin/devbox`) for Linux and macOS (Podman Machine).

## Architecture & Invariants
- **One stateless image + one long-lived container per consulting client** (`devbox-<client>`), backed by an isolated host profile directory (`~/.local/share/devbox/profiles/<client>/`).
- **Golden Rule:** `devbox rm <client>` or `devbox upgrade <client>` must NEVER lose client credentials, SSH/GPG keys, kubeconfigs, AWS/Azure configs, Harness/Drone/Air/Junie configs, history, or repos.
- **Portability:** Every change must keep `linux/amd64` + `linux/arm64` builds working and keep `bin/devbox` POSIX `sh`-compatible across both Linux and macOS Podman Machine.
- **No Mason / no runtime installs:** All CLIs, TUIs, Neovim plugins, 16 Treesitter parsers, and DevOps LSPs are pre-baked at image build time (`Containerfile` + `mise.toml`).
- **CI (`build-image.yml`):** Builds natively on `ubuntu-24.04` and `ubuntu-24.04-arm`, passes `GITHUB_TOKEN` via `--secret id=github_token,env=GITHUB_TOKEN` (never baked into layers or echoed under `set -x`), retries `mise install`, runs `ezlo check` + `doctor.sh --tls`, and publishes a multi-arch manifest to GHCR.

## Hard User Preferences & Constraints
- **Portuguese keyboard with dead keys (STRICT):** NEVER bind `AltGr` characters (`[`, `]`, `{`, `}`, `\`, `@`, `#`) or dead keys (`~`, `` ` ``, `^`) in Neovim, `tmux`, `zsh`/`ezlo`, or Kitty. Use plain letters, `<Space>` chords, `-`, `Esc`, `Ctrl`+letter, and `Alt`+letter.
- **Git commands:** Always provide `git` commands on a **single line** (no `\` multi-line continuations). Do not hang running `git push` if the host SSH key requires an interactive passphrase — give the single-line command for the user to run.
- **Terminal + `tmux` + `ezlo`:**
  - `tmux` prefix stays `Ctrl-B` (zero conflict with `ezlo`'s `Ctrl-Space`, `Ctrl-G`, `Alt-H`, `Ctrl-R`).
  - `Tab` in Zsh stays bound to `_devbox_ezlo_tab_accept` (accepts highlighted/top suggestion or ghost text, while Up/Down navigate).
  - `vim-tmux-navigator` is baked in `/opt/tmux-plugins` for seamless `Ctrl-h/j/k/l` movement between Neovim splits and `tmux` panes; at outer edges Neovim auto-splits.
  - Kitty opens URLs/OSC 8 links with `Ctrl+Shift+Click` / `Shift+Click` even while `tmux` mouse mode is on.
  - All `config/ezlo/specs/*.ezlo` files must pass `ezlo check` with 0 errors and keep dynamic generators wired for every feasible argument/recipe placeholder (avoid untyped `<placeholder>` entries). Note Harness CLI 3.0 `status` column prints an icon prefix (`Status:it.status` gives raw status) and `harness execute execution:retry` requires `<pipeline/execution-id>`.
- **Neovim ergonomics:**
  - Catppuccin Mocha + `alpha-nvim` "THE KHANE" dashboard with `f`/`g`/`r`/`e`/`q` buttons (`telescope.nvim` must keep `cmd = "Telescope"`) and bottom `Recent Files (0-9)` shortcuts.
  - File explorers: `-` opens **Yazi** popup anchored to Neovim `:pwd` (`change_neovim_cwd_on_close = false`), `<Space>e` opens **Yazi** to change Neovim cwd (`change_neovim_cwd_on_close = true`), `<Space>E` opens **Oil.nvim**.
  - Visual mode `<Esc>` must always clear multicursors (if active) AND return `<Esc>` to exit Visual mode.
  - Visual mode `<Space>r` reads the selection via `vim.fn.getregion`, opens a `vim.ui.input` prompt (`Replace "<selection>" with: `), escapes pattern (`\V`) and replacement (`/\ & ~`), runs `:%s`, and clears `nohlsearch`.
  - YAML: `Chart.yaml`-aware Helm vs YAML detection, `<Space>ys` interactive YAML schema picker (GitLab CI, Drone CI, K8s, Compose, Ansible, etc.), `<Space>yf` filetype toggle, automatic + `<Space>yd` `drone lint` diagnostics.
  - Git & AI: `<Space>gg` floating `lazygit`, `<Space>gd`/`gh`/`gH`/`gq` Diffview (merge conflicts on `<Space>cn/cp/co/ct/cb/ca`), `<Space>jj` persistent right-side `tmux` Junie pane (hides to `junie-bg` keeping session alive, `Ctrl-h/l` navigation, real-time `libuv` auto-reload on disk edits), `<Space>jf` send `@file` (Visual: `@file:lines`), `<Space>jb` send all open `@buffers`, `<Space>jr` `junie --review`.

## Current State & Next Planned Feature
- **Repo state:** All 5 phases plus Harness CLI 3.0, Drone CLI + linter, Azure CLI + `kubelogin` + `setup kube`, `devbox-repos` multi-host `git clone` discovery, JetBrains Air CLI (with headless per-client D-Bus + GNOME Keyring Secret Service & macOS OAuth callback bridge in `devbox attach`) + Junie CLI (`tmux` side-pane + real-time `libuv` auto-reload + `mcp-atlassian` Jira MCP) + `junie-sync`, runtime 4h RAM-only KeePassX/KeePassXC vault (`devbox-vault` / `devbox setup <client> vault` / `devbox unlock` / `devbox lock`), full dynamic `ezlo` audit, CI `GITHUB_TOKEN` secret mount, `yazi.nvim`, dashboard `0-9` recent files, Visual `<Esc>` fix, and Visual `<Space>r` `vim.ui.input` replace are complete.
- **Vault architecture:** See [docs/plans/vault-setup-plan.md](docs/plans/vault-setup-plan.md) — `devbox-vault` uses `pykeepass` in `/opt/devbox-vault` with a pluggable `VaultBackend` interface (`KeePassBackend` implemented; `BitwardenBackend` can be added later with zero schema changes). Secrets live in RAM-only `/dev/shm/devbox-vault/` (`0700`/`0600`), auto-expire after TTL (default 4h), and unlock SSH (`ssh-agent -t`), GPG (RAM `GNUPGHOME` + `gpg-preset-passphrase`), PATs, `devbox-repos`, and Junie Jira MCP in one master-password prompt.
