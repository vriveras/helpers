#!/bin/bash
# macOS Development Environment Setup Script
# macOS equivalent of setup-windows.ps1 + setup-wsl.sh (+ setup-ai-mac.sh)
#
#   curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-mac.sh | bash
#   curl -fsSL .../setup-mac.sh | bash -s -- --no-mobile --no-ml
#   bash ~/local/sources/helpers/scripts/setup-mac.sh [options]
#
# Options:
#   --no-apps       skip everyday GUI apps (browsers, Raycast, Figma…)
#   --no-mobile     skip Xcode, Android Studio, Flutter, CocoaPods
#   --no-ml         skip the ML environment (setup-ai-mac.sh)
#   --no-defaults   don't change macOS system preferences
#
# Safe to re-run: installed things are skipped, failed things are retried.
set -euo pipefail

# Everything runs inside main() so bash reads the whole file before executing:
# with curl | bash, any command could otherwise eat the rest of the script from stdin.
main() {

REPO_URL="https://github.com/vriveras/helpers.git"
REPO_DIR="$HOME/local/sources/helpers"

# ── Options ───────────────────────────────────────────────────────────────────
SETUP_APPS=1; SETUP_MOBILE=1; SETUP_ML=1; SETUP_DEFAULTS=1
for arg in "$@"; do
    case "$arg" in
        --no-apps)     SETUP_APPS=0 ;;
        --no-mobile)   SETUP_MOBILE=0 ;;
        --no-ml)       SETUP_ML=0 ;;
        --no-defaults) SETUP_DEFAULTS=0 ;;
        -h|--help)     sed -n '2,16p' "${BASH_SOURCE[0]:-$0}" 2>/dev/null || echo "See README.md"; exit 0 ;;
        *) echo "Unknown option: $arg (try --help)"; exit 1 ;;
    esac
done
export SETUP_APPS SETUP_MOBILE SETUP_ML

# When piped from curl, stdin is the script itself — prompts must read the terminal.
if [ -r /dev/tty ]; then TTY=/dev/tty; else TTY=/dev/null; fi
ask() {  # ask "Question" default(y|n) → returns 0 for yes
    local prompt="$1" default="$2" reply=""
    if [ "$default" = "y" ]; then prompt="$prompt [Y/n] "; else prompt="$prompt [y/N] "; fi
    printf "  %s" "$prompt"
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
LOG_FILE="$LOG_DIR/setup-mac_$(date '+%Y%m%d_%H%M%S').log"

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
echo -e "  ${DIM}macOS $(sw_vers -productVersion 2>/dev/null) · $(uname -m) · $(date '+%A, %B %d %Y  %H:%M')${NC}"
echo ""

# ── Preflight ─────────────────────────────────────────────────────────────────
section "Preflight"
[ "$(uname)" = "Darwin" ] || die "This script is for macOS — use setup-wsl.sh on Linux"
[ "$EUID" -ne 0 ] || die "Run as your normal user, not with sudo"
ARCH="$(uname -m)"
if [ "$ARCH" = "arm64" ]; then BREW_PREFIX="/opt/homebrew"; else BREW_PREFIX="/usr/local"; fi
ok "macOS $(sw_vers -productVersion) on ${ARCH}"
log "Options → apps=${SETUP_APPS} mobile=${SETUP_MOBILE} ml=${SETUP_ML} defaults=${SETUP_DEFAULTS}"

log "Administrator password is needed once (Homebrew, apps, system settings)..."
sudo -v < "$TTY" || die "sudo is required"
# Keep sudo alive until this script exits
( while kill -0 "$$" 2>/dev/null; do sudo -n true; sleep 50; done ) 2>/dev/null &
ok "sudo ready"

# ── Xcode Command Line Tools ──────────────────────────────────────────────────
section "Xcode Command Line Tools"
if xcode-select -p &>/dev/null; then
    ok "Already installed: $(xcode-select -p)"
else
    log "Installing Command Line Tools (git, clang, make)..."
    # Headless install via softwareupdate — no GUI dialog
    CLT_FLAG="/tmp/.com.apple.dt.CommandLineTools.installondemand.in-progress"
    touch "$CLT_FLAG"
    CLT_LABEL=$(softwareupdate -l 2>/dev/null | grep -E '\* Label: Command Line Tools' | sed 's/^.*Label: //' | sort -V | tail -n1 || true)
    if [ -n "$CLT_LABEL" ]; then
        sudo softwareupdate -i "$CLT_LABEL" --verbose
    fi
    rm -f "$CLT_FLAG"
    if ! xcode-select -p &>/dev/null; then
        warn "Headless install unavailable — opening the installer window"
        xcode-select --install 2>/dev/null || true
        prompt "Finish the Command Line Tools installer, then press Enter... " >/dev/null
    fi
    xcode-select -p &>/dev/null || die "Command Line Tools are required — install them and re-run"
    ok "Command Line Tools installed"
fi

if [ "$ARCH" = "arm64" ]; then
    if /usr/bin/pgrep -q oahd; then
        ok "Rosetta 2 already installed"
    elif sudo softwareupdate --install-rosetta --agree-to-license &>/dev/null; then
        ok "Rosetta 2 installed (x86 tools & some Android images)"
    else
        warn "Rosetta 2 install failed — run: softwareupdate --install-rosetta"
    fi
fi

# ── Directories ───────────────────────────────────────────────────────────────
section "Directories"
log "Creating ~/local workspace..."
mkdir -p "$HOME"/local/{sources,tools,vault,scratch}
ok "~/local/{sources, tools, vault, scratch}"

# ── helpers repo ──────────────────────────────────────────────────────────────
section "helpers repo"
# Use the checkout this script is running from; otherwise (curl | bash) clone it.
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/dev-config.Brewfile" ]; then
    ok "Using local checkout: ${SCRIPT_DIR%/scripts}"
else
    if [ -d "$REPO_DIR/.git" ]; then
        log "Updating ${REPO_DIR}..."
        git -C "$REPO_DIR" pull --ff-only --quiet || warn "Could not update ${REPO_DIR} — using it as is"
    else
        log "Cloning ${REPO_URL} → ${REPO_DIR}..."
        git clone --quiet "$REPO_URL" "$REPO_DIR" || die "Could not clone ${REPO_URL}"
    fi
    SCRIPT_DIR="$REPO_DIR/scripts"
    ok "helpers at ${REPO_DIR}"
fi
[ -f "$SCRIPT_DIR/dev-config.Brewfile" ] || die "dev-config.Brewfile not found in ${SCRIPT_DIR}"

# ── Homebrew ──────────────────────────────────────────────────────────────────
section "Homebrew"
if [ -x "$BREW_PREFIX/bin/brew" ]; then
    log "Homebrew already installed — updating..."
else
    log "Installing Homebrew..."
    NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" \
        || die "Homebrew install failed"
fi
eval "$("$BREW_PREFIX/bin/brew" shellenv)"
export HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1
brew update --quiet || warn "brew update failed — continuing with current formulae"
ok "$(brew --version | head -1)"

# ── Packages & Apps ───────────────────────────────────────────────────────────
section "Packages & Apps (dev-config.Brewfile)"
# Newer Homebrew refuses third-party tap packages until they are trusted.
# Trust exactly the ones the Brewfile names (older Homebrew lacks `brew trust`).
TAP_PKGS="$(sed -nE 's/^[[:space:]]*brew "([^"/]+\/[^"/]+\/[^"]+)".*/\1/p' "$SCRIPT_DIR/dev-config.Brewfile")"
if [ -n "$TAP_PKGS" ] && brew trust --help &>/dev/null; then
    # shellcheck disable=SC2086
    brew trust --formula $TAP_PKGS &>/dev/null && ok "Trusted tap formulae: $(echo $TAP_PKGS | tr '\n' ' ')"
fi
log "Running brew bundle — this is the long part (15–40 min on a new Mac)..."
log "macOS may ask for your password again while installing some apps — that's expected."
if brew bundle --file="$SCRIPT_DIR/dev-config.Brewfile"; then
    ok "All Brewfile packages installed"
else
    warn "Some Brewfile packages failed — check the log, then re-run this script"
fi
# Tools installed by brew bundle that live outside the default PATH
export PATH="$BREW_PREFIX/opt/rustup/bin:$BREW_PREFIX/opt/ruby/bin:$HOME/.cargo/bin:$HOME/.local/bin:$HOME/.bun/bin:$PATH"
hash -r

# ── Git ───────────────────────────────────────────────────────────────────────
section "Git"
ok "$(git --version)"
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
git config --global core.excludesfile "$HOME/.gitignore_global"
if have delta; then
    git config --global core.pager delta
    git config --global interactive.diffFilter "delta --color-only"
    git config --global delta.navigate true
    git config --global merge.conflictStyle zdiff3
fi
git lfs install --skip-repo &>/dev/null || true
if have git-credential-manager; then
    git-credential-manager configure &>/dev/null || true
    ok "Git Credential Manager — git push signs in through the browser"
else
    warn "Git Credential Manager not found — brew install --cask git-credential-manager"
fi
git config --global alias.tree "log --graph --pretty=format:'%C(yellow)%h%Creset%C(auto)%d%Creset %s %Cblue[%an]%Creset %Cgreen(%ar)%Creset' --abbrev-commit --all"
ok "user: $(git config --global user.name || echo '?') <$(git config --global user.email || echo '?')>"
ok "Alias ready — use: git tree"

if [ ! -f "$HOME/.gitignore_global" ]; then
    cat > "$HOME/.gitignore_global" <<'EOF'
.DS_Store
.env
.env.local
.venv/
__pycache__/
*.pyc
node_modules/
.ipynb_checkpoints/
wandb/
mlruns/
EOF
    ok "~/.gitignore_global created"
fi

# ── SSH Key ───────────────────────────────────────────────────────────────────
section "SSH Key"
mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
if [ -f "$HOME/.ssh/id_ed25519" ]; then
    warn "~/.ssh/id_ed25519 already exists — skipped"
else
    ssh-keygen -t ed25519 -C "$(git config --global user.email || whoami)" -f "$HOME/.ssh/id_ed25519" -N "" -q
    ok "ed25519 key created"
fi
if ! grep -q "UseKeychain" "$HOME/.ssh/config" 2>/dev/null; then
    cat >> "$HOME/.ssh/config" <<'EOF'

Host *
  AddKeysToAgent yes
  UseKeychain yes
  IdentityFile ~/.ssh/id_ed25519
EOF
    chmod 600 "$HOME/.ssh/config"
fi
ssh-add --apple-use-keychain "$HOME/.ssh/id_ed25519" &>/dev/null || true
ok "Key loaded into the macOS keychain"

# ── GitHub CLI ────────────────────────────────────────────────────────────────
section "GitHub CLI"
if ! have gh; then
    warn "gh not installed — skipped"
elif gh auth status &>/dev/null; then
    ok "$(gh --version | head -1) — already logged in"
elif [ "$TTY" != "/dev/null" ] && ask "Log in to GitHub now (also uploads your SSH key)?" y; then
    if gh auth login --hostname github.com --git-protocol ssh --web < "$TTY"; then
        ok "Logged in to GitHub"
    else
        warn "GitHub login failed — run: gh auth login"
    fi
else
    warn "Not logged in — run: gh auth login"
fi
if have gh && gh auth status &>/dev/null; then
    gh extension install github/gh-copilot &>/dev/null || gh extension upgrade gh-copilot &>/dev/null || true
    ok "gh copilot extension"
fi

# ── Rust ──────────────────────────────────────────────────────────────────────
section "Rust"
if have rustup; then
    rustup default stable &>/dev/null || true
    rustup component add rust-analyzer clippy rustfmt &>/dev/null || true
    if have rustc; then
        ok "$(rustc --version)  |  cargo $(cargo --version | awk '{print $2}')"
    else
        warn "Rust toolchain not ready — run: rustup default stable"
    fi
else
    warn "rustup not installed — check the Brewfile step"
fi

# ── fnm + Node.js LTS ─────────────────────────────────────────────────────────
section "fnm + Node.js LTS"
if have fnm; then
    eval "$(fnm env --shell bash)"
    fnm install --lts &>/dev/null || true
    fnm default lts-latest &>/dev/null || true
    fnm use lts-latest &>/dev/null || true
    hash -r
    if have node; then
        ok "Node $(node --version)  |  npm $(npm --version)"
    else
        warn "Node not available — run: fnm install --lts"
    fi
else
    warn "fnm not installed — check the Brewfile step"
fi
have bun  && ok "Bun $(bun --version)"
have pnpm && ok "pnpm $(pnpm --version)"
have deno && ok "$(deno --version | head -1)"
have go   && ok "$(go version | awk '{print $3}')"
have dotnet && ok ".NET SDK $(dotnet --version 2>/dev/null)"

# ── Global npm Packages ───────────────────────────────────────────────────────
section "Global npm Packages"
if have npm; then
    NPM_GLOBALS="vite typescript tsx npm-check-updates vercel netlify-cli @github/copilot"
    [ "$SETUP_MOBILE" = "1" ] && NPM_GLOBALS="$NPM_GLOBALS eas-cli"
    for pkg in $NPM_GLOBALS; do
        if npm ls -g --depth=0 "$pkg" &>/dev/null; then
            log "${pkg} already installed — skipping"
        elif npm install -g "$pkg" --silent &>/dev/null; then
            ok "${pkg}"
        else
            warn "${pkg} failed — run: npm install -g ${pkg}"
        fi
    done
    have vite    && ok "Vite $(vite --version 2>/dev/null)"
    have copilot && ok "GitHub Copilot CLI $(copilot --version 2>&1 | head -1)"
else
    warn "npm not available — skipping global packages (re-run after Node installs)"
fi
if have claude; then
    ok "Claude Code $(claude --version 2>&1 | head -1)"
else
    warn "Claude Code not found — run: brew install --cask claude-code"
fi

# ── Mobile ────────────────────────────────────────────────────────────────────
if [ "$SETUP_MOBILE" = "1" ]; then
    section "Mobile (Xcode / Android)"
    XCODE_APP="$(ls -d /Applications/Xcode*.app 2>/dev/null | head -1 || true)"
    if [ -z "$XCODE_APP" ]; then
        log "Xcode is ~15 GB and needs your Apple ID (App Store)."
        if [ "$TTY" != "/dev/null" ] && ask "Install Xcode now from the App Store?" n; then
            # mas 7+ needs root to install (it writes the App Store receipt into the app)
            if ! sudo mas install 497799835; then
                warn "mas reported an error — if Xcode is missing, sign in to the App Store app, then run: sudo mas install 497799835"
            fi
            # Re-check either way: the download can succeed even when mas reports an error
            XCODE_APP="$(ls -d /Applications/Xcode*.app 2>/dev/null | head -1 || true)"
        else
            warn "Xcode skipped — later: sudo mas install 497799835  (or: xcodes install --latest)"
        fi
    fi
    if [ -n "$XCODE_APP" ]; then
        sudo xcode-select -s "$XCODE_APP/Contents/Developer"
        sudo xcodebuild -license accept &>/dev/null || true
        xcodebuild -runFirstLaunch &>/dev/null || true
        ok "$(xcodebuild -version | head -1) selected"
        if xcodebuild -downloadPlatform iOS &>/dev/null; then
            ok "iOS Simulator runtime installed"
        else
            warn "iOS Simulator runtime not installed — Xcode ▸ Settings ▸ Components"
        fi
    fi
    if [ -d "/Applications/Android Studio.app" ]; then
        ok "Android Studio installed — open it once to download the SDK + an emulator"
    fi
    if have flutter; then
        flutter config --no-analytics &>/dev/null || true
        ok "Flutter $(flutter --version 2>/dev/null | head -1 | awk '{print $2}')"
    fi
fi

# ── VS Code ───────────────────────────────────────────────────────────────────
section "VS Code"
CODE_BIN="$BREW_PREFIX/bin/code"
[ -x "$CODE_BIN" ] || CODE_BIN="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
if [ -x "$CODE_BIN" ]; then
    INSTALLED_EXT="$("$CODE_BIN" --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
    EXT_NEW=0; EXT_FAIL=0
    while IFS= read -r ext; do
        ext="$(echo "${ext%%#*}" | tr -d '[:space:]')"
        [ -z "$ext" ] && continue
        lower="$(echo "$ext" | tr '[:upper:]' '[:lower:]')"
        if echo "$INSTALLED_EXT" | grep -qx "$lower"; then continue; fi
        if "$CODE_BIN" --install-extension "$ext" --force &>/dev/null < /dev/null; then
            EXT_NEW=$((EXT_NEW + 1))
        else
            EXT_FAIL=$((EXT_FAIL + 1)); warn "Extension failed: ${ext}"
        fi
    done < "$SCRIPT_DIR/vscode-extensions.txt"
    ok "Extensions: ${EXT_NEW} installed, ${EXT_FAIL} failed (list: scripts/vscode-extensions.txt)"

    VSC_SETTINGS="$HOME/Library/Application Support/Code/User/settings.json"
    if [ -s "$VSC_SETTINGS" ]; then
        warn "settings.json already exists — left untouched (template: scripts/vscode-settings.json)"
    else
        mkdir -p "$(dirname "$VSC_SETTINGS")"
        sed "s#~/.venvs/ml#$HOME/.venvs/ml#" "$SCRIPT_DIR/vscode-settings.json" > "$VSC_SETTINGS"
        ok "settings.json written"
    fi
else
    warn "VS Code not found — skipped extensions"
fi

# ── Local HTTPS & Services ────────────────────────────────────────────────────
section "Local HTTPS & Databases"
if have mkcert; then
    mkcert -install &>/dev/null && ok "mkcert local CA trusted (HTTPS on localhost)" || warn "mkcert -install failed"
fi
log "Postgres 17 and Redis are installed but not running. Start when needed:"
log "  brew services start postgresql@17    brew services start redis"

# ── Shell Configuration (.zshrc) ──────────────────────────────────────────────
section "Shell Configuration"
log "Writing environment config to ~/.zshrc..."
ZSHRC="$HOME/.zshrc"
touch "$ZSHRC"
MARKER_BEGIN="# >>> mac-setup >>>"
MARKER_END="# <<< mac-setup <<<"
# Replace our managed block on each run; the rest of .zshrc is left alone.
sed -i '' "/^${MARKER_BEGIN}\$/,/^${MARKER_END}\$/d" "$ZSHRC"
cat >> "$ZSHRC" <<SHELL_CONFIG
${MARKER_BEGIN}
# Homebrew
eval "\$(${BREW_PREFIX}/bin/brew shellenv)"
export HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1
export EDITOR="code --wait"
export VISUAL="\$EDITOR"

# Languages
eval "\$(fnm env --use-on-cd --shell zsh)"
export PATH="${BREW_PREFIX}/opt/rustup/bin:\$HOME/.cargo/bin:\$PATH"
export PATH="${BREW_PREFIX}/opt/ruby/bin:\$HOME/.gem/bin:\$PATH"
export PATH="${BREW_PREFIX}/opt/postgresql@17/bin:\$PATH"
export BUN_INSTALL="\$HOME/.bun"
export PATH="\$BUN_INSTALL/bin:\$HOME/go/bin:\$HOME/.local/bin:\$PATH"

# Android / Java
export JAVA_HOME="/Library/Java/JavaVirtualMachines/zulu-17.jdk/Contents/Home"
export ANDROID_HOME="\$HOME/Library/Android/sdk"
export PATH="\$PATH:\$ANDROID_HOME/emulator:\$ANDROID_HOME/platform-tools:\$ANDROID_HOME/cmdline-tools/latest/bin"

# Local tools
export PATH="\$HOME/local/tools:\$PATH"

# Prompt & shell helpers
eval "\$(oh-my-posh init zsh)"
eval "\$(zoxide init zsh)"
eval "\$(direnv hook zsh)"
source <(fzf --zsh)
source ${BREW_PREFIX}/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source ${BREW_PREFIX}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
HISTSIZE=50000; SAVEHIST=50000
setopt SHARE_HISTORY HIST_IGNORE_DUPS

# Aliases
alias gohome='cd ~/'
alias yolo='claude --dangerously-skip-permissions'
alias yoloresume='claude --resume --dangerously-skip-permissions'
alias yoloedge='open -na "Microsoft Edge" --args --remote-debugging-port=9222 --user-data-dir="\$HOME/local/EdgePlaywright" --no-first-run --no-default-browser-check'
alias ls='eza --group-directories-first'
alias ll='eza -lah --git --group-directories-first'
alias cat='bat --paging=never'
alias lg='lazygit'
${MARKER_END}
SHELL_CONFIG
ok "~/.zshrc updated (managed block: ${MARKER_BEGIN})"

# ── macOS Preferences ─────────────────────────────────────────────────────────
if [ "$SETUP_DEFAULTS" = "1" ]; then
    section "macOS Preferences"
    # Finder
    defaults write com.apple.finder AppleShowAllFiles -bool true
    defaults write NSGlobalDomain AppleShowAllExtensions -bool true
    defaults write com.apple.finder ShowPathbar -bool true
    defaults write com.apple.finder ShowStatusBar -bool true
    defaults write com.apple.finder _FXSortFoldersFirst -bool true
    defaults write com.apple.finder FXDefaultSearchScope -string "SCcf"
    defaults write com.apple.desktopservices DSDontWriteNetworkStores -bool true
    defaults write com.apple.desktopservices DSDontWriteUSBStores -bool true
    chflags nohidden "$HOME/Library"
    # Keyboard: fast repeat; no autocorrect or smart punctuation (they break code)
    defaults write NSGlobalDomain KeyRepeat -int 2
    defaults write NSGlobalDomain InitialKeyRepeat -int 15
    defaults write NSGlobalDomain ApplePressAndHoldEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticSpellingCorrectionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticQuoteSubstitutionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticDashSubstitutionEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticCapitalizationEnabled -bool false
    defaults write NSGlobalDomain NSAutomaticPeriodSubstitutionEnabled -bool false
    # Dock
    defaults write com.apple.dock autohide -bool true
    defaults write com.apple.dock show-recents -bool false
    defaults write com.apple.dock tilesize -int 48
    # Screenshots → ~/local/scratch/screenshots
    mkdir -p "$HOME/local/scratch/screenshots"
    defaults write com.apple.screencapture location -string "$HOME/local/scratch/screenshots"
    # Expanded save/print dialogs
    defaults write NSGlobalDomain NSNavPanelExpandedStateForSaveMode -bool true
    defaults write NSGlobalDomain PMPrintingExpandedStateForPrint -bool true
    killall Finder Dock SystemUIServer &>/dev/null || true
    ok "Finder, keyboard, Dock, screenshots configured (log out to apply all)"
fi

# ── AI / ML Environment ───────────────────────────────────────────────────────
if [ "$SETUP_ML" = "1" ]; then
    section "AI / ML Environment"
    log "Running setup-ai-mac.sh (its own summary follows)..."
    if SETUP_NO_BANNER=1 bash "$SCRIPT_DIR/setup-ai-mac.sh" < "$TTY"; then
        ok "ML environment ready → ~/.venvs/ml (activate with: ml)"
    else
        warn "setup-ai-mac.sh reported errors — re-run: bash ${SCRIPT_DIR}/setup-ai-mac.sh"
    fi
fi

brew cleanup --quiet &>/dev/null || true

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
echo -e "  ${DIM}1.${NC}  exec zsh                ${DIM}(load the new shell config)${NC}"
echo -e "  ${DIM}2.${NC}  gh auth login           ${DIM}(if skipped above)${NC}"
echo -e "  ${DIM}3.${NC}  Open OrbStack once      ${DIM}(finishes Docker setup)${NC}"
[ "$SETUP_MOBILE" = "1" ] && \
echo -e "  ${DIM}4.${NC}  Open Android Studio once ${DIM}(SDK + emulator)${NC}"
[ "$SETUP_ML" = "1" ] && \
echo -e "  ${DIM}5.${NC}  ml && hf auth login     ${DIM}(ML env + Hugging Face)${NC}"
echo -e "  ${DIM}6.${NC}  Log out and back in     ${DIM}(applies all macOS preferences)${NC}"
echo ""
echo -e "  ${DIM}Re-run any time: bash ${SCRIPT_DIR}/setup-mac.sh${NC}"
echo -e "  ${DIM}Log file: ${LOG_FILE}${NC}"
echo -e "  ${DIM}Finished: $(date '+%H:%M')${NC}"
echo ""
}

main "$@"
