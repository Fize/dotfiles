# dotfiles

Dotfile and configuration for my development environment.

## Prerequisites

Run the following on a fresh system **before** executing `install.sh`:

**macOS**

```bash
xcode-select --install          # git, curl, etc.
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"  # Homebrew
```

**Ubuntu / Debian**

```bash
sudo apt update && sudo apt install -y git curl sudo
```

**Fedora / TencentOS**

```bash
sudo dnf install -y git curl sudo
```

## Install

```bash
git clone https://github.com/Fize/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

The script will install and configure: Go, Rust, Node.js (nvm), Neovim, lazygit, zsh (Oh My Zsh), Starship, the pi agent, tmux, the terminal fonts, and on macOS the [Kaku](#kaku) terminal (reuses an existing install). All operations are idempotent — safe to re-run.

### Options

| Flag | Description |
|------|-------------|
| `--link-skills` | **Exclusive** command: interactively select skills under `~/.agents/skills` and symlink them into `~/.claude/skills`. Installs nothing. See [Skills](#skills). |
| `--target DIR` | With `--link-skills`: destination directory for the skill symlinks (default `~/.claude/skills`). |
| `--terminal-cmd <path>` | Append `export CODEBUDDY_CMD="<path>"` to `~/.zshrc` (used by `coder/claudecode.nvim` as `terminal_cmd`). Full install only. |
| `--kaku` | **Exclusive** profile (macOS only): install Kaku + its terminal fonts via Homebrew and deploy `kaku.lua` + `kaku.tmux.conf` only, skipping every other step. The full install already does this on macOS, so this profile is only needed to install Kaku without the rest. Cannot be combined with `--terminal-cmd` or `--link-skills`. |
| `-h`, `--help`, `help` | Print complete usage and exit without installing anything. Unknown flags and invalid combinations error out (exit 1) instead of falling through to a full install. |

### Non-interactive mode

```bash
NONINTERACTIVE=1 ./install.sh     # skip the initial Enter prompt, auto-backup ~/.zshrc
```

`--kaku` never prompts for Enter. Both the full install (on macOS) and `--kaku` honour
`KAKU_SKIP_INSTALL=1` to deploy the config without installing the app. The full install
honours `PI_SKIP_INSTALL=1` to skip the pi agent setup (useful in CI). `SKIP_FONTS=1` skips
the font step in both profiles (the Docker integration tests use it, since nothing in CI
renders text):

```bash
./install.sh --kaku                                      # install Kaku + fonts + config
KAKU_SKIP_INSTALL=1 SKIP_FONTS=1 ./install.sh --kaku   # config only
SKIP_FONTS=1 ./install.sh                               # full install, no fonts
```

The install log is written to `~/.dotfiles_install.log`.

## Supported Systems

- **Linux**: Ubuntu, Debian, Fedora, TencentOS
- **macOS**: Darwin (Homebrew)
- **Windows**: WSL2

Integration tests run the installer inside Docker for `ubuntu:22.04`, `debian:bookworm`, and `fedora:latest`:

```bash
./tests/docker_integration.sh
```

## What Gets Installed

| Category | Packages |
|----------|----------|
| Core | curl, unzip, zsh, ag/the_silver_searcher, bat, fd, ripgrep, fzf, eza, ccat, luajit |
| Shell tooling | shfmt (brew / apt / dnf; TencentOS falls back to a GitHub release binary) |
| Directory jumping | zoxide (`z` / `zi`), replacing the old `z` plugin and autojump |
| Multiplexer | tmux >= 3.5 (package manager if it is new enough, otherwise the packaged tmux is removed and the release is built from source into `/usr/local`) |
| Languages | Go, Rust (rustup), Node.js LTS (nvm) |
| Editors | Neovim, lazygit |
| Neovim tooling | tree-sitter-cli, ImageMagick, ghostscript, tectonic, mermaid-cli (`mmdc`) |
| Shell | Oh My Zsh, zsh-autosuggestions, zsh-syntax-highlighting, Starship |
| Agent | pi CLI and its extensions, configured from `pi-settings.json` / `pi-models.json` |

On Linux, if `nvim` is absent it is built from source (`neovim/neovim`, `stable` branch) into `/usr/local`.

`tmux.conf` requires **tmux >= 3.5** for `extended-keys-format`. Distribution packages are often older
(Fedora 3.8, macOS 3.8, Ubuntu 24.04 3.4, Debian bookworm 3.3a, Ubuntu 22.04 3.2a, TencentOS 3.4), so the
installer prefers the package manager only when it satisfies the minimum and otherwise uninstalls the packaged
tmux and compiles the latest release from source, giving every platform the same binary version.

After upgrading, restart any running tmux server so it picks up the new binary:

```bash
tmux kill-server
```

## Config Files

### Shell

| File | Target |
|------|--------|
| `config.zsh` | copied to `~/.zshrc` |
| `starship.toml` | symlinked to `~/.config/starship.toml` |

### Terminal

| File | Target |
|------|--------|
| `tmux.conf` | symlinked to `~/.tmux.conf` |
| `ghostty.config` | symlinked to `~/.config/ghostty/config` |
| `kaku.lua` | symlinked to `~/.config/kaku/kaku.lua` (macOS: deployed by the full install and `--kaku`) |
| `kaku.tmux.conf` | symlinked to `~/.config/kaku/tmux/kaku.tmux.conf` (macOS: deployed by the full install and `--kaku`) |

### Editor

| File | Target |
|------|--------|
| `init.lua`, `lua/` | `~/.config/nvim` → symlinked to the repo root |

### Agent

| File | Target |
|------|--------|
| `pi-settings.json`, `pi-models.json` | merged into `~/.pi/agent/settings.json` / `models.json` |
| skills under `~/.agents/skills` | selected `SKILL.md` directories symlinked to `~/.claude/skills` via `--link-skills` |

`install.sh` backs up any pre-existing regular file before replacing it (`.bak.<timestamp>`), so re-running is safe.

## Skills

`--link-skills` replaces the former standalone `link-skills.sh`. It scans `~/.agents/skills` recursively for `SKILL.md`, lists every skill (sorted by name) with its status, and symlinks the ones you select into the target directory.

```bash
./install.sh --link-skills                          # target: ~/.claude/skills
./install.sh --link-skills --target ~/.codex/skills # custom target
```

Selection accepts comma-separated numbers and ranges (`1,3,5-8`), plus `all` and `none`. An interactive terminal is required; cancelling makes no changes. Skills already linked to the same source are reported as such, and existing entries from other sources or duplicate skill names are never overwritten. This mode installs no packages and deploys no dotfiles. See `./install.sh help` for the full option list.

## Terminal

Ghostty is the primary configured terminal. Kaku is installed and configured automatically on
macOS by the full install, or on demand through the `--kaku` profile (see below). Also usable:
iTerm2, Windows Terminal.

The Ghostty config sets:

| Setting | Value |
|---------|-------|
| Theme | Catppuccin Mocha |
| Font | Maple Mono NF CN (Latin + CJK + Nerd Font icons, strict 2:1 CJK), installed by `install.sh` |
| Font Size | 15, Medium, ligatures disabled (`-calt`) |
| Window Theme | system, transparent titlebar, blur radius 20 |
| Padding | 20px horizontal, 2/10px vertical |
| Background Image | disabled (`cat.png` config kept: opacity 0.15, stretch) |
| Cursor | `e5c07b`, block, blink; `cursor_blaze.glsl` shader |
| Session | `quit-after-last-window-closed = false`, `window-save-state = always` |

Inline image previews from Neovim use the **Kitty graphics protocol** (`3rd/image.nvim` with `backend = "kitty"`, `processor = "magick_cli"`). This requires a Kitty-protocol terminal such as Ghostty or Kitty; tmux users also need passthrough enabled (`set -g allow-passthrough on` is already set in `tmux.conf`). Image previews require **ImageMagick** (`magick` or `convert`), and Mermaid diagram rendering requires the **Mermaid CLI** (`mmdc`). `install.sh` attempts to install both when they are missing.

Both terminal configs use **Maple Mono NF CN** (Latin + CJK + Nerd Font icons in one file).
`install.sh` installs the fonts below in both the full and `--kaku` profiles, primary first:

| Font | macOS | Linux |
|------|-------|-------|
| Maple Mono NF CN (primary, pinned to `v7.9`) | `brew install --cask font-maple-mono-nf-cn` | `MapleMono-NF-CN-unhinted.zip` narrowed to 8 weights (Regular/Medium/SemiBold/Bold + italics) into `~/.local/share/fonts` |
| LXGW WenKai Mono (fallback) | `brew install --cask font-lxgw-wenkai` | pinned `.ttf` downloads |
| Cascadia Code NF (fallback) | `brew install --cask font-cascadia-code-nf` | `CascadiaCode-2407.24.zip` |

The Linux step runs `fc-cache -f` when available; elsewhere install the primary font by hand
with `brew install --cask font-maple-mono-nf-cn` or by dropping the `.ttf` files into
`~/.local/share/fonts`. Font failures never abort the install.

## Kaku

Kaku is a macOS-only terminal with an AI assistant and a system-wide hotkey drawer. The full
install does this on macOS, and `--kaku` does it standalone:

```bash
cd ~/dotfiles && ./install.sh              # full install, includes Kaku on macOS
cd ~/dotfiles && ./install.sh --kaku       # Kaku + its config only
```

Either way the installer detects the platform first (non-macOS just skips Kaku with an
`INFO` line) and checks `brew list --cask kaku`: an existing install is reported and left
alone, so re-running never reinstalls the app. It then deploys two repo-owned files:

| Source | Target |
|--------|--------|
| `kaku.lua` | `~/.config/kaku/kaku.lua` |
| `kaku.tmux.conf` | `~/.config/kaku/tmux/kaku.tmux.conf` |

Existing regular files are backed up to `<path>.bak.<timestamp>` before replacement;
correct symlinks are left untouched. The Lua config keeps the shared terminal settings inline, then layers Kaku's bundled
defaults and Kaku-only overrides:

- `Ctrl+Cmd+K`: global hotkey to summon/hide Kaku. The bundled `Cmd+K` clear-screen
  binding is removed because `Ctrl+L` already clears the shell.
- `default_gui_startup_args = { 'start' }` and
  `quit_when_all_windows_are_closed = false`: Kaku ships no mux server and restores
  tabs/panes itself.

If the cask install fails, the config is still deployed and the run continues with a warning;
skip the app with `KAKU_SKIP_INSTALL=1` and the fonts with `SKIP_FONTS=1` for config-only runs.

The installer does not launch Kaku. Start it with `open -a Kaku` and reload the config
with `Cmd+R` (or restart the app). Kaku may rewrite these files on config-version
upgrades; re-run `./install.sh` (or `./install.sh --kaku`) to restore the symlinks if that
happens.

## Neovim

Built on [LazyVim](https://www.lazyvim.org/). Plugins are declared under `lua/plugins/`, extras are listed in `lazyvim.json` and managed via `:LazyExtra`.

### Enabled Extras

| Category | Extras |
|----------|--------|
| AI | claudecode |
| Editor | aerial, fzf, leap, neo-tree, telescope |
| Formatting | prettier |
| Lang | go, json, markdown, python, toml, yaml |
| UI | smear-cursor |
| Util | gitui |

### Custom Plugins

| File | Plugin | Notes |
|------|--------|-------|
| `claudecode.lua` | `coder/claudecode.nvim` | Keys under `<leader>cc*`; uses `CODEBUDDY_CMD` when set |
| `colorscheme.lua` | `svrana/neosolarized.nvim` | neosolarized, italic comments |
| `diagram.lua` | `3rd/diagram.nvim` | `<leader>md` renders the diagram under the cursor (markdown) |
| `image.lua` | `3rd/image.nvim` | Kitty backend, magick_cli processor |
| `markdown.lua` | `render-markdown.nvim`, treesitter latex | Disables markdown linters |
| `editor.lua` | autopairs, surround, leap, neo-tree, goyo, limelight, vim-visual-multi, interestingwords | Overrides the LazyVim leap extra mappings, which otherwise bind `s`/`S`/`gs` to non-existent `<Plug>` targets |
| `toggleterm.lua` | `akinsho/toggleterm.nvim` | `<leader>tf` float, `<leader>th` horizontal, `<leader>tv` vertical, `<leader>tn` name, `<leader>ts` select — all opened at the project root |

## Shell

- Oh My Zsh as the plugin/completion framework (`ZSH_THEME=""`); the prompt theme is Starship.
- Plugins: git, fzf, docker, kubectl, zsh-autosuggestions, zsh-syntax-highlighting (the old `z` plugin is gone).
- zoxide provides `z` / `zi`; `config.zsh` runs `eval "$(zoxide init zsh)"` when the binary is present.
- `unsetopt beep listbeep` avoids the BEL/visual-bell flash on failed completion.
- Starship is initialized from `config.zsh` and reads the repo-owned `~/.config/starship.toml`;
  this replaces the old Powerlevel10k prompt (git/status/runtime segments).
- Aliases include `ls`/`ll` → `eza`, `k` → `kubectl`, `c` → `ccat`, `ghcs`/`ghce` for GitHub Copilot.

## Tmux

Standalone `tmux.conf` (not based on a third-party framework):

- Prefix `C-b`, secondary prefix `C-a`.
- Pane split: `_` horizontal / `|` vertical (current path preserved).
- Vi-style pane navigation `h/j/k/l`, resize `H/J/K/L`.
- `allow-passthrough on`, `extended-keys` with `csi-u` format (needed by modern TUI apps).
- Mouse on, 50k scrollback, base index 1, vi mode-keys.
- Sources `~/.config/kaku/tmux/kaku.tmux.conf` for Kaku tmux integration.

## pi agent setup

The full `./install.sh` run now bootstraps the [pi](https://github.com/) coding agent; there is no
separate `pi-init.sh`. It is idempotent and will:

1. Install `@earendil-works/pi-coding-agent` via npm (Node.js is already installed by the main script).
2. Merge `pi-settings.json` into `~/.pi/agent/settings.json` (only missing keys are added).
3. Merge `pi-models.json` providers into `~/.pi/agent/models.json`.
4. Install the extensions listed in `PI_EXTENSIONS` (subagents, web-access, todo, plan-mode, lsp, usage, simplify, add-dir, autoresearch, plannotator, …).

Use `PI_SKIP_INSTALL=1 ./install.sh` to skip this step. Log: `~/.dotfiles_install.log`.

## Other Files

| File | Purpose |
|------|---------|
| `stylua.toml` | StyLua formatting config (2-space indent, 120 columns) — run `stylua lua/` before committing |
| `clash.yaml` | Proxy client config (HTTP 7890 / SOCKS5 7891) |
| `cat.png` | Ghostty background image |
| `cursor_blaze.glsl` | Ghostty custom shader |

## License

See [LICENSE](LICENSE).
