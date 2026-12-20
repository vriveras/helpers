#!/bin/bash
# WSL Development Environment Setup Script
# Same toolset as setup-mac.sh, for WSL2 / Ubuntu (see the parity table in README.md)
#
#   curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-wsl.sh | bash
#   curl -fsSL .../setup-wsl.sh | bash -s -- --no-ml --no-docker
#   bash ~/local/sources/helpers/scripts/setup-wsl.sh [options]
#
# Options:
#   --no-ml       skip the CUDA/ML environment (setup-ai-wsl.sh; also skipped with no NVIDIA GPU)
#   --no-docker   skip Docker Engine (use this if you run Docker Desktop on Windows instead)
#   --no-cloud    skip cloud CLIs (AWS, Azure, Google Cloud, Terraform, Fly)
#
# Safe to re-run: installed things are skipped, failed things are retried.
set -euo pipefail

# Everything runs inside main() so bash reads the whole file before executing:
# with curl | bash, any command reading stdin could otherwise eat the rest of the script.
main() {

REPO_URL="https://github.com/vriveras/helpers.git"
REPO_DIR="$HOME/local/sources/helpers"
PYTHON_VERSION="3.12"

# ── Options ───────────────────────────────────────────────────────────────────
SETUP_ML=1; SETUP_DOCKER=1; SETUP_CLOUD=1
for arg in "$@"; do
    case "$arg" in
        --no-ml)     SETUP_ML=0 ;;
        --no-docker) SETUP_DOCKER=0 ;;
        --no-cloud)  SETUP_CLOUD=0 ;;
        -h|--help)   sed -n '2,14p' "${BASH_SOURCE[0]:-$0}" 2>/dev/null || echo "See README.md"; exit 0 ;;
        *) echo "Unknown option: $arg (try --help)"; exit 1 ;;
    esac
done

# When piped from curl, stdin is the script itself — prompts must read the terminal.
if [ -r /dev/tty ] && { true < /dev/tty; } 2>/dev/null; then TTY=/dev/tty; else TTY=/dev/null; fi
ask() {  # ask "Question" default(y|n) → returns 0 for yes
    local q="$1" default="$2" reply=""
    if [ "$default" = "y" ]; then q="$q [Y/n] "; else q="$q [y/N] "; fi
    printf "  %s" "$q"
    read -r reply < "$TTY" || true
    reply="${reply:-$default}"
    case "$reply" in [Yy]*) return 0 ;; *) return 1 ;; esac
}
prompt() {  # prompt "Question" → echoes the answer
    local reply=""
    printf "  %s" "$1" 2>/dev/null > /dev/tty || printf "  %s" "$1" >&2
    read -r reply < "$TTY" || true
    echo "$reply"
}

# ── Log File ──────────────────────────────────────────────────────────────────
LOG_DIR="$HOME/local/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/setup-wsl_$(date '+%Y%m%d_%H%M%S').log"

# Duplicate all output (stdout+stderr) to the log file while keeping terminal output
exec > >(tee -a "$LOG_FILE") 2>&1

# ── Colors ────────────────────────────────────────────────────────────────────
BLUE='\033[0;34m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# Summary tracking
SUMMARY_FILE=$(mktemp)
CURRENT_SECTION=""

add_summary() { echo "$1|$2|$3" >> "$SUMMARY_FILE"; }

log()     { echo -e "  ${BLUE}→${NC} $*"; }
ok()      { echo -e "  ${GREEN}✓${NC} $*"; add_summary "✓" "$CURRENT_SECTION" "$*"; }
warn()    { echo -e "  ${YELLOW}⚠${NC}  $*"; add_summary "⚠" "$CURRENT_SECTION" "$*"; }
die()     { echo -e "  ${RED}✗${NC} $*"; add_summary "✗" "$CURRENT_SECTION" "$*"; exit 1; }
section() { echo -e "\n${CYAN}${BOLD}┌─ $* ${NC}${DIM}────────────────────────────────────────${NC}"; CURRENT_SECTION="$*"; }
have()    { command -v "$1" &>/dev/null; }

# ── Banner ────────────────────────────────────────────────────────────────────
clear 2>/dev/null || true
echo -e "${CYAN}${BOLD}"
echo "  ██╗   ██╗██████╗ ██╗██╗   ██╗███████╗██████╗  █████╗ ███████╗"
echo "  ██║   ██║██╔══██╗██║██║   ██║██╔════╝██╔══██╗██╔══██╗██╔════╝"
echo "  ██║   ██║██████╔╝██║██║   ██║█████╗  ██████╔╝███████║███████╗"
echo "  ╚██╗ ██╔╝██╔══██╗██║╚██╗ ██╔╝██╔══╝  ██╔══██╗██╔══██║╚════██║"
echo "   ╚████╔╝ ██║  ██║██║ ╚████╔╝ ███████╗██║  ██║██║  ██║███████║"
echo "    ╚═══╝  ╚═╝  ╚═╝╚═╝  ╚═══╝  ╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝"
echo ""
echo "                    ██████╗ ███████╗██╗   ██╗"
echo "                    ██╔══██╗██╔════╝██║   ██║"
echo "                    ██║  ██║█████╗  ██║   ██║"
echo "                  · ██║  ██║██╔══╝  ╚██╗ ██╔╝"
echo "                    ██████╔╝███████╗ ╚████╔╝ "
echo "                    ╚═════╝ ╚══════╝  ╚═══╝  "
echo -e "${NC}"
echo -e "  ${DIM}Setting up Vicente's Development Environment${NC}"
echo -e "  ${DIM}WSL2 · $(. /etc/os-release 2>/dev/null && echo "$PRETTY_NAME") · $(date '+%A, %B %d %Y  %H:%M')${NC}"
echo ""

# ── Preflight ─────────────────────────────────────────────────────────────────
section "Preflight"
[ "$EUID" -ne 0 ] || die "Run as your normal user, not with sudo"
have apt-get || die "This script targets Ubuntu/Debian (apt) — use setup-mac.sh on macOS"
case "$(uname -m)" in
    x86_64)  DEB_ARCH="amd64"; GO_ARCH="amd64"; LG_ARCH="x86_64" ;;
    aarch64) DEB_ARCH="arm64"; GO_ARCH="arm64"; LG_ARCH="arm64" ;;
    *) die "Unsupported CPU: $(uname -m)" ;;
esac
IS_WSL=0; grep -qi microsoft /proc/version 2>/dev/null && IS_WSL=1
ok "$(. /etc/os-release && echo "$PRETTY_NAME") on $(uname -m)$([ "$IS_WSL" = 1 ] && echo ' (WSL)')"
log "Options → ml=${SETUP_ML} docker=${SETUP_DOCKER} cloud=${SETUP_CLOUD}"
log "Your Linux password is needed once (apt, Docker, system config)..."
sudo -v < "$TTY" || die "sudo is required"
( while kill -0 "$$" 2>/dev/null; do sudo -n true; sleep 50; done ) 2>/dev/null &
ok "sudo ready"
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.bun/bin:$HOME/.deno/bin:/usr/local/go/bin:$HOME/go/bin:$PATH"
mkdir -p "$HOME/.local/bin"

# ── WSL Interop ───────────────────────────────────────────────────────────────
if [ "$IS_WSL" = 1 ]; then
    section "WSL Interop"
    if ! grep -qs '\[interop\]' /etc/wsl.conf; then
        sudo tee -a /etc/wsl.conf > /dev/null <<'EOF'
[interop]
enabled=true
appendWindowsPath=true
EOF
        ok "WSL interop enabled — run 'wsl --shutdown' from Windows to apply"
    else
        ok "Interop already configured"
    fi
    if ! grep -qs '^systemd=true' /etc/wsl.conf; then
        printf '\n[boot]\nsystemd=true\n' | sudo tee -a /etc/wsl.conf > /dev/null
        ok "systemd enabled (Docker, Postgres, Redis services) — applies after 'wsl --shutdown'"
    fi

    # ── .wslconfig (Windows host) ─────────────────────────────────────────────
    section "Windows WSL Resource Limits & Networking"
    WIN_USER=$(powershell.exe -NoProfile -Command '$env:USERNAME' 2>/dev/null | tr -d '\r\n' || true)
    WSLCONFIG="/mnt/c/Users/${WIN_USER}/.wslconfig"
    if [ -z "$WIN_USER" ] || [ ! -d "/mnt/c/Users/${WIN_USER}" ]; then
        warn "Could not find the Windows user profile — skipped .wslconfig"
    else
        CURRENT_MEM=""; CURRENT_CPU=""
        if [ -f "$WSLCONFIG" ]; then
            CURRENT_MEM=$(grep -i '^memory' "$WSLCONFIG" 2>/dev/null | cut -d= -f2 | tr -d ' \r' || true)
            CURRENT_CPU=$(grep -i '^processors' "$WSLCONFIG" 2>/dev/null | cut -d= -f2 | tr -d ' \r' || true)
        fi
        DEF_MEM="${CURRENT_MEM:-16GB}"; DEF_CPU="${CURRENT_CPU:-$(nproc)}"
        INPUT_MEM="$(prompt "Memory limit for WSL [${DEF_MEM}]: ")"
        INPUT_CPU="$(prompt "CPU cores for WSL [${DEF_CPU}]: ")"
        WSL_MEMORY="${INPUT_MEM:-$DEF_MEM}"; WSL_PROCESSORS="${INPUT_CPU:-$DEF_CPU}"
        cat > "$WSLCONFIG" <<EOF
[wsl2]
memory=${WSL_MEMORY}
processors=${WSL_PROCESSORS}

[experimental]
networkingMode=mirrored
EOF
        ok "memory=${WSL_MEMORY}  |  processors=${WSL_PROCESSORS}  |  networkingMode=mirrored"
        warn "Run 'wsl --shutdown' from Windows PowerShell to apply .wslconfig"
    fi
fi

# ── Directories ───────────────────────────────────────────────────────────────
section "Directories"
mkdir -p "$HOME"/local/{sources,tools,vault,scratch}
ok "~/local/{sources, tools, vault, scratch}"

# ── System Packages ───────────────────────────────────────────────────────────
section "System Packages"
log "Updating apt..."
sudo apt-get update -y -q
sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y -q
# Same CLI toolset as the Mac Brewfile; packages this Ubuntu lacks are reported,
# and a few (lazygit, yq, delta) are fetched from their GitHub releases instead.
APT_WANTED="curl wget git git-lfs build-essential cmake ninja-build pkg-config unzip zip
    ca-certificates gnupg lsb-release software-properties-common apt-transport-https
    libssl-dev zlib1g-dev libffi-dev
    ripgrep fd-find fzf bat eza zoxide jq tree btop tmux watch direnv tldr
    git-delta lazygit httpie sqlite3 duckdb postgresql redis-server mkcert libnss3-tools ffmpeg"
APT_OK=""; APT_MISSING=""
for p in $APT_WANTED; do
    if apt-cache show "$p" &>/dev/null; then APT_OK="$APT_OK $p"; else APT_MISSING="$APT_MISSING $p"; fi
done
# shellcheck disable=SC2086
if sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q $APT_OK; then
    ok "apt packages installed ($(echo $APT_OK | wc -w))"
else
    warn "Some apt packages failed — check the log, then re-run"
fi
[ -n "$APT_MISSING" ] && log "Not in this Ubuntu's apt:${APT_MISSING} (handled below where possible)"
# Debian renames: fdfind → fd, batcat → bat
have fd  || { have fdfind && ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"; }
have bat || { have batcat && ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"; }

# GitHub-release fallbacks for tools older Ubuntu lacks
if ! have lazygit; then
    LG_VER=$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')
    if [ -n "$LG_VER" ] && curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${LG_VER}/lazygit_${LG_VER}_linux_${LG_ARCH}.tar.gz" | tar -xz -C "$HOME/.local/bin" lazygit; then
        ok "lazygit ${LG_VER} (GitHub release)"
    else
        warn "lazygit install failed"
    fi
fi
if ! have yq; then
    curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_${DEB_ARCH}" -o "$HOME/.local/bin/yq" \
        && chmod +x "$HOME/.local/bin/yq" && ok "yq (GitHub release)" || warn "yq install failed"
fi
if ! have delta; then
    DELTA_DEB=$(curl -fsSL https://api.github.com/repos/dandavison/delta/releases/latest | sed -n "s/.*\"browser_download_url\": *\"\([^\"]*git-delta_[^\"]*_${DEB_ARCH}\.deb\)\".*/\1/p" | head -1)
    if [ -n "$DELTA_DEB" ] && curl -fsSL "$DELTA_DEB" -o /tmp/git-delta.deb && sudo apt-get install -y -q /tmp/git-delta.deb; then
        ok "delta (GitHub release)"
    else
        warn "delta install failed"
    fi
    rm -f /tmp/git-delta.deb
fi
ok "git $(git --version | awk '{print $3}')  |  cmake $(cmake --version | head -1 | awk '{print $3}')"

# ── helpers repo ──────────────────────────────────────────────────────────────
section "helpers repo"
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/vscode-extensions.txt" ]; then
    ok "Using local checkout: ${SCRIPT_DIR%/scripts}"
else
    if [ -d "$REPO_DIR/.git" ]; then
        git -C "$REPO_DIR" pull --ff-only --quiet || warn "Could not update ${REPO_DIR} — using it as is"
    else
        git clone --quiet "$REPO_URL" "$REPO_DIR" || die "Could not clone ${REPO_URL}"
    fi
    SCRIPT_DIR="$REPO_DIR/scripts"
    ok "helpers at ${REPO_DIR}"
fi

# ── GitHub CLI ────────────────────────────────────────────────────────────────
section "GitHub CLI"
if ! have gh; then
    log "Adding GitHub CLI apt repository..."
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg 2>/dev/null
    sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg
    echo "deb [arch=${DEB_ARCH} signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null
    sudo apt-get update -y -q && sudo apt-get install -y -q gh
fi
have gh && ok "$(gh --version | head -1)" || warn "gh install failed"

# ── Git ───────────────────────────────────────────────────────────────────────
section "Git"
if [ -z "$(git config --global user.name || true)" ]; then
    GIT_NAME="$(prompt "Full name for git commits: ")"
    [ -n "$GIT_NAME" ] && git config --global user.name "$GIT_NAME"
fi
if [ -z "$(git config --global user.email || true)" ]; then
    GIT_EMAIL="$(prompt "Email for git commits: ")"
    [ -n "$GIT_EMAIL" ] && git config --global user.email "$GIT_EMAIL"
fi
git config --global init.defaultBranch main
git config --global pull.rebase true
git config --global push.autoSetupRemote true
git config --global fetch.prune true
git config --global rerere.enabled true
git config --global core.editor "code --wait"
git config --global core.autocrlf input
git config --global core.excludesfile "$HOME/.gitignore_global"
if have delta; then
    git config --global core.pager delta
    git config --global interactive.diffFilter "delta --color-only"
    git config --global delta.navigate true
    git config --global merge.conflictStyle zdiff3
fi
git lfs install --skip-repo &>/dev/null || true
git config --global alias.tree "log --graph --pretty=format:'%C(yellow)%h%Creset%C(auto)%d%Creset %s %Cblue[%an]%Creset %Cgreen(%ar)%Creset' --abbrev-commit --all"
if [ ! -f "$HOME/.gitignore_global" ]; then
    printf '%s\n' .DS_Store .env .env.local .venv/ __pycache__/ '*.pyc' node_modules/ .ipynb_checkpoints/ wandb/ mlruns/ > "$HOME/.gitignore_global"
fi
# Git Credential Manager: share the Windows one (browser sign-in, Windows credential store)
GCM_WIN="/mnt/c/Program Files/Git/mingw64/bin/git-credential-manager.exe"
if [ -f "$GCM_WIN" ]; then
    git config --global credential.helper "$GCM_WIN"
    ok "Git Credential Manager — uses the Windows one (browser sign-in)"
else
    warn "Windows Git Credential Manager not found — run setup-windows.ps1, or use 'gh auth setup-git'"
fi
ok "user: $(git config --global user.name || echo '?') <$(git config --global user.email || echo '?')>"
ok "Alias ready — use: git tree"

# ── SSH Key ───────────────────────────────────────────────────────────────────
section "SSH Key"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
if [ -f "$HOME/.ssh/id_ed25519" ]; then
    ok "~/.ssh/id_ed25519 already exists"
else
    ssh-keygen -t ed25519 -C "$(git config --global user.email || whoami)" -f "$HOME/.ssh/id_ed25519" -N "" -q
    ok "ed25519 key created"
fi

if have gh; then
    if gh auth status &>/dev/null; then
        ok "GitHub CLI already logged in"
    elif [ "$TTY" != "/dev/null" ] && ask "Log in to GitHub now (also uploads your SSH key)?" y; then
        gh auth login --hostname github.com --git-protocol ssh --web < "$TTY" && ok "Logged in to GitHub" || warn "GitHub login failed — run: gh auth login"
    else
        warn "Not logged in — run: gh auth login"
    fi
fi

# ── Rust ──────────────────────────────────────────────────────────────────────
section "Rust"
if ! have rustup; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path
fi
# shellcheck disable=SC1091
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
rustup component add rust-analyzer clippy rustfmt &>/dev/null || true
have rustc && ok "$(rustc --version)  |  cargo $(cargo --version | awk '{print $2}')" || warn "Rust install failed"

# ── fnm + Node.js LTS ─────────────────────────────────────────────────────────
section "fnm + Node.js LTS"
if ! have fnm; then
    curl -fsSL https://fnm.vercel.app/install | bash -s -- --install-dir "$HOME/.local/share/fnm" --skip-shell
    ln -sf "$HOME/.local/share/fnm/fnm" "$HOME/.local/bin/fnm"
fi
if have fnm; then
    eval "$(fnm env --shell bash)"
    fnm install --lts &>/dev/null || true
    fnm default lts-latest &>/dev/null || true
    fnm use lts-latest &>/dev/null || true
    hash -r
    have node && ok "Node $(node --version)  |  npm $(npm --version)" || warn "Node not available — run: fnm install --lts"
else
    warn "fnm install failed"
fi
[ -d "$HOME/.nvm" ] && log "Old nvm install found in ~/.nvm — no longer loaded; remove it when you like"

# ── Bun, Deno, Go, .NET ───────────────────────────────────────────────────────
section "Bun, Deno, Go, .NET"
have bun  || curl -fsSL https://bun.sh/install | bash &>/dev/null || true
have deno || curl -fsSL https://deno.land/install.sh | sh -s -- -y --no-modify-path &>/dev/null || true
GO_LATEST=$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -1 || true)
if [ -n "$GO_LATEST" ] && [ "$(go version 2>/dev/null | awk '{print $3}')" != "$GO_LATEST" ]; then
    log "Installing ${GO_LATEST}..."
    curl -fsSL "https://go.dev/dl/${GO_LATEST}.linux-${GO_ARCH}.tar.gz" -o /tmp/go.tgz \
        && sudo rm -rf /usr/local/go && sudo tar -C /usr/local -xzf /tmp/go.tgz && rm -f /tmp/go.tgz
fi
export DOTNET_ROOT="$HOME/.dotnet"
export PATH="$PATH:$DOTNET_ROOT:$DOTNET_ROOT/tools"
if ! have dotnet; then
    curl -sSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
    bash /tmp/dotnet-install.sh --channel LTS &>/dev/null || true
    rm -f /tmp/dotnet-install.sh
fi
hash -r
have bun    && ok "Bun $(bun --version)"       || warn "Bun install failed"
have deno   && ok "$(deno --version | head -1)" || warn "Deno install failed"
have go     && ok "$(go version | awk '{print $3}')" || warn "Go install failed"
have dotnet && ok ".NET SDK $(dotnet --version)" || warn ".NET install failed"

# ── Python (uv) ───────────────────────────────────────────────────────────────
section "Python (uv)"
have uv || curl -LsSf https://astral.sh/uv/install.sh | sh -s -- --no-modify-path &>/dev/null || true
if have uv; then
    uv python install "$PYTHON_VERSION" &>/dev/null || true
    for tool in ruff jupyterlab huggingface_hub; do
        uv tool install --quiet "$tool" 2>/dev/null || uv tool upgrade --quiet "$tool" 2>/dev/null || true
    done
    ok "$(uv --version) · Python ${PYTHON_VERSION} · ruff, jupyter-lab, hf"
else
    warn "uv install failed — see https://docs.astral.sh/uv/"
fi
[ -d "$HOME/.pyenv" ] && log "Old pyenv install found in ~/.pyenv — no longer loaded; uv manages Python now"

# ── Docker ────────────────────────────────────────────────────────────────────
if [ "$SETUP_DOCKER" = "1" ]; then
    section "Docker"
    if have docker; then
        ok "$(docker --version)"
    else
        log "Installing Docker Engine (official script)..."
        if curl -fsSL https://get.docker.com | sudo sh &>/dev/null; then
            sudo usermod -aG docker "$USER"
            ok "$(docker --version) — log out/in (or 'wsl --shutdown') to use without sudo"
        else
            warn "Docker install failed — or install Docker Desktop on Windows and enable WSL integration"
        fi
    fi
fi

# ── Cloud CLIs ────────────────────────────────────────────────────────────────
if [ "$SETUP_CLOUD" = "1" ]; then
    section "Cloud CLIs"
    if ! have terraform; then
        curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
        echo "deb [arch=${DEB_ARCH} signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") main" \
            | sudo tee /etc/apt/sources.list.d/hashicorp.list > /dev/null
        sudo apt-get update -y -q && sudo apt-get install -y -q terraform || true
    fi
    if ! have gcloud; then
        curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/cloud.google.gpg
        echo "deb [signed-by=/usr/share/keyrings/cloud.google.gpg] https://packages.cloud.google.com/apt cloud-sdk main" \
            | sudo tee /etc/apt/sources.list.d/google-cloud-sdk.list > /dev/null
        sudo apt-get update -y -q && sudo apt-get install -y -q google-cloud-cli || true
    fi
    have az || curl -fsSL https://aka.ms/InstallAzureCLIDeb | sudo bash &>/dev/null || true
    if ! have aws; then
        AWS_ARCH="x86_64"; [ "$DEB_ARCH" = "arm64" ] && AWS_ARCH="aarch64"
        curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}.zip" -o /tmp/awscli.zip \
            && rm -rf /tmp/aws && unzip -q /tmp/awscli.zip -d /tmp && sudo /tmp/aws/install --update &>/dev/null || true
        rm -rf /tmp/aws /tmp/awscli.zip
    fi
    have flyctl || curl -fsSL https://fly.io/install.sh | FLYCTL_INSTALL="$HOME/.fly" sh &>/dev/null || true
    [ -x "$HOME/.fly/bin/flyctl" ] && ln -sf "$HOME/.fly/bin/flyctl" "$HOME/.local/bin/flyctl" && ln -sf "$HOME/.fly/bin/flyctl" "$HOME/.local/bin/fly"
    hash -r
    for c in terraform aws az gcloud flyctl; do
        have "$c" && ok "${c}" || warn "${c} not installed — re-run to retry"
    done
fi

# ── Global npm Packages & AI CLIs ─────────────────────────────────────────────
section "Global npm Packages & AI CLIs"
if have npm; then
    for pkg in vite typescript tsx npm-check-updates vercel netlify-cli pnpm @github/copilot; do
        if npm ls -g --depth=0 "$pkg" &>/dev/null; then
            log "${pkg} already installed — skipping"
        elif npm install -g "$pkg" --silent &>/dev/null; then
            ok "${pkg}"
        else
            warn "${pkg} failed — run: npm install -g ${pkg}"
        fi
    done
else
    warn "npm not available — skipping global packages"
fi
if ! have claude; then
    log "Installing Claude Code (native installer)..."
    curl -fsSL https://claude.ai/install.sh | bash &>/dev/null || true
    hash -r
fi
have claude  && ok "Claude Code $(claude --version 2>&1 | head -1)" || warn "Claude Code install failed — run: curl -fsSL https://claude.ai/install.sh | bash"
have copilot && ok "GitHub Copilot CLI $(copilot --version 2>&1 | head -1)"

# ── Prompt ────────────────────────────────────────────────────────────────────
section "Oh My Posh"
have oh-my-posh || curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "$HOME/.local/bin" &>/dev/null || true
have oh-my-posh && ok "Oh My Posh $(oh-my-posh --version) — same prompt as Windows/macOS" || warn "Oh My Posh install failed"

# ── Local HTTPS & Databases ───────────────────────────────────────────────────
section "Local HTTPS & Databases"
if have mkcert; then
    mkcert -install &>/dev/null && ok "mkcert local CA trusted (HTTPS on localhost)" || warn "mkcert -install failed"
fi
# Match the Mac: databases installed but not running until you start them
for svc in postgresql redis-server; do
    sudo systemctl disable --now "$svc" &>/dev/null || true
done
log "Postgres and Redis are installed but not running. Start when needed:"
log "  sudo systemctl start postgresql    sudo systemctl start redis-server"

# ── VS Code (WSL remote) ──────────────────────────────────────────────────────
section "VS Code (WSL)"
if have code; then
    EXT_NEW=0
    INSTALLED_EXT="$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
    while IFS= read -r ext; do
        ext="$(echo "${ext%%#*}" | tr -d '[:space:]')"
        [ -z "$ext" ] && continue
        grep -qx "$(echo "$ext" | tr '[:upper:]' '[:lower:]')" <<< "$INSTALLED_EXT" && continue
        code --install-extension "$ext" --force &>/dev/null < /dev/null && EXT_NEW=$((EXT_NEW + 1))
    done < "$SCRIPT_DIR/vscode-extensions.txt"
    ok "Extensions for the WSL side: ${EXT_NEW} new (UI-only ones stay on Windows)"
else
    warn "'code' not on PATH — install VS Code on Windows (setup-windows.ps1), then re-run"
fi

# ── Shell Configuration (.bashrc) ─────────────────────────────────────────────
section "Shell Configuration"
BASHRC="$HOME/.bashrc"
touch "$BASHRC"
MARKER_BEGIN="# >>> wsl-setup >>>"
MARKER_END="# <<< wsl-setup <<<"
# Replace the managed block on every run so updates reach existing machines
sed -i "/^${MARKER_BEGIN}\$/,/^${MARKER_END}\$/d" "$BASHRC"
cat >> "$BASHRC" <<'SHELL_CONFIG'
# >>> wsl-setup >>>
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$HOME/.bun/bin:$HOME/.deno/bin:/usr/local/go/bin:$HOME/go/bin:$HOME/local/tools:$PATH"
export DOTNET_ROOT="$HOME/.dotnet"; export PATH="$PATH:$DOTNET_ROOT:$DOTNET_ROOT/tools"
export EDITOR="code --wait"; export VISUAL="$EDITOR"

# Node (fnm)
command -v fnm >/dev/null && eval "$(fnm env --use-on-cd --shell bash)"

# Prompt & shell helpers
command -v oh-my-posh >/dev/null && eval "$(oh-my-posh init bash)"
command -v zoxide >/dev/null && eval "$(zoxide init bash)"
command -v direnv >/dev/null && eval "$(direnv hook bash)"
command -v fzf >/dev/null && eval "$(fzf --bash 2>/dev/null)"
HISTSIZE=50000; HISTFILESIZE=100000; shopt -s histappend

# Aliases (same as macOS)
alias gohome='cd ~/'
alias yolo='claude --dangerously-skip-permissions'
alias yoloresume='claude --resume --dangerously-skip-permissions'
alias yoloedge='bash ~/local/sources/helpers/scripts/launch-edge.sh'
alias ls='eza --group-directories-first'
alias ll='eza -lah --git --group-directories-first'
alias cat='bat --paging=never'
alias lg='lazygit'
# <<< wsl-setup <<<
SHELL_CONFIG
ok "~/.bashrc updated (managed block: ${MARKER_BEGIN})"

# ── AI / ML Environment ───────────────────────────────────────────────────────
if [ "$SETUP_ML" = "1" ]; then
    section "AI / ML Environment"
    if have nvidia-smi; then
        log "NVIDIA GPU found — running setup-ai-wsl.sh (its own summary follows)..."
        if SETUP_NO_BANNER=1 bash "$SCRIPT_DIR/setup-ai-wsl.sh" < "$TTY"; then
            ok "ML environment ready → ~/.venvs/ml (activate with: ml)"
        else
            warn "setup-ai-wsl.sh reported errors — re-run: bash ${SCRIPT_DIR}/setup-ai-wsl.sh"
        fi
    else
        warn "No NVIDIA GPU visible in WSL — skipped CUDA/ML setup (install the Windows NVIDIA driver, then run setup-ai-wsl.sh)"
    fi
fi

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}"
echo "  ╔══════════════════════════════════════════════════════╗"
echo "  ║                                                      ║"
echo "  ║              Environment Ready!                      ║"
echo "  ║                                                      ║"
echo "  ╚══════════════════════════════════════════════════════╝"
echo -e "${NC}"
# ── Summary ──────────────────────────────────────────────────────────────────
echo -e "\n${CYAN}${BOLD}┌─ Setup Summary ${NC}${DIM}────────────────────────────────────────${NC}"
echo ""

OK_COUNT=0; WARN_COUNT=0; FAIL_COUNT=0
while IFS='|' read -r icon sect msg; do
    case "$icon" in
        "✓") echo -e "  ${GREEN}✓${NC} ${DIM}[${sect}]${NC} ${msg}"; OK_COUNT=$((OK_COUNT + 1)) ;;
        "⚠") echo -e "  ${YELLOW}⚠${NC} ${DIM}[${sect}]${NC} ${msg}"; WARN_COUNT=$((WARN_COUNT + 1)) ;;
        "✗") echo -e "  ${RED}✗${NC} ${DIM}[${sect}]${NC} ${msg}"; FAIL_COUNT=$((FAIL_COUNT + 1)) ;;
    esac
done < "$SUMMARY_FILE"
rm -f "$SUMMARY_FILE"

echo ""
echo -e "  Totals: ${GREEN}${OK_COUNT} passed${NC}, ${YELLOW}${WARN_COUNT} warnings${NC}, ${RED}${FAIL_COUNT} failed${NC}"
echo ""

echo -e "  ${BOLD}Next steps:${NC}"
echo -e "  ${DIM}1.${NC}  source ~/.bashrc"
echo -e "  ${DIM}2.${NC}  wsl --shutdown    ${DIM}(from Windows, to apply .wslconfig, interop and systemd)${NC}"
echo -e "  ${DIM}3.${NC}  ml                ${DIM}(activate the CUDA ML environment, if installed)${NC}"
echo ""
echo -e "  ${DIM}Re-run any time: bash ${SCRIPT_DIR}/setup-wsl.sh${NC}"
echo -e "  ${DIM}Log file: ${LOG_FILE}${NC}"
echo -e "  ${DIM}Finished: $(date '+%H:%M')${NC}"
echo ""
}

main "$@"
