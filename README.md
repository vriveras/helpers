# helpers

Development environment setup scripts for Windows, WSL/Linux and macOS.

## Quick Start

### Windows (PowerShell — run as Administrator)

```powershell
irm https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-windows.ps1 | iex
```

### WSL / Linux (bash)

```bash
curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-wsl.sh | bash
```

### macOS (Terminal)

```bash
curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-mac.sh | bash
```

Works on a brand-new Mac: it installs the Command Line Tools, clones this repo to
`~/local/sources/helpers`, then runs everything from there. Pass options with `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-mac.sh | bash -s -- --no-mobile
```

| Option | Skips |
|---|---|
| `--no-apps` | Everyday GUI apps (browsers, Raycast, Figma…) |
| `--no-mobile` | Xcode, Android Studio, Flutter, CocoaPods |
| `--no-ml` | The ML environment (`setup-ai-mac.sh`) |
| `--no-defaults` | Changes to macOS system preferences |

Re-running is safe: `bash ~/local/sources/helpers/scripts/setup-mac.sh`

Run it in the macOS **Terminal** app (or Ghostty), not in an editor or app-embedded terminal:
an app that restarts to update would stop the setup with it. It takes 30–60 minutes, and macOS
may ask for your password a few times while apps install.

## Scripts

| Script | Platform | What it does |
|---|---|---|
| `setup-windows.ps1` | Windows | Dev tools, VS, Oh My Posh, WSL distro (uses `dev-config.winget`) |
| `setup-wsl.sh` | WSL / Ubuntu | Rust, Node (nvm), Bun, .NET, pyenv, Claude Code, Copilot CLI |
| `setup-ai-wsl.sh` | WSL + NVIDIA | CUDA, cuDNN, PyTorch (CUDA), HF stack |
| `setup-mac.sh` | macOS | Everything below, then calls `setup-ai-mac.sh` |
| `setup-ai-mac.sh` | macOS (Apple Silicon) | PyTorch (Metal/MPS), MLX, HF stack, model research toolkit, in `~/.venvs/ml` |
| `setup-mcp.sh` | WSL | Playwright + Azure DevOps MCP servers for Claude Code |
| `launch-edge.sh` / `.ps1` | WSL / Windows | Edge with CDP on port 9222 for Playwright |

### What `setup-mac.sh` installs

The package list is in [`scripts/dev-config.Brewfile`](scripts/dev-config.Brewfile). VS Code
extensions are in [`scripts/vscode-extensions.txt`](scripts/vscode-extensions.txt), and the
starter settings are in [`scripts/vscode-settings.json`](scripts/vscode-settings.json).

- **Base:** Command Line Tools, Rosetta, Homebrew, git, gh with the Copilot extension, an SSH key in the Keychain, Oh My Posh, and CLI tools (ripgrep, fzf, bat, eza, zoxide, lazygit, delta…)
- **Languages:** Node LTS (fnm), Bun, pnpm, Deno, Python (uv), Rust (rustup), Go, .NET SDK, Ruby
- **Web/backend:** Postgres 17, Redis, DuckDB, mkcert, OrbStack (Docker), Terraform, and the AWS, Azure, GCP, Fly, Vercel and Netlify CLIs
- **Mobile:** Xcode (optional, App Store), iOS Simulator, CocoaPods, Fastlane, Android Studio, JDK 17, Flutter, EAS
- **AI tools:** Claude Code, GitHub Copilot CLI, Ollama, LM Studio, llama.cpp
- **ML (`setup-ai-mac.sh`):** PyTorch on the Apple GPU, Transformers, Datasets, Accelerate, PEFT, TRL, MLX and mlx-lm (LoRA fine-tuning on the Mac), plus einops, x-transformers, Lightning, Hydra, W&B, MLflow and Jupyter. It ends with a smoke test that trains a small looped (weight-tied) transformer on the GPU.
- **Shell:** a managed block in `~/.zshrc`, with the same `~/local/{sources,tools,vault,scratch}` layout and `yolo` / `yoloresume` / `yoloedge` aliases as WSL
- **macOS:** show hidden files, fast key repeat, no smart quotes or autocorrect, Dock autohide

Logs: `~/local/logs/setup-mac_*.log`
