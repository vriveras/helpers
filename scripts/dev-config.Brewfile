# macOS packages for setup-mac.sh  (Homebrew Bundle format — this file is Ruby)
#
# Used by:  brew bundle --file=scripts/dev-config.Brewfile
# Sections can be switched off with environment variables, which setup-mac.sh
# sets from its flags:  SETUP_APPS=0  SETUP_MOBILE=0  SETUP_ML=0

def enabled?(name)
  ENV.fetch(name, "1") != "0"
end

tap "hashicorp/tap"

# ── Shell & everyday CLI ─────────────────────────────────────────────────────
brew "git"
brew "git-lfs"                  # large files / model weights
brew "gh"                       # GitHub CLI
cask "git-credential-manager"   # browser sign-in for git push (HTTPS)
brew "lazygit"
brew "git-delta"                # nicer git diffs
brew "wget"
brew "curl"
brew "jq"
brew "yq"
brew "ripgrep"
brew "fd"
brew "fzf"
brew "bat"
brew "eza"
brew "zoxide"
brew "tree"
brew "btop"
brew "tmux"
brew "watch"
brew "tlrc"                     # tldr pages
brew "oh-my-posh"               # same prompt as the Windows setup
brew "direnv"                   # per-project env vars
brew "zsh-autosuggestions"
brew "zsh-syntax-highlighting"
brew "coreutils"
brew "gnupg"
brew "pinentry-mac"
brew "openssl@3"
brew "cmake"
brew "ninja"
brew "pkgconf"

# ── Language toolchains ──────────────────────────────────────────────────────
brew "fnm"                      # Node version manager (same as Windows setup)
brew "uv"                       # Python versions, venvs, packages
brew "pnpm"
brew "bun"
brew "deno"
brew "go"
brew "rustup"
brew "ruby"                     # newer than system Ruby (CocoaPods, Fastlane)
cask "dotnet-sdk"

# ── Web / backend / cloud ────────────────────────────────────────────────────
brew "postgresql@17"
brew "redis"
brew "sqlite"
brew "duckdb"
brew "nginx"
brew "mkcert"                   # trusted HTTPS on localhost
brew "nss"
brew "httpie"
brew "hashicorp/tap/terraform"   # third-party tap: setup-mac.sh runs `brew trust` for it
brew "awscli"
cask "azure-cli"
brew "flyctl"
cask "gcloud-cli"
cask "orbstack"                 # Docker + Linux VMs (lighter than Docker Desktop)

# ── Editor, AI tools & fonts ─────────────────────────────────────────────────
cask "visual-studio-code"
cask "claude-code"
cask "font-jetbrains-mono-nerd-font"
cask "font-meslo-lg-nerd-font"         # Meslo, same Oh My Posh font as Windows

# ── ML / data (Python packages come from setup-ai-mac.sh) ────────────────────
if enabled?("SETUP_ML")
  brew "llama.cpp"              # run & quantize GGUF models locally
  brew "ffmpeg"                 # audio/video datasets
  brew "libomp"                 # OpenMP for xgboost / lightgbm
  brew "hdf5"
  brew "protobuf"
  cask "ollama-app"
  cask "lm-studio"
end

# ── Mobile ───────────────────────────────────────────────────────────────────
if enabled?("SETUP_MOBILE")
  brew "cocoapods"
  brew "watchman"               # React Native / Expo file watcher
  brew "fastlane"
  brew "xcodes"                 # install / switch Xcode versions
  brew "mas"                    # Mac App Store CLI
  cask "zulu@17"                # JDK 17 for Android / React Native
  cask "android-studio"
  cask "android-platform-tools"
  cask "flutter"
end

# ── Everyday apps ────────────────────────────────────────────────────────────
if enabled?("SETUP_APPS")
  cask "ghostty"                # GPU terminal
  cask "microsoft-edge"         # same browser as Windows (Playwright CDP)
  cask "google-chrome"
  cask "firefox"
  cask "raycast"
  cask "rectangle"
  cask "bruno"                  # API client
  cask "tableplus"
  cask "figma"
  cask "stats"                  # CPU/GPU/RAM in the menu bar
  cask "the-unarchiver"
end
