# helpers

Development environment setup scripts for Windows, WSL/Linux and macOS.

## Quick Start

### Windows (PowerShell — run as Administrator)

```powershell
irm https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-windows.ps1 | iex
```

Options: `-NoApps`, `-NoMobile`, `-NoML`, `-NoCloud` when running the file
(`.\setup-windows.ps1 -NoMobile`). With `irm | iex`, set `$env:SETUP_MOBILE = '0'` (and so on) first.
It reboots once to finish WSL; then open Ubuntu and run the WSL command below.

### WSL / Linux (bash)

```bash
curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-wsl.sh | bash
```

Options (after `bash -s --`): `--no-ml`, `--no-docker` (if you use Docker Desktop on Windows), `--no-cloud`.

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
| `setup-windows.ps1` | Windows | Everything in the table below for Windows (packages in `winget-packages.txt`), calls `setup-ai-devtools.ps1` when there is an NVIDIA GPU, then `dev-config.winget` (Windows settings, Terminal, WSL + Ubuntu) |
| `setup-ai-devtools.ps1` | Windows + NVIDIA | CUDA toolkit, `~\.venvs\ml` (PyTorch CUDA + shared ML stack, bitsandbytes, Triton), smoke test, then `setup-ai-wsl.sh` inside WSL |
| `setup-wsl.sh` | WSL / Ubuntu | Everything in the table below for Linux, calls `setup-ai-wsl.sh` when the GPU is visible |
| `setup-ai-wsl.sh` | WSL + NVIDIA | CUDA toolkit, cuDNN, `~/.venvs/ml` (PyTorch CUDA + shared ML stack, bitsandbytes, DeepSpeed, Liger, flash-attn), smoke test |
| `setup-mac.sh` | macOS | Everything in the table below for macOS (packages in `dev-config.Brewfile`), calls `setup-ai-mac.sh` |
| `setup-ai-mac.sh` | macOS (Apple Silicon) | `~/.venvs/ml` (PyTorch MPS + shared ML stack, MLX, mlx-lm, Core ML tools), smoke test |
| `ml-requirements.txt` | all | The one ML package list every platform installs |
| `ml-smoke-test.py` | all | Trains a tiny looped (weight-tied) transformer on the best device (CUDA → MPS → CPU) |
| `vscode-extensions.txt` / `vscode-settings.json` | all | VS Code extensions and starter settings |
| `setup-mcp.sh` | WSL | Playwright + Azure DevOps MCP servers for Claude Code |
| `launch-edge.sh` / `.ps1` | WSL / Windows | Edge with CDP on port 9222 for Playwright |

## Platform parity

Each platform gets the same toolset on its own. Where a tool can't exist on a platform, the closest equivalent is used.

| | macOS | Windows | WSL / Ubuntu |
|---|---|---|---|
| Package source | Homebrew (`dev-config.Brewfile`) | winget (`winget-packages.txt`) | apt + official installers |
| Git, gh, Git Credential Manager | ✓ | ✓ | ✓ (uses the Windows GCM) |
| SSH key + `gh auth login` | ✓ (Keychain) | — (GCM browser sign-in) | ✓ |
| CLI tools (ripgrep, fd, fzf, bat, eza, zoxide, jq, yq, lazygit, delta, direnv) | ✓ | ✓ | ✓ |
| Oh My Posh prompt | ✓ | ✓ | ✓ |
| Node LTS (fnm), Bun, pnpm, Deno | ✓ | ✓ | ✓ |
| Python (uv), Rust, Go, .NET | ✓ | ✓ | ✓ |
| Visual Studio | — | ✓ | — |
| Postgres, DuckDB, mkcert | ✓ | ✓ | ✓ |
| Redis | ✓ | in WSL / Docker | ✓ |
| Docker | OrbStack | Docker Desktop | Docker Engine (`--no-docker` to use Desktop's) |
| Terraform, AWS, Azure, GCP, Fly | ✓ | ✓ | ✓ |
| Vercel, Netlify, Vite, TypeScript, tsx | ✓ | ✓ | ✓ |
| Claude Code, Copilot CLI | ✓ | ✓ | ✓ |
| Ollama, LM Studio, llama.cpp | ✓ | ✓ | use the Windows apps |
| VS Code extensions + settings | ✓ | ✓ | ✓ (WSL side) |
| Android Studio, JDK 17, Flutter, EAS | ✓ | ✓ | — (use Windows) |
| Xcode, iOS Simulator, CocoaPods | ✓ | — macOS only | — macOS only |
| ML stack (`ml-requirements.txt`) in `~/.venvs/ml` | ✓ (MPS) | ✓ (CUDA) | ✓ (CUDA) |
| MLX, mlx-lm, Core ML | ✓ | — Apple only | — Apple only |
| bitsandbytes, Triton | — NVIDIA only | ✓ | ✓ |
| flash-attn, DeepSpeed, Liger kernels | — NVIDIA only | — Linux only, use WSL | ✓ |
| Looped transformer smoke test | ✓ | ✓ | ✓ |
| Aliases: `ml`, `yolo`, `yoloresume`, `yoloedge`, `gohome`, `ll`, `lg`, `git tree` | ✓ | ✓ | ✓ |

On a Windows PC with an NVIDIA GPU, train in WSL: it has the full CUDA kernel stack (flash-attn, DeepSpeed).

### What `setup-mac.sh` installs

The package list is in [`scripts/dev-config.Brewfile`](scripts/dev-config.Brewfile). VS Code
extensions are in [`scripts/vscode-extensions.txt`](scripts/vscode-extensions.txt), and the
starter settings are in [`scripts/vscode-settings.json`](scripts/vscode-settings.json).

- **Base:** Command Line Tools, Rosetta, Homebrew, git, gh, Git Credential Manager, an SSH key in the Keychain, Oh My Posh, and CLI tools (ripgrep, fzf, bat, eza, zoxide, lazygit, delta…)
- **Languages:** Node LTS (fnm), Bun, pnpm, Deno, Python (uv), Rust (rustup), Go, .NET SDK, Ruby
- **Web/backend:** Postgres 17, Redis, DuckDB, mkcert, OrbStack (Docker), Terraform, and the AWS, Azure, GCP, Fly, Vercel and Netlify CLIs
- **Mobile:** Xcode (optional, App Store), iOS Simulator, CocoaPods, Fastlane, Android Studio, JDK 17, Flutter, EAS
- **AI tools:** Claude Code, GitHub Copilot CLI, Ollama, LM Studio, llama.cpp
- **ML (`setup-ai-mac.sh`):** PyTorch on the Apple GPU, the shared stack from `ml-requirements.txt` (Transformers, Datasets, Accelerate, PEFT, TRL, einops, x-transformers, Lightning, Hydra, W&B, MLflow, Jupyter…), plus MLX and mlx-lm for LoRA fine-tuning on the Mac. It ends with the looped-transformer smoke test.
- **Shell:** a managed block in `~/.zshrc`, with the same `~/local/{sources,tools,vault,scratch}` layout and aliases as Windows and WSL
- **macOS:** show hidden files, fast key repeat, no smart quotes or autocorrect, Dock autohide

Logs for every script: `~/local/logs/<script>_<date>.log`
