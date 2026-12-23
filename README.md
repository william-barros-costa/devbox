# `devbox` — Portable Terminal-Only DevOps Workstation

A single multi-arch (`linux/amd64` + `linux/arm64`) **Podman** image and tiny POSIX `sh` launcher (`bin/devbox`) so you never have to leave the terminal — and can take your entire DevOps workstation to any new client or laptop on **Linux or macOS** in minutes.

## Mental Model (Built for Consulting)

- **1 Portable Image (`devbox`):** Contains all your CLI/TUI tools (`zsh`, `ezlo`, `tmux`, pre-baked `nvim` with 9 DevOps LSPs, `k9s`, `kubie`, `glab`, `lazygit`, `aws`, `tofu`, `podman-tui`, `yazi`, `posting`, `aerc`, `chawan`, etc.) and personal configs. Zero client secrets live in the image.
- **1 Isolated Container & Profile per Client:** Each client gets `~/.local/share/devbox/profiles/<client>/` holding only that client's `.aws`, `.kube`, `.ssh`, GitLab token, work git email, corporate CA certs, proxy/DNS settings, and `ezlo` command history.
- **Golden Rule:** Deleting and recreating a container (`devbox rm <client> && devbox up <client>`) never loses your repos, credentials, or shell history.

---

## Host Prerequisites (New Laptop)

Only **Podman** and **Kitty** are needed on the host laptop:

1. **Install `podman` and `kitty`** (plus a Nerd Font such as `JetBrainsMono Nerd Font`).
2. **Enable the Podman backend:**
   - **Linux:**
     ```sh
     systemctl --user enable --now podman.socket
     ```
   - **macOS (Apple Silicon / Intel):**
     ```sh
     podman machine init --cpus 6 --memory 12288 --disk-size 150 --rootful=false --now
     ```
     *(Enable Rosetta in Podman Machine if a client requires `amd64`-only container images.)*
3. **Add `bin/devbox` to your host `PATH`** (e.g., symlink into `~/.local/bin/devbox`), and include or copy [`config/kitty/kitty.conf`](config/kitty/kitty.conf) into `~/.config/kitty/kitty.conf`.

---

## Day 1 at a New Client (< 15 Minutes)

### 1. Build locally or pull from GHCR
```sh
# Local build:
devbox build

# Or pull your published multi-arch image:
export DEVBOX_IMAGE=ghcr.io/<your-user>/devops:latest
podman pull "$DEVBOX_IMAGE"
```

### 2. Create an isolated client profile
```sh
devbox profile new acme
```
Edit the generated files as needed:
- `~/.local/share/devbox/profiles/acme/git/profile.gitconfig` — client name/email/signing key
- `~/.local/share/devbox/profiles/acme/env` — proxy, `NO_PROXY`, default `AWS_PROFILE`, optional `DEVBOX_DNS` / `DEVBOX_DNS_SEARCH` / `DEVBOX_EXTRA_PORTS` / `DEVBOX_DOCTOR_TLS_URL`
- `~/.local/share/devbox/profiles/acme/ca/*.crt` — drop corporate MITM root CA certs here (Zscaler/Netskope/Palo Alto)
  - **macOS extra step:** run `devbox ca-trust-vm acme` so `podman pull` inside the Podman Machine VM also trusts the corporate CA.

### 3. Start, configure accounts, and attach
```sh
devbox up acme
devbox setup acme all          # guided wizard: git, ssh, gitlab (PAT + auto SSH upload), gpg, aws, jira
# Or run individually:
#   devbox setup acme git
#   devbox setup acme ssh
#   devbox setup acme gitlab
#   devbox setup acme gpg
#   devbox setup acme aws
#   devbox setup acme jira
devbox attach acme
```

### 4. Verify everything with `devbox doctor`
```sh
devbox doctor acme --visual --tls https://gitlab.acme.internal
```
Checks terminal rendering, all CLI/TUI tools, 9 Neovim LSPs, `ezlo check`, `podman-remote` + `podman-tui`, corporate CA TLS across `curl`/`python3`/`node`/`xh`, and active AWS/K8s/GitLab/Vault auth.

---

## Everyday `devbox` Commands

| Command | Purpose |
|---|---|
| `devbox list` | List all client profiles and container states |
| `devbox profile new <client>` | Create an isolated profile directory |
| `devbox up <client> [--image <ref>]` | Start (or create) `devbox-<client>` |
| `devbox attach <client>` | Attach to `tmux` inside `devbox-<client>` |
| `devbox exec <client> -- <cmd...>` | Run a command outside `tmux` (e.g., `devbox exec acme -- cha https://...`) |
| `devbox upgrade <client> [--image <ref>]` | Pull latest image and recreate container cleanly (use a dated tag to roll back) |
| `devbox setup <client> <all\|git\|ssh\|gitlab\|gpg\|aws\|azure\|kube\|jira\|harness\|drone\|air\|junie\|repos\|vault>` | Configure Git, SSH, GitLab, GPG, AWS SSO, Azure CLI, kubeconfig (AKS/EKS/file), Jira (+ Junie MCP), Harness, Drone, JetBrains Air CLI, Junie, multi-host `git clone` repo sources, and KeePassXC runtime vault |
| `devbox unlock <client> [--ttl 4h]` / `devbox lock <client>` | Unlock KeePassXC vault into RAM (SSH, GPG, PATs, MCP) for 4h / immediately lock & wipe RAM secrets |
| `devbox doctor <client> [--tls <url>] [--visual]` | Run automated environment, TLS, Podman, and auth checks |
| `devbox backup <client> [file.tar.gz]` | Archive profile configs (plus macOS named `src` volume) |
| `devbox restore <client> <file.tar.gz>` | Restore a client backup on a new laptop |
| `devbox stop <client>` / `devbox rm <client>` | Stop or remove the container (preserves profile & volumes) |
| `devbox profile rm <client> --yes` | Full teardown when rolling off a client contract |

---

## Keymap Reference (Portuguese-Keyboard Friendly)

Designed with **zero `AltGr` (`[` `]` `{` `}`) or dead-key chords** across Kitty, `tmux`, `zsh`/`ezlo`, and Neovim.

### Kitty & `tmux` (Prefix: `Ctrl-B`)
| Key | Action |
|---|---|
| `Ctrl-h / j / k / l` | Seamless navigation across Neovim splits & `tmux` panes (auto-splits at edge inside Neovim) |
| `Ctrl-B v` / `Ctrl-B s` | Split pane side-by-side / top-bottom (keeps current directory) |
| `Ctrl-B h / j / k / l` | Resize `tmux` pane by 5 |
| `Ctrl-B m` | Zoom / unzoom active `tmux` pane |
| `Ctrl-B c` / `n` / `p` | New / next / previous window |
| `Ctrl-B Esc` | Enter `vi` copy mode (`v` select, `y` yank via OSC 52, `o` unwrap/clean multi-line URL & copy via `devbox-open`) |
| `Ctrl-B d` | Detach (session keeps running) |
| `Ctrl-Shift-V` | Paste from host clipboard into container/Neovim |
| `Cmd-Click` (macOS) / `Ctrl-Shift-Click` (Linux) / `Ctrl-Shift-E` | Open URL / OSC 8 hyperlink in Kitty (mouse click or keyboard hints; works even with `tmux` mouse mode on) |

### Zsh & `ezlo`
| Key | Action |
|---|---|
| `Tab` | Accept highlighted `ezlo` row (or top suggestion / ghost text); fallback to zsh completion |
| `↑` / `↓` | Move through `ezlo` dropdown rows |
| `Ctrl-G` | `ezlo pick` interactive fill-in-the-blanks DevOps recipes |
| `Alt-H` | Token-by-token pre-flight explanation of current command line |
| `Ctrl-Space` | Directory-aware command recall on an empty prompt |
| `Alt-E` | Live per-shell `ezlo` settings menu |
| `Ctrl-R` | Inline history search (`ezlo`) |
| `Ctrl-T` / `Alt-C` | `fzf` fuzzy file finder / fuzzy `cd` |

### Neovim (Leader: `<Space>`)
| Key | Action |
|---|---|
| `<Space>` (pause) | `which-key` popup showing all named groups |
| `Ctrl-p` / `<Space>ff` / `fg` / `fb` / `fr` / `fs` | Telescope git files / all files / live grep / buffers / recent / LSP symbols |
| `-` or `<Space>e` | `oil.nvim` folder editor (`<CR>` open, `q` close, `<C-v>`/`<C-s>` split, `:w` apply renames/creates) |
| `H` / `L` | Previous / next buffer |
| `Ctrl-h / j / k / l` | Navigate Neovim splits ↔ `tmux` panes (auto-splits at edge) |
| `Ctrl-Arrows` | Resize Neovim splits |
| `<Space>cd` (`gd`) / `gr` / `<Space>ci` (`K`) | LSP definition / references / hover inspect |
| `<Space>ca` / `<Space>cr` / `<Space>cf` / `<Space>cs` | LSP code action / rename / format / document symbols |
| `<Space>dd` / `dn` / `dp` & `<Space>xx` / `xX` | Diagnostics float / next / prev & Trouble workspace/buffer drawer |
| `<Space>su` / `sj` / `sn` / `sp` / `sa` / `sal` | Multicursor above/below/next/prev/all/align (`Esc` clears) |
| `<Space>sw` (Visual) | Surround selection with `()`, `[]`, `{}`, quotes, or `<tag>` |
| `<Space>ys` / `<Space>yf` / `<Space>yd` | Pick YAML schema (GitLab/Drone/K8s/Compose/Ansible) / switch YAML filetype / run `drone lint` |
| `<Space>gg` | Floating `lazygit` inside Neovim (commit, pull, push, branch, rebase — GPG/SSH TTY safe) |
| `<Space>gd` / `gh` / `gH` / `gq` | `diffview.nvim` side-by-side diff & 3-way merge view / file history / repo history / close |
| `<Space>gb` / `gc` / `gs` | Telescope Git branches / commits / modified status |
| `<Space>cn` / `cp` / `co` / `ct` / `cb` | Merge conflict next / prev / choose ours / theirs / base (inside Diffview) |
| `<Space>hn` / `hp` / `hs` / `hr` / `hb` | Git next/prev hunk, stage, reset, blame (`gitsigns`) |
| `<Space>jj` / `jf` / `jb` / `jr` | Toggle Junie `tmux` side-pane (`Ctrl-h`/`l` between code & Junie) / send focused `@file` (or Visual `@file:lines`) / send all open `@buffers` / branch `--review` |
| `<Space>w` / `<Space>qq` / `<Space>qj` | Save (also auto-saves on `InsertLeave`) / quit window / replay `@q` macro |

---

## Included CLI & TUI Stack

| Domain | CLI | TUI |
|---|---|---|
| **Shell & Multiplexer** | `zsh`, `ezlo`, `starship`, `fzf`, `direnv`, `zoxide` | `tmux` 3.5a |
| **Editor** | 9 baked LSPs (`terraform-ls`, `yaml-ls`, `helm_ls`, `bashls`, `dockerls`, `ansiblels`, `basedpyright`, `ruff`, `lua_ls`) + `shellcheck`, `shfmt` | `nvim` (pre-baked `lazy.nvim` + 16 Treesitter parsers; Mason disabled) |
| **Files & Search** | `fd`, `rg`, `bat`, `eza` | `yazi` (`y` wrapper cds on exit) |
| **Git, GitLab & CI/CD** | `git`, `delta`, `glab`, `devbox-repos`, `harness`, `drone` (`drone lint`/`fmt`) | `lazygit`, `glab ci view`, `harness ... --ui` |
| **Kubernetes & GitOps** | `kubectl` (`k`), `kubie` (`kc`/`kn`), `kubelogin` (AKS Entra ID), `stern`, `helm`, `kustomize`, `argocd`, `flux` | `k9s` |
| **AWS & Azure** | `aws` CLI v2, `granted` (`assume`), `session-manager-plugin`, `az` (Azure CLI) | — |
| **Podman / OCI** | `podman` / `docker` (`podman-remote`), `skopeo` | `podman-tui` (`pt`), `dive` |
| **IaC & Config Mgmt** | `tenv` (`tofu` pre-seeded / `terraform` / `terragrunt`), `tflint`, `ansible`, `ansible-lint` | `tftui` |
| **Secrets & Auth** | `devbox-vault` (KeePassX/KeePassXC 4h RAM-only unlock), `sops`, `age`, `vault`, `op` (1Password), `passage` | — |
| **HTTP / API & Data** | `xh`, `hurl`, `grpcurl`, `jq`, `yq` | `posting` |
| **AI Coding Agent** | `air` (JetBrains Air CLI license proxy), `junie` (JetBrains Junie CLI), `junie-sync` (Bitbucket skills/extensions sync) | `junie` TUI in persistent `tmux` side-pane (`<Space>jj` / `jf` / `jb`, real-time buffer reload) |
| **Comms, Tickets & Docs** | `himalaya`, `jira`, `glow`, `tldr` (offline cache) | `aerc`, `iamb`, `cha` (Chawan) |

---

## Multi-Arch CI & Updates

- [`.github/workflows/build-image.yml`](.github/workflows/build-image.yml) builds natively on `ubuntu-24.04` (`amd64`) and `ubuntu-24.04-arm` (`arm64`), runs `ezlo check` + smoke tests, and publishes a unified multi-arch manifest to `ghcr.io/<owner>/<repo>` tagged `:latest`, `:YYYYMMDD-<sha>`, and `:sha-<sha>`.
- [`renovate.json`](renovate.json) opens grouped weekly PRs for `mise.toml` tools and GitHub Actions while keeping `ezlo` updates in their own PR while `ezlo` is in `0.x`.
