#!/usr/bin/env bash
# Author: malzahar
# email: malzaharguo@gmail.com
#
# Idempotent dotfiles installer.
# Supported: macOS (Homebrew), Ubuntu, Debian, Fedora, TencentOS.
# Re-running this script is safe — it skips anything already installed.

set -euo pipefail

# ------------------------------------------------------------
# Logging
# ------------------------------------------------------------
LOG_FILE="${HOME}/.dotfiles_install.log"
log_ts() { date +'%F %T'; }
log_info()  { printf '[%s] INFO:  %s\n' "$(log_ts)" "$*" | tee -a "$LOG_FILE"; }
log_warn()  { printf '[%s] WARN:  %s\n' "$(log_ts)" "$*" | tee -a "$LOG_FILE"; }
log_error() { printf '[%s] ERROR: %s\n' "$(log_ts)" "$*" | tee -a "$LOG_FILE"; }

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------
# General — paths, platform detection and one-shot command selection.
export WORKDIR
WORKDIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export OS=""
SUPPORTED_RELEASES=("ubuntu" "debian" "fedora" "tencentos")
TERMINAL_CMD=""
# MODE selects an exclusive command: "" (full install), "kaku" or "link-skills".
MODE=""

# Terminal fonts — pinned Maple Mono NF CN release, the primary font of
# ghostty.config and kaku.lua. The archive is ~150MB, so only
# terminal-relevant weights are extracted from it.
MAPLE_FONT_VERSION="v7.9"
MAPLE_FONT_ZIP="MapleMono-NF-CN-unhinted.zip"
MAPLE_FONT_WEIGHTS=(Regular Medium SemiBold Bold Italic MediumItalic SemiBoldItalic BoldItalic)

# pi agent (integrated from the former pi-init.sh)
PI_PACKAGE="@earendil-works/pi-coding-agent"
PI_DIR="${HOME}/.pi/agent"
PI_SETTINGS_FILE="${WORKDIR}/pi-settings.json"
PI_MODELS_FILE="${WORKDIR}/pi-models.json"
PI_EXTENSIONS=(
    "npm:pi-subagents"
    "npm:pi-web-access"
    "npm:@juicesharp/rpiv-ask-user-question"
    "npm:@juicesharp/rpiv-todo"
    "npm:@narumitw/pi-plan-mode"
    "npm:@narumitw/pi-btw"
    "npm:@narumitw/pi-lsp"
    "npm:@narumitw/pi-usage"
    "npm:pi-simplify"
    "npm:pi-add-dir"
    "npm:pi-autoresearch"
    "npm:@plannotator/pi-extension"
)

# Skills — --link-skills discovers SKILL.md files under SOURCE and lets the
# user symlink selected ones flat into TARGET.
SKILLS_SOURCE_DIR="${HOME}/.agents/skills"
SKILLS_TARGET_DIR="${HOME}/.claude/skills"

# ------------------------------------------------------------
# Usage / help
# ------------------------------------------------------------
usage() {
    cat <<'EOF'
Idempotent dotfiles installer and configuration manager.
Supported: macOS (Homebrew), Ubuntu, Debian, Fedora, TencentOS.
Re-running is safe — anything already installed is skipped.

Usage: ./install.sh [command|options]

Exclusive commands (at most one; none = full install):
  --kaku                  macOS only: install Kaku + terminal fonts and deploy
                          kaku.lua + kaku.tmux.conf. Skips zsh, tmux, Neovim,
                          languages and every other full-install step. The full
                          install already does this on macOS; use --kaku only
                          when you want Kaku without the rest.
  --link-skills           Interactively select SKILL.md files found under
                          ~/.agents/skills and symlink them flat into
                          ~/.claude/skills (or --target DIR). Installs nothing.

Options:
  --terminal-cmd <path>   Append export CODEBUDDY_CMD="<path>" to ~/.zshrc
                          (used by coder/claudecode.nvim as terminal_cmd).
                          Full install only.
  --target DIR            With --link-skills: destination for skill symlinks
                          (default: ~/.claude/skills).
  -h, --help, help        Show this help and exit without doing anything.

Environment variables:
  NONINTERACTIVE=1        Full install: skip the initial Enter prompt and
                          auto-backup ~/.zshrc.
  KAKU_SKIP_INSTALL=1     Full install and --kaku on macOS: deploy the config
                          without installing the app.
  PI_SKIP_INSTALL=1       Full install: skip the pi agent setup (useful in CI).
  SKIP_FONTS=1            Skip font installation (full install and --kaku).

What the full install does:
  Installs Go, Rust, Node.js (nvm), Neovim, lazygit, zsh (Oh My Zsh), Starship,
  the pi agent, tmux (>= 3.5, built from source when needed), terminal fonts and,
  on macOS, the Kaku terminal (skipped when the cask is already installed).
  Deploys ~/.zshrc, starship.toml, tmux.conf, ghostty.config, kaku.lua,
  kaku.tmux.conf, the Neovim config and the pi agent config. Existing regular
  files are backed up first.

Examples:
  ./install.sh                                  # full install
  ./install.sh --terminal-cmd /opt/bin/agent     # full install + terminal_cmd
  NONINTERACTIVE=1 SKIP_FONTS=1 ./install.sh     # unattended full install
  ./install.sh --kaku                           # Kaku + fonts + config
  KAKU_SKIP_INSTALL=1 SKIP_FONTS=1 ./install.sh --kaku   # config only
  ./install.sh --link-skills                    # pick skills interactively
  ./install.sh --link-skills --target ~/.codex/skills
  ./install.sh help                             # this help

The install log is written to ~/.dotfiles_install.log.
EOF
}

# ------------------------------------------------------------
# Prerequisites prompt
# ------------------------------------------------------------
print_prerequisites() {
    # Exclusive profiles are one-shot commands; don't block them on an Enter prompt.
    if [[ "$MODE" == "kaku" || "$MODE" == "link-skills" ]]; then
        return 0
    fi

    log_info "System requirements check"
    log_info "Ensure the following are installed:"
    if [[ "$(uname)" == "Darwin" ]]; then
        log_info "macOS:"
        log_info "  - Git: xcode-select --install"
        log_info "  - Homebrew: https://brew.sh"
    else
        log_info "Linux:"
        log_info "  - Ubuntu/Debian: sudo apt update && sudo apt install -y git curl"
        log_info "  - Fedora: sudo dnf install -y git curl"
    fi
    if [[ "${NONINTERACTIVE:-0}" != "1" ]]; then
        log_info "Press Enter to continue or Ctrl+C to exit"
        read -r
    fi
}

# ------------------------------------------------------------
# System detection
# ------------------------------------------------------------
check_system() {
    log_info "Checking system type..."
    local system
    system="$(uname)"

    if [[ "$system" != "Linux" && "$system" != "Darwin" ]]; then
        log_error "Unsupported system: $system"
        exit 1
    fi

    if [[ "$system" == "Darwin" ]]; then
        OS="Darwin"
        log_info "Detected: macOS"
        return
    fi

    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        OS="$(. /etc/os-release && echo "$ID")"
    else
        log_error "Unknown Linux distribution (no /etc/os-release)"
        exit 1
    fi

    local found=false
    for release in "${SUPPORTED_RELEASES[@]}"; do
        if [[ "$OS" == "$release" ]]; then
            found=true
            break
        fi
    done

    if [[ "$found" != "true" ]]; then
        log_error "Unsupported Linux distribution: $OS"
        exit 1
    fi

    log_info "Detected: $OS"
}

# ------------------------------------------------------------
# Helper: check if a command exists
# ------------------------------------------------------------
ensure_cmd() {
    if ! command -v "$1" >/dev/null 2>&1; then
        log_error "Required command not found: $1"
        return 1
    fi
}

# ------------------------------------------------------------
# Package manager helpers (idempotent)
# ------------------------------------------------------------
update_pkg_cache() {
    log_info "Updating package cache..."
    case "$OS" in
        fedora|tencentos) sudo dnf makecache -y 2>/dev/null || log_warn "dnf makecache failed" ;;
        ubuntu|debian)    sudo apt update -y 2>/dev/null || log_warn "apt update failed" ;;
        Darwin)           ;; # brew doesn't need explicit cache update
    esac
}

ensure_pkg() {
    local pkg="$1"
    case "$OS" in
        Darwin)
            if brew list --formula "$pkg" >/dev/null 2>&1; then
                log_info "Already installed (brew): $pkg"
            else
                log_info "Installing (brew): $pkg"
                brew install "$pkg" || { log_warn "brew install failed: $pkg"; return 1; }
            fi
            ;;
        fedora|tencentos)
            if rpm -q "$pkg" >/dev/null 2>&1; then
                log_info "Already installed (rpm): $pkg"
            else
                log_info "Installing (dnf): $pkg"
                sudo dnf install -y "$pkg" || { log_warn "dnf install failed: $pkg"; return 1; }
            fi
            ;;
        ubuntu|debian)
            if dpkg -s "$pkg" >/dev/null 2>&1; then
                log_info "Already installed (dpkg): $pkg"
            else
                log_info "Installing (apt): $pkg"
                sudo apt install -y "$pkg" || { log_warn "apt install failed: $pkg"; return 1; }
            fi
            ;;
    esac
}

# Variant: install a brew cask (macOS only)
ensure_cask() {
    local cask="$1"
    if brew list --cask "$cask" >/dev/null 2>&1; then
        log_info "Already installed (cask): $cask"
    else
        log_info "Installing (cask): $cask"
        brew install --cask "$cask" || log_warn "brew cask install failed: $cask"
    fi
}

# ------------------------------------------------------------
# APT third-party sources (idempotent via --batch --yes)
# ------------------------------------------------------------
setup_apt_sources() {
    log_info "Setting up APT third-party sources..."
    sudo mkdir -p /etc/apt/keyrings

    # eza community repository
    curl -fsSL https://raw.githubusercontent.com/eza-community/eza/main/deb.asc \
        | sudo gpg --batch --yes --dearmor -o /etc/apt/keyrings/gierens.gpg
    echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] http://deb.gierens.de stable main" \
        | sudo tee /etc/apt/sources.list.d/gierens.list >/dev/null
    sudo chmod 644 /etc/apt/keyrings/gierens.gpg /etc/apt/sources.list.d/gierens.list

    sudo apt update -y
}

# ------------------------------------------------------------
# Core packages
# ------------------------------------------------------------
install_core_packages() {
    log_info "Installing core packages..."

    if [[ "$OS" == "Darwin" ]]; then
        local pkgs=(curl unzip zsh the_silver_searcher ccat bat fd ripgrep fzf shfmt eza luajit)
        for pkg in "${pkgs[@]}"; do ensure_pkg "$pkg"; done
    elif [[ "$OS" == "fedora" || "$OS" == "tencentos" ]]; then
        local pkgs=(curl unzip zsh the_silver_searcher bat fd-find ripgrep fzf)
        # TencentOS BaseOS/AppStream/EPOL has no shfmt (EPEL9 lacks it too) -> see install_shfmt()
        if [[ "$OS" == "fedora" ]]; then
            pkgs+=(shfmt)
        fi
        for pkg in "${pkgs[@]}"; do ensure_pkg "$pkg"; done

        # eza via COPR
        if ! command -v eza >/dev/null 2>&1; then
            if ! dnf repolist 2>/dev/null | grep -q "atim-eza"; then
                log_info "Enabling COPR repository for eza..."
                sudo dnf copr enable atim/eza -y || log_warn "Failed to enable eza COPR"
            fi
            sudo dnf install -y eza || log_warn "eza install failed"
        else
            log_info "Already installed: eza"
        fi
    else
        # Ubuntu/Debian: build tools + packages
        local build_pkgs=(software-properties-common gnupg ca-certificates ninja-build gettext gcc make g++ cmake)
        for pkg in "${build_pkgs[@]}"; do ensure_pkg "$pkg"; done

        setup_apt_sources

        local pkgs=(curl unzip zsh silversearcher-ag bat fd-find ripgrep fzf shfmt eza)
        for pkg in "${pkgs[@]}"; do ensure_pkg "$pkg"; done
    fi
}

# ------------------------------------------------------------
# zoxide (replaces z / autojump)
# Debian and Ubuntu do not package zoxide in apt, so use the
# official installer into ~/.local/bin (already on PATH) there.
# ------------------------------------------------------------
install_zoxide() {
    if command -v zoxide >/dev/null 2>&1; then
        log_info "Already installed: zoxide $(zoxide --version 2>/dev/null | head -1)"
        return 0
    fi

    log_info "Installing zoxide..."
    case "$OS" in
        Darwin|fedora|tencentos)
            ensure_pkg zoxide || log_warn "zoxide install failed"
            ;;
        ubuntu|debian)
            local bin_dir="${HOME}/.local/bin"
            mkdir -p "$bin_dir"
            if curl -fsSL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh \
                | sh -s -- --bin-dir "$bin_dir"; then
                log_info "zoxide installed to $bin_dir"
            else
                log_warn "zoxide install failed"
            fi
            ;;
    esac

    hash -r 2>/dev/null || true
    if command -v zoxide >/dev/null 2>&1; then
        log_info "zoxide available: $(command -v zoxide)"
        return 0
    fi
    log_warn "zoxide is not on PATH; add $HOME/.local/bin to PATH"
    return 1
}

# ------------------------------------------------------------
# tmux
#
# tmux.conf uses extended-keys-format, added in tmux 3.5. Distro
# package versions vary wildly:
#   brew 3.8 | fedora 3.8 | ubuntu 24.04 3.4 | debian bookworm 3.3a
#   ubuntu 22.04 3.2a | tencentos 3.4
# Strategy: use the package manager when it satisfies the minimum;
# otherwise remove the packaged tmux and build the pinned release
# from source into /usr/local so every platform ends up equivalent.
# ------------------------------------------------------------
TMUX_MIN_VERSION="3.5"
TMUX_SOURCE_FALLBACK="3.8"

# Compare dotted versions: version_ge 3.5a 3.5 -> true
version_ge() {
    local a="$1" b="$2"
    [[ -n "$a" && -n "$b" ]] || return 1

    local IFS='.'
    local -a av bv
    read -r -a av <<< "$a"
    read -r -a bv <<< "$b"

    local i n=${#av[@]}
    (( ${#bv[@]} > n )) && n=${#bv[@]}
    for (( i = 0; i < n; i++ )); do
        local x="${av[i]:-0}" y="${bv[i]:-0}"
        x="${x%%[!0-9]*}"
        y="${y%%[!0-9]*}"
        x="${x:-0}"
        y="${y:-0}"
        (( 10#$x > 10#$y )) && return 0
        (( 10#$x < 10#$y )) && return 1
    done
    return 0
}

tmux_version() {
    command -v tmux >/dev/null 2>&1 || return 1
    tmux -V 2>/dev/null | sed -E 's/^tmux[[:space:]]+//; s/[[:space:]].*$//'
}

# Remove the package-managed tmux so the source build is the only one.
tmux_remove_pkg() {
    log_info "Removing package-managed tmux..."
    case "$OS" in
        Darwin)
            brew list --formula tmux >/dev/null 2>&1 && brew uninstall tmux || true
            ;;
        fedora|tencentos)
            rpm -q tmux >/dev/null 2>&1 && sudo dnf remove -y tmux || true
            ;;
        ubuntu|debian)
            dpkg -s tmux >/dev/null 2>&1 && sudo apt remove -y tmux || true
            ;;
    esac
    hash -r 2>/dev/null || true
}

# Build deps needed for ./configure && make.
tmux_build_deps() {
    case "$OS" in
        Darwin)
            for pkg in libevent ncurses bison pkgconf autoconf automake utf8proc; do
                ensure_pkg "$pkg" || true
            done
            ;;
        fedora|tencentos)
            for pkg in libevent-devel ncurses-devel bison pkgconf-pkg-config autoconf automake gcc make utf8proc-devel; do
                ensure_pkg "$pkg" || true
            done
            ;;
        ubuntu|debian)
            for pkg in libevent-dev libncurses-dev bison pkg-config autoconf automake gcc make libutf8proc-dev; do
                ensure_pkg "$pkg" || true
            done
            ;;
    esac
}

# Latest release tag, via the /releases/latest redirect (no API rate limit).
tmux_latest_version() {
    local tag
    tag="$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
        https://github.com/tmux/tmux/releases/latest 2>/dev/null | sed 's|.*/tag/||')" || true
    if [[ -z "$tag" || "$tag" == *"github.com"* ]]; then
        tag="$TMUX_SOURCE_FALLBACK"
    fi
    printf '%s\n' "$tag"
}

install_tmux_from_source() {
    local version
    version="$(tmux_latest_version)"
    log_info "Building tmux $version from source..."

    tmux_build_deps

    local src="/tmp/tmux-${version}"
    local tarball="/tmp/tmux-${version}.tar.gz"
    rm -rf "$src" "$tarball"

    if ! curl -fsSL "https://github.com/tmux/tmux/releases/download/${version}/tmux-${version}.tar.gz" -o "$tarball"; then
        log_error "Failed to download tmux $version"
        return 1
    fi

    if ! tar -xzf "$tarball" -C /tmp; then
        log_error "Failed to extract tmux $version"
        rm -f "$tarball"
        return 1
    fi

    if ! (cd "$src" && ./configure --prefix=/usr/local >/dev/null && make -j"$(nproc 2>/dev/null || echo 2)" >/dev/null && sudo make install >/dev/null); then
        log_error "tmux build failed"
        rm -rf "$src" "$tarball"
        return 1
    fi

    rm -rf "$src" "$tarball"
    hash -r 2>/dev/null || true
    log_info "tmux installed: $(tmux -V)"
}

install_tmux() {
    log_info "Ensuring tmux >= $TMUX_MIN_VERSION (required by tmux.conf)..."

    local current
    current="$(tmux_version 2>/dev/null || true)"

    if [[ -n "$current" ]] && version_ge "$current" "$TMUX_MIN_VERSION"; then
        log_info "tmux already satisfies minimum: tmux $current"
        return 0
    fi

    # Step 1: try the package manager.
    ensure_pkg tmux || true
    hash -r 2>/dev/null || true
    current="$(tmux_version 2>/dev/null || true)"
    if [[ -n "$current" ]] && version_ge "$current" "$TMUX_MIN_VERSION"; then
        log_info "tmux from package manager is sufficient: tmux $current"
        return 0
    fi

    # Step 2: too old or missing -> source build into /usr/local.
    if [[ -n "$current" ]]; then
        log_warn "tmux $current < $TMUX_MIN_VERSION; replacing it with a source build"
        tmux_remove_pkg
    else
        log_warn "No tmux binary found; building from source"
    fi

    if ! install_tmux_from_source; then
        log_error "Could not install tmux >= $TMUX_MIN_VERSION; tmux.conf will report: invalid option: extended-keys-format"
        return 1
    fi

    current="$(tmux_version 2>/dev/null || true)"
    if [[ -n "$current" ]] && version_ge "$current" "$TMUX_MIN_VERSION"; then
        log_info "tmux installed: tmux $current"
        log_warn "Restart any running tmux server (tmux kill-server) to pick up the new binary"
        return 0
    fi

    log_error "Source build did not produce tmux >= $TMUX_MIN_VERSION (found: ${current:-none})"
    return 1
}

# ------------------------------------------------------------
# shfmt fallback for distros without a package
#   brew: shfmt | ubuntu 22.04: 3.4.3 | ubuntu 24.04: 3.8.0
#   debian bookworm: 3.6.0 | fedora: 3.7.0 | TencentOS: none
# ------------------------------------------------------------
SHFMT_FALLBACK_VERSION="v3.10.0"

install_shfmt() {
    if command -v shfmt >/dev/null 2>&1; then
        log_info "shfmt already installed: $(shfmt --version 2>/dev/null || echo unknown)"
        return 0
    fi

    # Everything except TencentOS ships shfmt in its package manager.
    if [[ "$OS" != "tencentos" ]]; then
        return 0
    fi

    log_info "Installing shfmt (not packaged for $OS)..."

    local arch
    arch="$(uname -m)"
    case "$arch" in
        x86_64)        arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *)             arch="" ;;
    esac

    # 1) Prebuilt binary from GitHub releases
    if [[ -n "$arch" ]]; then
        local version
        version="$(curl -fsSL https://api.github.com/repos/mvdan/sh/releases/latest 2>/dev/null \
            | grep '"tag_name"' | sed -E 's/.*"([^"]+)".*/\1/')" || true
        if [[ -z "$version" ]]; then
            version="$SHFMT_FALLBACK_VERSION"
            log_warn "Failed to query latest shfmt version (GitHub API rate limit?), using $version"
        fi

        local url="https://github.com/mvdan/sh/releases/download/${version}/shfmt_${version}_linux_${arch}"
        log_info "Downloading shfmt $version..."
        if curl -fsSL "$url" -o /tmp/shfmt \
            && sudo install -m 0755 /tmp/shfmt /usr/local/bin/shfmt; then
            rm -f /tmp/shfmt
            log_info "shfmt installed: $(shfmt --version)"
            return 0
        fi
        rm -f /tmp/shfmt
        log_warn "shfmt release download failed, falling back to go install"
    fi

    # 2) go install fallback
    if command -v go >/dev/null 2>&1; then
        log_info "Installing shfmt via go install..."
        if GOBIN=/tmp/shfmt-gobin go install "mvdan.cc/sh/v3/cmd/shfmt@${SHFMT_FALLBACK_VERSION}" \
            && sudo install -m 0755 /tmp/shfmt-gobin/shfmt /usr/local/bin/shfmt; then
            rm -rf /tmp/shfmt-gobin
            log_info "shfmt installed: $(shfmt --version)"
            return 0
        fi
        rm -rf /tmp/shfmt-gobin
    fi

    log_warn "shfmt install failed (non-critical, shell formatting unavailable)"
    return 0
}

# ------------------------------------------------------------
# Go (macOS: brew / Linux: official binary)
# ------------------------------------------------------------
install_go() {
    if command -v go >/dev/null 2>&1; then
        log_info "Go already installed: $(go version)"
        return 0
    fi

    log_info "Installing Go..."
    if [[ "$OS" == "Darwin" ]]; then
        ensure_pkg go
    else
        local arch
        arch="$(uname -m)"
        case "$arch" in
            x86_64)  arch="amd64" ;;
            aarch64|arm64) arch="arm64" ;;
            *) log_error "Unsupported architecture for Go: $arch"; return 1 ;;
        esac

        local version
        version="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1)"
        log_info "Downloading Go $version for linux-$arch..."
        curl -fsSL "https://go.dev/dl/${version}.linux-${arch}.tar.gz" -o /tmp/go.tar.gz
        sudo rm -rf /usr/local/go
        sudo tar -C /usr/local -xzf /tmp/go.tar.gz
        rm -f /tmp/go.tar.gz

        # Make go available in current session
        export PATH="/usr/local/go/bin:$PATH"
        log_info "Go installed: $(go version)"
    fi
}

# ------------------------------------------------------------
# Rust (rustup, all platforms)
# ------------------------------------------------------------
install_rust() {
    if command -v cargo >/dev/null 2>&1; then
        log_info "Rust already installed: $(rustc --version 2>/dev/null || echo 'unknown')"
        return 0
    fi

    log_info "Installing Rust via rustup..."
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
    # shellcheck disable=SC1091
    source "$HOME/.cargo/env"
    log_info "Rust installed: $(rustc --version)"
}

# ------------------------------------------------------------
# Node.js (macOS: brew / Linux: nvm)
# ------------------------------------------------------------
install_node() {
    if [[ "$OS" == "Darwin" ]]; then
        ensure_pkg node
        return
    fi

    # Linux: use nvm
    export NVM_DIR="${HOME}/.nvm"

    if [[ ! -d "$NVM_DIR" ]]; then
        log_info "Installing nvm..."
        curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
    else
        log_info "nvm already installed"
    fi

    # Load nvm into current session
    # shellcheck disable=SC1091
    [ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"

    if ! command -v node >/dev/null 2>&1; then
        log_info "Installing Node.js LTS via nvm..."
        nvm install --lts
    else
        log_info "Node.js already installed: $(node --version)"
    fi
}

# ------------------------------------------------------------
# Neovim (macOS: brew / Linux: source build)
# ------------------------------------------------------------
install_neovim() {
    if command -v nvim >/dev/null 2>&1; then
        log_info "Neovim already installed: $(nvim --version | head -1)"
        return 0
    fi

    log_info "Installing Neovim..."
    if [[ "$OS" == "Darwin" ]]; then
        ensure_pkg neovim
    else
        # Ensure build dependencies
        case "$OS" in
            fedora|tencentos)
                local deps=(cmake gcc gcc-c++ make gettext ninja-build unzip curl)
                for dep in "${deps[@]}"; do ensure_pkg "$dep"; done
                ;;
            ubuntu|debian)
                local deps=(cmake ninja-build gettext gcc g++ make unzip curl)
                for dep in "${deps[@]}"; do ensure_pkg "$dep"; done
                ;;
        esac

        local nvim_src="$HOME/neovim"
        if [[ -d "$nvim_src" ]]; then
            log_info "Neovim source directory exists, pulling latest..."
            if cd "$nvim_src"; then
                git pull --ff-only || log_warn "git pull failed, using existing source"
            fi
        else
            log_info "Cloning Neovim..."
            git clone https://github.com/neovim/neovim.git "$nvim_src" || { log_error "clone neovim failed"; return 1; }
        fi

        cd "$nvim_src" || return 1
        git checkout stable || log_warn "checkout stable failed"
        if ! make CMAKE_BUILD_TYPE=RelWithDebInfo; then
            log_error "neovim build failed"
            return 1
        fi
        if ! sudo make install; then
            log_error "neovim install failed"
            return 1
        fi
        cd "$WORKDIR" || true

        sudo ln -sf /usr/local/bin/nvim /usr/bin/nvim 2>/dev/null || true
        log_info "Neovim installed: $(nvim --version | head -1)"
    fi
}

# ------------------------------------------------------------
# lazygit
# ------------------------------------------------------------
install_lazygit() {
    if command -v lazygit >/dev/null 2>&1; then
        log_info "lazygit already installed"
        return 0
    fi

    log_info "Installing lazygit..."
    if [[ "$OS" == "Darwin" ]]; then
        ensure_pkg lazygit
    elif [[ "$OS" == "fedora" || "$OS" == "tencentos" ]]; then
        if ! dnf repolist 2>/dev/null | grep -q "atim-lazygit"; then
            sudo dnf copr enable atim/lazygit -y || log_warn "Failed to enable lazygit COPR"
        fi
        sudo dnf install -y lazygit || log_warn "lazygit install failed"
    else
        # Ubuntu/Debian: install from GitHub release
        local arch
        arch="$(uname -m)"
        case "$arch" in
            x86_64)  arch="x86_64" ;;
            aarch64|arm64) arch="arm64" ;;
            *) log_warn "Unsupported arch for lazygit: $arch"; return 0 ;;
        esac

        local version
        version="$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest 2>/dev/null \
            | grep '"tag_name"' | sed -E 's/.*"v([^"]+)".*/\1/')" || true
        if [[ -z "$version" ]]; then
            log_warn "Failed to get lazygit latest version (GitHub API rate limit?), skipping"
            return 0
        fi
        log_info "Downloading lazygit v$version..."
        if curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${version}/lazygit_${version}_Linux_${arch}.tar.gz" -o /tmp/lazygit.tar.gz \
            && tar -xzf /tmp/lazygit.tar.gz -C /tmp lazygit \
            && sudo install /tmp/lazygit /usr/local/bin/lazygit; then
            rm -f /tmp/lazygit /tmp/lazygit.tar.gz
            log_info "lazygit installed: $(lazygit --version | head -1)"
        else
            log_warn "lazygit install failed"
            rm -f /tmp/lazygit /tmp/lazygit.tar.gz
        fi
    fi
}

# ------------------------------------------------------------
# Neovim checkhealth tools
# ------------------------------------------------------------
install_nvim_tools() {
    log_info "Installing Neovim checkhealth dependencies..."

    # Ensure build dependencies for cargo-compiled tools (tree-sitter-cli needs libclang)
    if [[ "$OS" != "Darwin" ]]; then
        log_info "Installing cargo build dependencies..."
        case "$OS" in
            fedora|tencentos)
                local deps=(clang-devel pkg-config)
                for dep in "${deps[@]}"; do ensure_pkg "$dep" || true; done
                ;;
            ubuntu|debian)
                local deps=(libclang-dev pkg-config)
                for dep in "${deps[@]}"; do ensure_pkg "$dep" || true; done
                ;;
        esac
    fi

    # imagemagick
    if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
        log_info "Installing imagemagick..."
        case "$OS" in
            Darwin)          ensure_pkg imagemagick || true ;;
            fedora|tencentos) ensure_pkg ImageMagick || true ;;
            ubuntu|debian)   ensure_pkg imagemagick || true ;;
        esac
    else
        log_info "Already installed: imagemagick"
    fi

    # ghostscript
    if ! command -v gs >/dev/null 2>&1; then
        log_info "Installing ghostscript..."
        ensure_pkg ghostscript || true
    else
        log_info "Already installed: ghostscript"
    fi

    # tectonic (macOS: brew / Linux: GitHub release binary)
    if ! command -v tectonic >/dev/null 2>&1; then
        log_info "Installing tectonic..."
        if [[ "$OS" == "Darwin" ]]; then
            ensure_pkg tectonic || true
        else
            local arch
            arch="$(uname -m)"
            local tectonic_target=""
            case "$arch" in
                x86_64)  tectonic_target="x86_64-unknown-linux-gnu" ;;
                aarch64) tectonic_target="aarch64-unknown-linux-musl" ;;
            esac
            if [[ -n "$tectonic_target" ]]; then
                local tec_version
                tec_version="$(curl -fsSL https://api.github.com/repos/tectonic-typesetting/tectonic/releases/latest 2>/dev/null \
                    | grep '"tag_name"' | sed 's/.*"tectonic@\([^"]*\)".*/\1/')" || true
                if [[ -n "$tec_version" ]]; then
                    local tec_url="https://github.com/tectonic-typesetting/tectonic/releases/download/tectonic%40${tec_version}/tectonic-${tec_version}-${tectonic_target}.tar.gz"
                    if curl -fsSL "$tec_url" -o /tmp/tectonic.tar.gz \
                        && tar -xzf /tmp/tectonic.tar.gz -C /tmp \
                        && sudo install /tmp/tectonic /usr/local/bin/tectonic; then
                        rm -f /tmp/tectonic /tmp/tectonic.tar.gz
                        log_info "tectonic installed"
                    else
                        log_warn "tectonic install failed"
                        rm -f /tmp/tectonic /tmp/tectonic.tar.gz
                    fi
                else
                    log_warn "Failed to get tectonic version"
                fi
            else
                log_warn "Unsupported architecture for tectonic: $arch"
            fi
        fi
    else
        log_info "Already installed: tectonic"
    fi

    # tree-sitter-cli
    if ! command -v tree-sitter >/dev/null 2>&1; then
        log_info "Installing tree-sitter-cli..."
        cargo install tree-sitter-cli || log_warn "tree-sitter-cli install failed"
    else
        log_info "Already installed: tree-sitter"
    fi

    # mermaid-cli
    if ! command -v mmdc >/dev/null 2>&1; then
        log_info "Installing mermaid-cli..."
        npm install -g @mermaid-js/mermaid-cli || log_warn "mermaid-cli install failed"
    else
        log_info "Already installed: mmdc"
    fi
}

setup_pi() {
    if [[ "${PI_SKIP_INSTALL:-0}" == "1" ]]; then
        log_warn "PI_SKIP_INSTALL=1; skipping pi setup"
        return 0
    fi
    if ! command -v npm >/dev/null 2>&1; then
        log_error "npm is required for pi setup"
        return 1
    fi

    pi_install_cli || return 1
    pi_apply_settings || return 1
    pi_apply_providers || return 1
    pi_install_extensions
}

# ------------------------------------------------------------
# pi CLI
# ------------------------------------------------------------
pi_install_cli() {
    if command -v pi >/dev/null 2>&1; then
        log_info "pi already installed: $(pi --version 2>&1 | head -1)"
        return 0
    fi

    log_info "Installing pi CLI..."
    npm install -g "$PI_PACKAGE" || { log_error "npm install -g $PI_PACKAGE failed"; return 1; }
    log_info "pi installed: $(pi --version 2>&1 | head -1)"
}

# ------------------------------------------------------------
# Default settings (merge-only, never overwrites existing keys)
# pi-settings.json  -> ~/.pi/agent/settings.json
# pi-models.json    -> ~/.pi/agent/models.json
# Both mirror the structure of pi's own config files.
# ------------------------------------------------------------
pi_apply_settings() {
    local settings_file="${PI_DIR}/settings.json"

    if [[ ! -f "$PI_SETTINGS_FILE" ]]; then
        log_warn "Config file not found: $PI_SETTINGS_FILE, skipping"
        return 0
    fi

    mkdir -p "$PI_DIR"
    [[ -f "$settings_file" ]] || printf '{}\n' > "$settings_file"

    log_info "Applying settings from $PI_SETTINGS_FILE..."

    local merged added
    merged="$(mktemp)"
    added="$(PI_SETTINGS_FILE="$PI_SETTINGS_FILE" PI_MERGED="$merged" node -e '
        const fs = require("fs");
        const settings = JSON.parse(fs.readFileSync(0, "utf8"));
        const defaults = JSON.parse(fs.readFileSync(process.env.PI_SETTINGS_FILE, "utf8"));
        const added = [];
        for (const [key, value] of Object.entries(defaults)) {
            if (!(key in settings)) {
                settings[key] = value;
                added.push(key);
            }
        }
        fs.writeFileSync(process.env.PI_MERGED, JSON.stringify(settings, null, 2) + "\n");
        process.stdout.write(added.join(" "));
    ' < "$settings_file" 2>/dev/null)" || { rm -f "$merged"; log_error "failed to merge settings (invalid JSON in $settings_file or $PI_SETTINGS_FILE)"; return 1; }

    if [[ -z "$added" ]]; then
        rm -f "$merged"
        log_info "Settings already present"
        return 0
    fi

    cp "$settings_file" "${settings_file}.bak.$(date +%Y%m%d%H%M%S)"
    mv "$merged" "$settings_file"
    log_info "Settings added: $added"
}

# ------------------------------------------------------------
# Custom providers (merge-only, keyed by provider id and model id)
# ------------------------------------------------------------
pi_apply_providers() {
    local models_file="${PI_DIR}/models.json"

    if [[ ! -f "$PI_MODELS_FILE" ]]; then
        log_warn "Config file not found: $PI_MODELS_FILE, skipping"
        return 0
    fi

    mkdir -p "$PI_DIR"
    [[ -f "$models_file" ]] || printf '{}\n' > "$models_file"

    log_info "Applying providers from $PI_MODELS_FILE..."

    local merged added
    merged="$(mktemp)"
    added="$(PI_MODELS_FILE="$PI_MODELS_FILE" PI_MERGED="$merged" node -e '
        const fs = require("fs");
        const models = JSON.parse(fs.readFileSync(0, "utf8"));
        const config = JSON.parse(fs.readFileSync(process.env.PI_MODELS_FILE, "utf8"));
        models.providers ??= {};
        const added = [];
        for (const [id, definition] of Object.entries(config.providers ?? {})) {
            const existing = models.providers[id];
            if (!existing) {
                models.providers[id] = definition;
                added.push(id);
                continue;
            }
            const known = new Set((existing.models ?? []).map((model) => model.id));
            const newModels = (definition.models ?? []).filter((model) => !known.has(model.id));
            if (newModels.length > 0) {
                existing.models = [...(existing.models ?? []), ...newModels];
                added.push(id + "(+" + newModels.map((model) => model.id).join(",") + ")");
            }
        }
        fs.writeFileSync(process.env.PI_MERGED, JSON.stringify(models, null, 2) + "\n");
        process.stdout.write(added.join(" "));
    ' < "$models_file" 2>/dev/null)" || { rm -f "$merged"; log_error "failed to merge providers (invalid JSON in $models_file or $PI_MODELS_FILE)"; return 1; }

    if [[ -z "$added" ]]; then
        rm -f "$merged"
        log_info "Providers already present"
        return 0
    fi

    cp "$models_file" "${models_file}.bak.$(date +%Y%m%d%H%M%S)"
    mv "$merged" "$models_file"
    log_info "Providers added: $added"
}

# ------------------------------------------------------------
# pi extensions
# ------------------------------------------------------------
pi_install_extensions() {
    log_info "Installing pi extensions..."

    local installed
    installed="$(pi list 2>/dev/null || true)"

    for ext in "${PI_EXTENSIONS[@]}"; do
        if printf '%s\n' "$installed" | grep -qF "  $ext"; then
            log_info "Already installed (pi): $ext"
        else
            log_info "Installing (pi): $ext"
            pi install "$ext" || log_warn "pi install failed: $ext"
        fi
    done
}

# ------------------------------------------------------------
# Starship prompt
# ------------------------------------------------------------
install_starship() {
    if command -v starship >/dev/null 2>&1; then
        log_info "Starship already installed: $(starship --version | head -1)"
        return 0
    fi

    log_info "Installing Starship..."
    if [[ "$OS" == "Darwin" ]]; then
        ensure_pkg starship || { log_warn "brew install starship failed"; return 1; }
    else
        local bin_dir="$HOME/.local/bin"
        mkdir -p "$bin_dir"
        if ! curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$bin_dir"; then
            log_warn "Starship installer failed"
            return 1
        fi
    fi

    hash -r 2>/dev/null || true
    command -v starship >/dev/null 2>&1 || { log_warn "Starship not found after install"; return 1; }
    log_info "Starship installed: $(starship --version | head -1)"
    return 0
}

setup_starship_config() {
    deploy_config_link "${WORKDIR}/starship.toml" "$HOME/.config/starship.toml" "Starship config"
}

# ------------------------------------------------------------
# Zsh setup (Oh My Zsh + plugins + config)
# ------------------------------------------------------------
setup_zsh() {
    log_info "Setting up zsh..."

    # Install Oh My Zsh (idempotent: skip if directory exists)
    if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
        log_info "Installing Oh My Zsh..."
        RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended \
            || log_warn "Oh My Zsh install failed"
    else
        log_info "Oh My Zsh already installed"
    fi

    # Install zsh plugins (idempotent: skip if directory exists)
    local zsh_custom="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

    if [[ ! -d "${zsh_custom}/plugins/zsh-autosuggestions" ]]; then
        log_info "Cloning zsh-autosuggestions..."
        git clone https://github.com/zsh-users/zsh-autosuggestions "${zsh_custom}/plugins/zsh-autosuggestions" \
            || log_warn "zsh-autosuggestions clone failed"
    else
        log_info "zsh-autosuggestions already installed"
    fi

    if [[ ! -d "${zsh_custom}/plugins/zsh-syntax-highlighting" ]]; then
        log_info "Cloning zsh-syntax-highlighting..."
        git clone https://github.com/zsh-users/zsh-syntax-highlighting.git "${zsh_custom}/plugins/zsh-syntax-highlighting" \
            || log_warn "zsh-syntax-highlighting clone failed"
    else
        log_info "zsh-syntax-highlighting already installed"
    fi

    # Deploy .zshrc from template
    if [[ -f "$HOME/.zshrc" && ! -L "$HOME/.zshrc" ]]; then
        if [[ "${NONINTERACTIVE:-0}" == "1" ]]; then
            # Non-interactive mode: backup and overwrite automatically
            local backup
            backup="$HOME/.zshrc.bak.$(date +%Y%m%d%H%M%S)"
            log_info "Backing up existing .zshrc to $backup"
            cp "$HOME/.zshrc" "$backup"
        else
            # Interactive mode: ask user
            printf '[%s] INFO:  ~/.zshrc already exists. Replace with config.zsh? [y/N] ' "$(log_ts)"
            local answer
            read -r answer
            case "$answer" in
                [yY]|[yY][eE][sS])
                    local backup
                    backup="$HOME/.zshrc.bak.$(date +%Y%m%d%H%M%S)"
                    log_info "Backing up existing .zshrc to $backup"
                    cp "$HOME/.zshrc" "$backup"
                    ;;
                *)
                    log_info "Skipping .zshrc deployment (user declined)"
                    # Continue with the rest of the environment setup
                    ;;
            esac
        fi
    else
        log_info "Deploying config.zsh -> ~/.zshrc"
        cp -f "${WORKDIR}/config.zsh" "$HOME/.zshrc"

        # Append CodeBuddy terminal command if specified via --terminal-cmd
        if [[ -n "$TERMINAL_CMD" ]]; then
            printf '\n# CodeBuddy terminal command path\nexport CODEBUDDY_CMD="%s"\n' "$TERMINAL_CMD" >> "$HOME/.zshrc"
            log_info "Set CODEBUDDY_CMD=$TERMINAL_CMD in .zshrc"
        fi
    fi

    log_info "Zsh setup complete"
}

# ------------------------------------------------------------
# Tmux setup
# ------------------------------------------------------------
setup_tmux() {
    log_info "Setting up tmux..."

    # Link the repository-owned standalone config. Replace the old project link,
    # back up a regular config, and leave unrelated symlinks untouched.
    local target="${WORKDIR}/tmux.conf"
    local link="$HOME/.tmux.conf"
    if [[ -L "$link" ]] && [[ "$(readlink "$link")" == "$target" ]]; then
        log_info ".tmux.conf symlink already correct"
    elif [[ -L "$link" ]]; then
        local current
        current="$(readlink "$link")"
        if [[ "$current" == "$HOME/.tmux/.tmux.conf" ]]; then
            ln -sf "$target" "$link"
            log_info "Updated old project link: .tmux.conf -> $target"
        else
            log_warn ".tmux.conf points to an unrelated target; preserving it"
        fi
    else
        if [[ -f "$link" ]]; then
            local backup
            backup="${link}.bak.$(date +%Y%m%d%H%M%S)"
            log_info "Backing up .tmux.conf"
            mv "$link" "$backup"
        fi
        ln -sf "$target" "$link"
        log_info "Created symlink: .tmux.conf -> $target"
    fi

    # Archive only the old repository-owned local override symlink.
    local local_link="$HOME/.tmux.conf.local"
    local old_local_target="${WORKDIR}/tmux.conf.local"
    if [[ -L "$local_link" ]] && [[ "$(readlink "$local_link")" == "$old_local_target" ]]; then
        local backup
        backup="${local_link}.bak.$(date +%Y%m%d%H%M%S)"
        mv "$local_link" "$backup"
        log_info "Archived old repository link: $backup"
    elif [[ -e "$local_link" || -L "$local_link" ]]; then
        log_info ".tmux.conf.local is user-owned; preserving it"
    fi

    log_info "Tmux setup complete"
}

# ------------------------------------------------------------
# Neovim config symlink
# ------------------------------------------------------------
setup_neovim_config() {
    log_info "Setting up Neovim config..."
    mkdir -p "$HOME/.config"

    local target="$HOME/.config/nvim"

    if [[ -L "$target" ]]; then
        local current
        current="$(readlink "$target")"
        if [[ "$current" == "$WORKDIR" ]]; then
            log_info "Neovim config symlink already correct"
            return 0
        fi
        log_info "Removing incorrect symlink: $current"
        rm "$target"
    elif [[ -d "$target" ]]; then
        local backup
        backup="${target}.bak.$(date +%s)"
        log_info "Backing up existing nvim config to $backup"
        mv "$target" "$backup"
    fi

    ln -s "$WORKDIR" "$target"
    log_info "Created symlink: ~/.config/nvim -> $WORKDIR"
}

# ------------------------------------------------------------
# Ghostty config symlink
# ------------------------------------------------------------
setup_ghostty_config() {
    log_info "Setting up Ghostty config..."
    mkdir -p "$HOME/.config/ghostty"

    local target="$HOME/.config/ghostty/config"
    local source="${WORKDIR}/ghostty.config"

    if [[ ! -f "$source" ]]; then
        log_warn "ghostty.config not found in dotfiles, skipping symlink"
        return 0
    fi

    if [[ -L "$target" ]] && [[ "$(readlink "$target")" == "$source" ]]; then
        log_info "Ghostty config symlink already correct"
        return 0
    fi

    if [[ -f "$target" && ! -L "$target" ]]; then
        local backup
        backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        log_info "Backing up existing Ghostty config to $backup"
        mv "$target" "$backup"
    fi

    ln -sf "$source" "$target"
    log_info "Created symlink: ~/.config/ghostty/config -> $source"
}

# ------------------------------------------------------------
# Deploy a repository-owned config as a symlink, backing up an existing file.
# ------------------------------------------------------------
deploy_config_link() {
    local source="$1"
    local target="$2"
    local label="$3"

    if [[ ! -f "$source" ]]; then
        log_warn "$label not found in dotfiles, skipping: $source"
        return 0
    fi
    if [[ -d "$target" && ! -L "$target" ]]; then
        log_warn "$label path is a directory; preserving it: $target"
        return 0
    fi
    mkdir -p "$(dirname "$target")"

    if [[ -L "$target" ]] && [[ "$(readlink "$target")" == "$source" ]]; then
        log_info "$label symlink already correct"
        return 0
    fi
    if [[ -f "$target" && ! -L "$target" ]]; then
        local backup
        backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
        log_info "Backing up existing $label to $backup"
        mv "$target" "$backup"
    fi
    ln -sf "$source" "$target"
    log_info "Created symlink: $target -> $source"
}

# Maple Mono NF CN — the primary font of both terminal configs. One family
# covers Latin + CJK + Nerd Font icons with strict 2:1 CJK alignment.
install_maple_mono_font() {
    if [[ "$OS" == "Darwin" ]]; then
        ensure_cask font-maple-mono-nf-cn || log_warn "Maple Mono NF CN font install failed"
        return 0
    fi

    local font_dir="${HOME}/.local/share/fonts"
    mkdir -p "$font_dir"

    if [[ -f "${font_dir}/MapleMono-NF-CN-Regular.ttf" ]]; then
        log_info "Already installed: Maple Mono NF CN"
        return 0
    fi

    if ! command -v unzip >/dev/null 2>&1; then
        log_warn "unzip not found; skipping Maple Mono NF CN"
        return 1
    fi

    local maple_zip="/tmp/maple-mono-nf-cn.zip"
    local -a patterns=()
    local weight
    for weight in "${MAPLE_FONT_WEIGHTS[@]}"; do
        patterns+=("MapleMono-NF-CN-${weight}.ttf")
    done

    # Never fall through to an unrestricted unzip: that would extract the whole
    # ~330MB archive (all 16 weights + LICENSE + config.json).
    if [[ ${#patterns[@]} -eq 0 ]]; then
        log_warn "MAPLE_FONT_WEIGHTS is empty; skipping Maple Mono NF CN"
        return 1
    fi

    log_info "Downloading Maple Mono NF CN ${MAPLE_FONT_VERSION} (archive is ~150MB)..."
    if curl -fsSL --retry 3 \
            "https://github.com/subframe7536/maple-font/releases/download/${MAPLE_FONT_VERSION}/${MAPLE_FONT_ZIP}" \
            -o "$maple_zip" \
        && unzip -j -o "$maple_zip" "${patterns[@]}" -d "$font_dir" >/dev/null \
        && [[ -f "${font_dir}/MapleMono-NF-CN-Regular.ttf" ]]; then
        log_info "Maple Mono NF CN installed"
    else
        rm -f "${font_dir}/MapleMono-NF-CN-"*.ttf
        log_warn "Maple Mono NF CN download failed; the terminal falls back to the fonts below"
    fi
    rm -f "$maple_zip"
    return 0
}

# Terminal fonts (ghostty.config and kaku.lua share them). Best effort: a
# failure only warns, the config falls back to whatever monospace font the
# system has.
install_terminal_fonts() {
    if [[ "${SKIP_FONTS:-0}" == "1" ]]; then
        log_info "SKIP_FONTS=1; skipping font installation"
        return 0
    fi

    # Primary font first: everything below is only a fallback.
    install_maple_mono_font || log_warn "Maple Mono NF CN not installed (primary font)"

    if [[ "$OS" == "Darwin" ]]; then
        ensure_cask font-lxgw-wenkai || log_warn "LXGW WenKai font install failed"
        ensure_cask font-cascadia-code-nf || log_warn "Cascadia Code NF font install failed"
        return 0
    fi

    local font_dir="${HOME}/.local/share/fonts"
    mkdir -p "$font_dir"

    # LXGW WenKai Mono (Chinese monospace) — single ttf files, no archive.
    if [[ ! -f "${font_dir}/LXGWWenKaiMono-Regular.ttf" ]]; then
        log_info "Downloading LXGW WenKai Mono..."
        if curl -fsSL "https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKaiMono-Regular.ttf" \
            -o "${font_dir}/LXGWWenKaiMono-Regular.ttf" \
            && curl -fsSL "https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKaiMono-Medium.ttf" \
                -o "${font_dir}/LXGWWenKaiMono-Medium.ttf"; then
            log_info "LXGW WenKai Mono installed"
        else
            rm -f "${font_dir}/LXGWWenKaiMono-"*.ttf
            log_warn "LXGW WenKai Mono download failed"
        fi
    else
        log_info "Already installed: LXGW WenKai Mono"
    fi

    # Cascadia Code NF (Nerd Font patched) — shipped inside a zip.
    if [[ ! -f "${font_dir}/CascadiaCodeNF.ttf" ]]; then
        log_info "Downloading Cascadia Code NF..."
        if curl -fsSL "https://github.com/microsoft/cascadia-code/releases/download/v2407.24/CascadiaCode-2407.24.zip" \
            -o /tmp/cascadia.zip \
            && unzip -j -o /tmp/cascadia.zip "ttf/CascadiaCodeNF.ttf" "ttf/CascadiaCodeNFItalic.ttf" \
                -d "$font_dir" >/dev/null; then
            log_info "Cascadia Code NF installed"
        else
            log_warn "Cascadia Code NF download failed"
        fi
        rm -f /tmp/cascadia.zip
    else
        log_info "Already installed: Cascadia Code NF"
    fi

    command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$font_dir" >/dev/null 2>&1 || true
    return 0
}

install_kaku() {
    if [[ "$OS" != "Darwin" ]]; then
        log_info "Skipping Kaku: macOS only"
        return 0
    fi
    if [[ "${KAKU_SKIP_INSTALL:-0}" == "1" ]]; then
        log_warn "KAKU_SKIP_INSTALL=1; skipping the Kaku package install"
        return 0
    fi
    if brew list --cask kaku >/dev/null 2>&1; then
        log_info "Kaku already installed: $(brew list --cask --versions kaku 2>/dev/null | head -1 || true)"
        return 0
    fi

    log_info "Installing Kaku (brew cask kaku)..."
    ensure_cask kaku
    if ! brew list --cask kaku >/dev/null 2>&1; then
        log_warn "Kaku cask install failed; config will still be deployed"
        return 1
    fi
    return 0
}

setup_kaku_config() {
    log_info "Setting up Kaku config..."
    deploy_config_link "${WORKDIR}/kaku.lua" "$HOME/.config/kaku/kaku.lua" "Kaku Lua config"
    deploy_config_link "${WORKDIR}/kaku.tmux.conf" "$HOME/.config/kaku/tmux/kaku.tmux.conf" "Kaku tmux config"
}

# Full-install entry point. Kaku is macOS-only, so every other platform skips
# quietly; on macOS the cask install is idempotent and the config is deployed
# even when the app install fails.
setup_kaku() {
    if [[ "$OS" != "Darwin" ]]; then
        log_info "Skipping Kaku: macOS only"
        return 0
    fi

    install_kaku || log_warn "Kaku is not installed; the config is still deployed"
    setup_kaku_config
}

# ------------------------------------------------------------
# Kaku-only installation profile (--kaku)
#
# Exclusive and macOS-only: installs Kaku and deploys its config, nothing else.
# The app is not launched automatically; start it with `open -a Kaku`.
# ------------------------------------------------------------
run_kaku_only() {
    log_info "========== Kaku-only installation =========="

    if [[ "$OS" != "Darwin" ]]; then
        log_error "--kaku is macOS-only"
        return 1
    fi

    install_kaku || log_warn "Kaku is not installed; the config is still deployed"
    install_terminal_fonts || log_warn "Some fonts failed to install (non-critical)"
    setup_kaku_config

    log_info "========== Done =========="
    log_info "Start Kaku with: open -a Kaku"
    log_info "Reload config inside Kaku with: Cmd+R"
    log_info "Installation complete. Log file: $LOG_FILE"
}

# ------------------------------------------------------------
# fd alias for Debian-based systems
# ------------------------------------------------------------
link_fd_alias() {
    if command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
        log_info "Creating fd alias for fdfind..."
        sudo ln -sf "$(command -v fdfind)" /usr/local/bin/fd || log_warn "Failed to create fd alias"
    fi
}

# ------------------------------------------------------------
# Prompt to change default shell (does NOT execute chsh)
# ------------------------------------------------------------
prompt_chsh() {
    local current_shell
    current_shell="$(basename "$SHELL")"

    if [[ "$current_shell" == "zsh" ]]; then
        log_info "Default shell is already zsh"
        return 0
    fi

    local zsh_path=""
    if   [[ -x /opt/homebrew/bin/zsh ]]; then zsh_path="/opt/homebrew/bin/zsh"
    elif [[ -x /usr/local/bin/zsh ]];    then zsh_path="/usr/local/bin/zsh"
    elif [[ -x /usr/bin/zsh ]];          then zsh_path="/usr/bin/zsh"
    elif [[ -x /bin/zsh ]];              then zsh_path="/bin/zsh"
    fi

    if [[ -n "$zsh_path" ]]; then
        log_info "============================================"
        log_info "To set zsh as your default shell, run:"
        log_info "  chsh -s $zsh_path"
        log_info "Then log out and back in."
        log_info "============================================"
    else
        log_warn "zsh binary not found in standard paths"
    fi
}

# ------------------------------------------------------------
# Link skills (--link-skills), merged from the former link-skills.sh
# ------------------------------------------------------------
link_skills() {
    local source_dir="$SKILLS_SOURCE_DIR"
    local target_dir="$SKILLS_TARGET_DIR"
    local -a names=() srcs=() rels=() status=() selectable=() selected=()

    if [[ -z "$target_dir" ]]; then
        log_error "--target must not be empty"
        return 2
    fi
    if [[ -e "$target_dir" && ! -d "$target_dir" ]]; then
        log_error "Target exists but is not a directory: $target_dir"
        return 2
    fi
    if [[ ! -d "$source_dir" ]]; then
        log_error "Skills source directory not found: $source_dir"
        return 1
    fi

    # Sort by skill name, not path, so @scope and top-level skills interleave.
    local skill_md skill_dir
    while IFS= read -r skill_md; do
        skill_dir="${skill_md%/SKILL.md}"
        # Physical paths keep generated links valid through symlinked parents.
        skill_dir="$(cd "$skill_dir" && pwd -P)"
        names+=("${skill_dir##*/}")
        srcs+=("$skill_dir")
        rels+=("${skill_dir#"$source_dir"/}")
    done < <(
        find "$source_dir" -type f -name SKILL.md -print |
            while IFS= read -r md; do
                dir="${md%/SKILL.md}"
                printf '%s\t%s\n' "${dir##*/}" "$md"
            done |
            LC_ALL=C sort -t $'\t' -k1,1 |
            cut -f2-
    )

    local count=${#names[@]}
    if ((count == 0)); then
        printf 'No SKILL.md found under %s.\n' "$source_dir"
        return 0
    fi

    local ready=0 linked=0 existing=0 conflict=0 selectable_count=0
    local i j name src dest duplicate same_source link_target resolved answer token first last n
    for ((i = 0; i < count; i++)); do
        name="${names[$i]}"
        src="${srcs[$i]}"
        selected[i]=0

        duplicate=0
        for ((j = 0; j < count; j++)); do
            if ((i != j)) && [[ "${names[$j]}" == "$name" ]]; then
                duplicate=1
                break
            fi
        done
        if ((duplicate)); then
            status[i]='源内同名冲突'
            selectable[i]=0
            conflict=$((conflict + 1))
            continue
        fi

        dest="$target_dir/$name"
        same_source=0
        if [[ -L "$dest" ]]; then
            link_target="$(readlink "$dest")"
            if [[ "$link_target" != /* ]]; then
                link_target="${dest%/*}/$link_target"
            fi
            resolved="$(cd "$link_target" 2>/dev/null && pwd -P || true)"
            if [[ -n "$resolved" && "$resolved" == "$src" ]]; then
                same_source=1
            fi
        fi

        if ((same_source)); then
            status[i]='已链接到此源'
            selectable[i]=0
            linked=$((linked + 1))
        elif [[ -e "$dest" || -L "$dest" ]]; then
            status[i]='已存在(其他来源)'
            selectable[i]=0
            existing=$((existing + 1))
        else
            status[i]='可创建'
            selectable[i]=1
            ready=$((ready + 1))
            selectable_count=$((selectable_count + 1))
        fi
    done

    printf '\n可用技能（源：%s）：\n' "$source_dir"
    for ((i = 0; i < count; i++)); do
        printf ' %2d) %-40s %-40s %s\n' "$((i + 1))" "${names[$i]}" "${rels[$i]}" "${status[$i]}"
    done
    printf '\n共 %d 个技能：可创建 %d，已链接 %d，已存在(其他来源) %d，源内同名冲突 %d。\n' \
        "$count" "$ready" "$linked" "$existing" "$conflict"

    if ((selectable_count == 0)); then
        printf '没有可创建的技能，退出。\n'
        return 0
    fi

    if [[ ! -t 0 ]]; then
        printf 'Error: interactive terminal required for selection.\n' >&2
        return 2
    fi

    printf '选择编号（如 1,3,5-8；all=全部可创建；none=取消）: '
    if ! IFS= read -r answer; then
        printf '\n'
        return 0
    fi
    answer="${answer//[[:space:]]/}"

    case "$answer" in
        ''|none)
            printf '已取消，未做任何更改。\n'
            return 0
            ;;
    esac

    if [[ "$answer" == all ]]; then
        for ((i = 0; i < count; i++)); do
            if ((selectable[i])); then
                selected[i]=1
            fi
        done
    else
        IFS=',' read -r -a tokens <<< "$answer"
        local token_pattern='^[0-9]+(-[0-9]+)?$'
        for token in "${tokens[@]}"; do
            if [[ ! "$token" =~ $token_pattern ]]; then
                printf '无效选择：%s（仅支持编号或范围，如 1,3,5-8）。\n' "$token" >&2
                return 2
            fi
            first="${token%%-*}"
            last="${token##*-}"
            if ((first > last)); then
                printf '无效范围：%s（起始编号不能大于结束编号）。\n' "$token" >&2
                return 2
            fi
            for ((n = first; n <= last; n++)); do
                if ((n < 1 || n > count)); then
                    printf '编号越界：%s（有效范围 1-%d）。\n' "$n" "$count" >&2
                    return 2
                fi
                if ! ((selectable[$((n - 1))])); then
                    printf '编号不可选：%s（状态为 %s）。\n' "$n" "${status[$((n - 1))]}" >&2
                    return 2
                fi
                selected[n - 1]=1
            done
        done
    fi

    if [[ ! -d "$target_dir" ]]; then
        if ! mkdir -p "$target_dir"; then
            printf 'Error: cannot create target directory: %s\n' "$target_dir" >&2
            return 1
        fi
    fi

    local created=0 skipped=0 failed=0
    for ((i = 0; i < count; i++)); do
        if ! ((selected[i])); then
            continue
        fi
        name="${names[$i]}"
        src="${srcs[$i]}"
        dest="$target_dir/$name"
        # Re-check right before linking: the target may have changed while the user was choosing.
        if [[ -e "$dest" || -L "$dest" ]]; then
            printf '跳过 %s：目标已存在，未覆盖。\n' "$name"
            skipped=$((skipped + 1))
            continue
        fi
        if ln -s "$src" "$dest"; then
            printf '已创建 %s -> %s\n' "$dest" "$src"
            created=$((created + 1))
        else
            printf '失败 %s：无法创建软链。\n' "$name" >&2
            failed=$((failed + 1))
        fi
    done

    printf '\n完成：已创建 %d，跳过 %d，失败 %d。\n' "$created" "$skipped" "$failed"
    ((failed == 0))
}

# ------------------------------------------------------------
# Main
# ------------------------------------------------------------
main() {
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help|help)
                # Print help and exit before any side effect (no log, no install).
                usage
                exit 0
                ;;
            --kaku)
                if [[ "$MODE" == "link-skills" ]]; then
                    log_error "--kaku and --link-skills are mutually exclusive"
                    exit 1
                fi
                MODE="kaku"
                shift
                ;;
            --link-skills)
                if [[ "$MODE" == "kaku" ]]; then
                    log_error "--kaku and --link-skills are mutually exclusive"
                    exit 1
                fi
                MODE="link-skills"
                shift
                ;;
            --target)
                if [[ "$MODE" != "link-skills" ]]; then
                    log_error "--target is only valid with --link-skills"
                    exit 1
                fi
                if [[ $# -lt 2 || -z "${2:-}" ]]; then
                    log_error "--target requires a directory argument"
                    exit 1
                fi
                SKILLS_TARGET_DIR="$2"
                shift 2
                ;;
            --terminal-cmd)
                if [[ -n "$MODE" ]]; then
                    log_error "--terminal-cmd cannot be combined with --$MODE"
                    exit 1
                fi
                if [[ $# -lt 2 || -z "${2:-}" ]]; then
                    log_error "--terminal-cmd requires a path argument"
                    usage >&2
                    exit 1
                fi
                TERMINAL_CMD="$2"
                shift 2
                ;;
            *)
                # Fail fast: an unknown flag must never fall through to a
                # full install (previously `--help` just warned and installed).
                log_error "Unknown option: $1"
                usage >&2
                exit 1
                ;;
        esac
    done

    # --link-skills is a standalone interactive command: no package checks,
    # no system detection, no config deployment.
    if [[ "$MODE" == "link-skills" ]]; then
        link_skills
        return 0
    fi

    print_prerequisites
    check_system

    # Preflight checks
    ensure_cmd curl || exit 1
    ensure_cmd git  || exit 1
    if [[ "$OS" != "Darwin" ]]; then
        ensure_cmd sudo || { log_error "sudo is required on Linux"; exit 1; }
    else
        ensure_cmd brew || { log_error "Homebrew is required on macOS"; exit 1; }
    fi

    if [[ "$MODE" == "kaku" ]]; then
        run_kaku_only
        return 0
    fi

    log_info "========== Starting Installation =========="

    update_pkg_cache
    install_core_packages
    install_zoxide || log_warn "zoxide setup failed (non-critical)"
    install_starship || log_warn "Starship is not installed; the config is still deployed"

    # tmux.conf needs >= 3.5; distro packages are often older, so this may
    # remove the packaged tmux and build from source instead.
    install_tmux || log_warn "tmux version requirement not met (tmux.conf may warn about extended-keys-format)"

    log_info "========== Installing Languages =========="
    install_go
    install_rust
    install_node
    setup_pi || log_warn "pi setup failed (non-critical)"

    # shfmt needs go for the fallback path, so install it after Go
    install_shfmt

    log_info "========== Installing Neovim =========="
    install_neovim
    install_lazygit
    install_nvim_tools || log_warn "Some nvim tools failed to install (non-critical)"

    log_info "========== Configuring Environment =========="
    setup_zsh
    setup_starship_config
    setup_tmux
    setup_neovim_config
    # ghostty.config and kaku.lua set font-family = Maple Mono NF CN
    install_terminal_fonts || log_warn "Some fonts failed to install (non-critical)"
    setup_ghostty_config
    setup_kaku
    link_fd_alias

    log_info "========== Done =========="
    prompt_chsh
    log_info "Installation complete. Log file: $LOG_FILE"
}

main "$@"
