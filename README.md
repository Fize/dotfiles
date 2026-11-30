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

The script will install and configure: Go, Rust, Node.js (nvm), Neovim, lazygit, zsh (Oh My Zsh), tmux, and related tools. All operations are idempotent — safe to re-run.

### Options

| Flag | Description |
|------|-------------|
| `--terminal-cmd <path>` | Append `export CODEBUDDY_CMD="<path>"` to `~/.zshrc` (used by `coder/claudecode.nvim` as `terminal_cmd`). |
| `--wezterm` | **Exclusive** profile: install WezTerm + its fonts and deploy `wezterm.lua` only. Skips every other step (zsh, tmux, Neovim, languages). Cannot be combined with `--terminal-cmd`. |
| `-h`, `--help` | Print usage and exit without installing anything. Any unknown flag now errors out (exit 1) instead of falling through to a full install. |

### Non-interactive mode

```bash
NONINTERACTIVE=1 ./install.sh     # skip the initial Enter prompt, auto-backup ~/.zshrc
```

`--wezterm` never prompts for Enter, and honours `WEZTERM_SKIP_INSTALL=1` to deploy the
config without installing the package. `SKIP_FONTS=1` skips the font step in both profiles
(the Docker integration tests use both, since nothing in CI renders text):

```bash
./install.sh --wezterm                          # install WezTerm + fonts + config
WEZTERM_SKIP_INSTALL=1 ./install.sh --wezterm   # config only
SKIP_FONTS=1 ./install.sh                       # full install, no fonts
SKIP_FONTS=1 ./install.sh --wezterm             # WezTerm profile, no fonts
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
| Shell | Oh My Zsh, zsh-autosuggestions, zsh-syntax-highlighting, Powerlevel10k |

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

| File | Target |
|------|--------|
| `init.lua`, `lua/` | `~/.config/nvim` → symlinked to the repo root |
| `config.zsh` | copied to `~/.zshrc` |
| `p10k.zsh` | symlinked to `~/.p10k.zsh` |
| `tmux.conf` | symlinked to `~/.tmux.conf` |
| `ghostty.config` | symlinked to `~/.config/ghostty/config` |
| `wezterm.lua` | symlinked to `~/.config/wezterm/wezterm.lua` (deployed by `--wezterm`) |

`install.sh` backs up any pre-existing regular file before replacing it (`.bak.<timestamp>`), so re-running is safe.

## Terminal

Ghostty is the primary configured terminal. WezTerm is available through the `--wezterm` profile
(see below). Also usable: iTerm2, Windows Terminal.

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

## WezTerm

Installed and configured only by the exclusive `--wezterm` profile:

```bash
cd ~/dotfiles && ./install.sh --wezterm
```

Installation sources, in order of preference:

| Platform | Primary | Fallback |
|----------|---------|----------|
| macOS | `brew install --cask wezterm` | — |
| Ubuntu / Debian | official APT repo `apt.fury.io/wez` | pinned `.deb` (Ubuntu 22.04 / Debian 12) → AppImage |
| Fedora | Copr `wezfurlong/wezterm-nightly` | pinned `.rpm` → AppImage |
| TencentOS / EL9 | — | pinned `centos9` `.rpm` → AppImage (`libfuse2` required) |
| WSL | not installed (the GUI lives on Windows) | prints `winget install wez.wezterm` |

WezTerm's stable release has not moved since `20240203-110809`, so the installer pins that
version as its fallback. On Windows, install with `winget install wez.wezterm` and place this
repo's `wezterm.lua` at `%USERPROFILE%\.config\wezterm\wezterm.lua`.

Fonts installed by `--wezterm` (the full profile installs only the first row), primary first:

| Font | macOS | Linux |
|------|-------|-------|
| Maple Mono NF CN (primary, pinned to `v7.9`) | `brew install --cask font-maple-mono-nf-cn` | `MapleMono-NF-CN-unhinted.zip` narrowed to 8 weights (Regular/Medium/SemiBold/Bold + italics) into `~/.local/share/fonts` |
| LXGW WenKai Mono (fallback) | `brew install --cask font-lxgw-wenkai` | pinned `.ttf` downloads |
| Cascadia Code NF (fallback) | `brew install --cask font-cascadia-code-nf` | `CascadiaCode-2407.24.zip` |

Maple Mono NF CN is the family both terminal configs actually reference, so it is installed
first; the other two only matter when it is unavailable. Font failures never abort the install.

The config sets:

| Setting | Value |
|---------|-------|
| Color scheme | Catppuccin Mocha (built in) |
| Font | Maple Mono NF CN (Medium) with Apple/Noto Color Emoji fallback |
| Font size | 15, ligatures disabled; tab bar uses a 16pt Roboto Medium title font |
| Window | borderless with integrated buttons (`INTEGRATED_BUTTONS\|RESIZE`) |
| Tab bar | Termius-style pill tabs: dark navy bar, rounded ends drawn by `format-tab-title`, per-tab icon, active/hover states; always visible on macOS to reserve space for window buttons |
| Close behavior | no confirmation (`window_close_confirmation = 'NeverPrompt'`, `CloseCurrentPane { confirm = false }`) |
| Session | `unix_domains` + `default_gui_startup_args = { 'connect', 'unix' }`; closing the last window quits the GUI client while the mux server keeps panes/processes alive; reconnect with `wezterm connect unix` |
| Padding | 20px horizontal, 10px vertical |
| Background | solid (opacity 1.0) |
| Renderer | `max_fps = 60`; macOS uses `front_end = 'WebGpu'` (avoids the stable-build flicker on external displays, wezterm#7428 / #6863) |
| Cursor | blinking block, `#cdd6f4` / `#fab387` border |
| Bell | audible bell off; visual bell flashes on BEL (zsh `beep`/`listbeep` are disabled in `config.zsh`) |
| Scrollback | 50000 lines (same as tmux) |

Key bindings (tabs use `Cmd` on macOS, `CTRL+SHIFT` elsewhere; macOS pane shortcuts match Ghostty defaults):

| Action | Keys |
|--------|------|
| Previous / next tab | `mod+←` / `mod+→` |
| New tab / close focused pane | `mod+t` / `mod+w` (the pane closes first, then its tab, then the window) |
| Split left-right / top-bottom | macOS: `Cmd+d` / `Cmd+Shift+d`; elsewhere: `ALT+\` / `ALT+-` |
| Move between panes | macOS: `Cmd+Option+←/↓/↑/→`; elsewhere: `ALT+h/j/k/l` |
| Word jump in shell | `Opt+←` / `Opt+→` (sends `ESC b` / `ESC f` for zsh/readline) |
| Zoom pane | macOS: `Cmd+Shift+Enter`; elsewhere: `ALT+z` |
| Reload config | `mod+r` (or `CTRL+SHIFT+R`) |
| Command palette | `mod+p` |
| Search | `mod+f` |
| Fullscreen | `mod+Enter` |

Two Ghostty features have no WezTerm equivalent and are intentionally dropped:

- **Custom shaders** — `cursor_blaze.glsl` cannot be reused; WezTerm only supports post-processing
  shaders on unreleased nightly builds. The cursor uses a constant-rate blink instead.
- **`image.nvim` inline previews** — WezTerm's Kitty graphics implementation is documented by
  `image.nvim` as unsupported/slow. Use Ghostty when you need in-editor images.

Both terminal configs use **Maple Mono NF CN** (Latin + CJK + Nerd Font icons in one file).
`install.sh` installs it automatically in both profiles — the Homebrew cask on macOS, the
`v7.9` `MapleMono-NF-CN-unhinted.zip` release (only terminal-relevant weights) on Linux —
then runs `fc-cache -f`. Elsewhere do it by hand: `brew install --cask font-maple-mono-nf-cn`,
or drop the `.ttf` files into `~/.local/share/fonts`. The legacy LXGW WenKai / Cascadia Code NF
fonts are still fetched as fallbacks by `install.sh --wezterm`.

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

- Oh My Zsh with Powerlevel10k (`ZSH_THEME="powerlevel10k/powerlevel10k"`).
- Plugins: git, fzf, docker, kubectl, zsh-autosuggestions, zsh-syntax-highlighting (the old `z` plugin is gone).
- zoxide provides `z` / `zi`; `config.zsh` runs `eval "$(zoxide init zsh)"` when the binary is present.
- `unsetopt beep listbeep` avoids the BEL/visual-bell flash on failed completion.
- `WEZTERM_LOG=wezterm_client=error,warn` hides the one-time WARN when WezTerm auto-starts its mux server.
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

`pi-init.sh` bootstraps the [pi](https://github.com/) coding agent separately from the main installer:

```bash
./pi-init.sh
```

It is idempotent and will:

1. Ensure Node.js is available (nvm on Linux).
2. Install `@earendil-works/pi-coding-agent`.
3. Merge `pi-settings.json` into `~/.pi/agent/settings.json` (only missing keys are added).
4. Merge `pi-models.json` providers into `~/.pi/agent/models.json`.
5. Install the extensions listed in `PI_EXTENSIONS` (subagents, web-access, todo, plan-mode, lsp, usage, simplify, add-dir, autoresearch, plannotator, …).

Log: `~/.pi_init.log`.

## Other Files

| File | Purpose |
|------|---------|
| `stylua.toml` | StyLua formatting config (2-space indent, 120 columns) — run `stylua lua/` before committing |
| `clash.yaml` | Proxy client config (HTTP 7890 / SOCKS5 7891) |
| `cat.png` | Ghostty background image |
| `cursor_blaze.glsl` | Ghostty custom shader |

## License

See [LICENSE](LICENSE).
