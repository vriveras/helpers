# Windows Development Environment Setup Script
# Same toolset as setup-mac.sh / setup-wsl.sh (see the parity table in README.md)
#
#   irm https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-windows.ps1 | iex
#   .\setup-windows.ps1 [-NoApps] [-NoMobile] [-NoML] [-NoCloud]
#   With irm | iex, set options as environment variables first, e.g.:  $env:SETUP_MOBILE = '0'
param(
    [switch]$NoApps,     # skip everyday GUI apps (browsers, Bruno, Figma)
    [switch]$NoMobile,   # skip Android Studio, JDK 17, Flutter
    [switch]$NoML,       # skip local-LLM tools and the CUDA ML environment (setup-ai-devtools.ps1)
    [switch]$NoCloud     # skip AWS / Azure / Google Cloud / Terraform / Fly CLIs
)
$SetupApps   = (-not $NoApps)   -and ($env:SETUP_APPS   -ne '0')
$SetupMobile = (-not $NoMobile) -and ($env:SETUP_MOBILE -ne '0')
$SetupML     = (-not $NoML)     -and ($env:SETUP_ML     -ne '0')
$SetupCloud  = (-not $NoCloud)  -and ($env:SETUP_CLOUD  -ne '0')

# ── Self-elevate if not running as admin ─────────────────────────────────────
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if (-not $PSCommandPath) {
        # irm | iex has no file to relaunch — and 'exit' would close this window
        Write-Host "  ✗  Open PowerShell as Administrator, then run the irm | iex command again." -ForegroundColor Red
        return
    }
    Write-Host "  ⚠  Not running as Administrator — requesting elevation..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    foreach ($k in $PSBoundParameters.Keys) { $argList += " -$k" }
    try {
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $argList -Verb RunAs
    } catch {
        Write-Host "  ✗  Elevation cancelled or failed. Please run as Administrator." -ForegroundColor Red
        exit 1
    }
    exit 0
}

$ErrorActionPreference = 'Stop'

# Resolve the directory this script lives in (robust against Invoke-Expression contexts)
$CompanionFiles = @("dev-config.winget", "winget-packages.txt", "vscode-extensions.txt", "vscode-settings.json",
                    "setup-ai-devtools.ps1", "setup-ai-wsl.sh", "ml-requirements.txt", "ml-smoke-test.py")
if ($PSScriptRoot) {
    $ScriptDir = $PSScriptRoot
} elseif ($PSCommandPath) {
    $ScriptDir = Split-Path -Parent $PSCommandPath
} else {
    # Running via iex (no file on disk) — download companion files from GitHub
    $ScriptDir = Join-Path $env:TEMP "helpers-setup"
    if (-not (Test-Path $ScriptDir)) { New-Item -ItemType Directory -Path $ScriptDir -Force | Out-Null }
    $baseUrl = "https://raw.githubusercontent.com/vriveras/helpers/main/scripts"
    Write-Host "  " -NoNewline; Write-Host "→" -ForegroundColor Blue -NoNewline; Write-Host " Running via Invoke-Expression — downloading companion files..."
    foreach ($f in $CompanionFiles) {
        try {
            Invoke-WebRequest -Uri "$baseUrl/$f" -OutFile (Join-Path $ScriptDir $f) -UseBasicParsing
        } catch {
            Write-Host "  ⚠  Could not download $f from GitHub: $_" -ForegroundColor Yellow
        }
    }
}

# ── Log File ─────────────────────────────────────────────────────────────────
$logDir = Join-Path $HOME "local\logs"
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
$logFile = Join-Path $logDir "setup-windows_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
Start-Transcript -Path $logFile -Append | Out-Null

# Summary tracking
$script:summary = [System.Collections.ArrayList]::new()
function Add-Summary { param([string]$icon, [string]$section, [string]$msg) $script:summary.Add([PSCustomObject]@{ Icon=$icon; Section=$section; Message=$msg }) | Out-Null }

# ── Colors / Helpers ─────────────────────────────────────────────────────────
function Log     { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "→" -ForegroundColor Blue -NoNewline; Write-Host " $msg" }
function Ok      { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "✓" -ForegroundColor Green -NoNewline; Write-Host " $msg"; Add-Summary "✓" $script:currentSection $msg }
function Warn    { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "⚠" -ForegroundColor Yellow -NoNewline; Write-Host "  $msg"; Add-Summary "⚠" $script:currentSection $msg }
function Fail    { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "✗" -ForegroundColor Red -NoNewline; Write-Host " $msg"; Add-Summary "✗" $script:currentSection $msg; exit 1 }
function Refresh-Path { $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User") }
function Install-WingetPackage {
    param([string]$id)
    $null = winget list --id $id --exact --accept-source-agreements --disable-interactivity 2>$null
    if ($LASTEXITCODE -eq 0) { return "present" }
    winget install --id $id --exact --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity 2>$null | Out-Null
    # -1978335189 = already installed / no applicable upgrade
    if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189) { return "installed" }
    return "failed"
}
function Section { param([string]$msg) Write-Host ""; Write-Host "┌─ $msg " -ForegroundColor Cyan -NoNewline; Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray; $script:currentSection = $msg }

# ── Banner ───────────────────────────────────────────────────────────────────
Clear-Host
Write-Host @"

  ██╗   ██╗██████╗ ██╗██╗   ██╗███████╗██████╗  █████╗ ███████╗
  ██║   ██║██╔══██╗██║██║   ██║██╔════╝██╔══██╗██╔══██╗██╔════╝
  ██║   ██║██████╔╝██║██║   ██║█████╗  ██████╔╝███████║███████╗
  ╚██╗ ██╔╝██╔══██╗██║╚██╗ ██╔╝██╔══╝  ██╔══██╗██╔══██║╚════██║
   ╚████╔╝ ██║  ██║██║ ╚████╔╝ ███████╗██║  ██║██║  ██║███████║
    ╚═══╝  ╚═╝  ╚═╝╚═╝  ╚═══╝  ╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝

                    ██████╗ ███████╗██╗   ██╗
                    ██╔══██╗██╔════╝██║   ██║
                    ██║  ██║█████╗  ██║   ██║
                  · ██║  ██║██╔══╝  ╚██╗ ██╔╝
                    ██████╔╝███████╗ ╚████╔╝
                    ╚═════╝ ╚══════╝  ╚═══╝

"@ -ForegroundColor Cyan

Write-Host "  Setting up Vicente's Development Environment" -ForegroundColor DarkGray
Write-Host "  Windows · PowerShell · $(Get-Date -Format 'dddd, MMMM dd yyyy  HH:mm')" -ForegroundColor DarkGray
Write-Host ""

# ── Modern PowerShell (pwsh) ─────────────────────────────────────────────────
Section "PowerShell 7+ (latest)"
$pwshInstalled = [bool](Get-Command pwsh -ErrorAction SilentlyContinue)
$pwshNeedsWork = $true

if ($pwshInstalled) {
    Log "Upgrading PowerShell 7 via winget..."
    winget upgrade --id Microsoft.PowerShell --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity 2>$null
    # Exit code 0 = upgraded, -1978335189 (0x8A150013) = no update available — both are fine
    if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189) { $pwshNeedsWork = $false }
} else {
    Log "Installing PowerShell 7 via winget..."
    winget install --id Microsoft.PowerShell --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    if ($LASTEXITCODE -eq 0) { $pwshNeedsWork = $false }
}

if ($pwshNeedsWork) {
    Warn "winget failed — trying GitHub MSI installer..."
    $arch = if ([Environment]::Is64BitOperatingSystem) { "x64" } else { "x86" }
    # Fetch the latest release tag from GitHub API
    try {
        $latestRelease = (Invoke-RestMethod -Uri "https://api.github.com/repos/PowerShell/PowerShell/releases/latest").tag_name -replace '^v', ''
        Log "Latest release: $latestRelease"
    } catch {
        $latestRelease = "7.5.1"
        Warn "Could not query GitHub API — falling back to v$latestRelease"
    }
    $msiUrl = "https://github.com/PowerShell/PowerShell/releases/download/v$latestRelease/PowerShell-$latestRelease-win-$arch.msi"
    $msiPath = "$env:TEMP\pwsh-install.msi"
    Log "Downloading from $msiUrl..."
    Invoke-WebRequest -Uri $msiUrl -OutFile $msiPath -UseBasicParsing
    Log "Running MSI installer..."
    Start-Process msiexec.exe -ArgumentList "/i `"$msiPath`" /qn ADD_EXPLORER_CONTEXT_MENU_OPENPOWERSHELL=1 ADD_FILE_CONTEXT_MENU_RUNPOWERSHELL=1 ENABLE_PSREMOTING=0 REGISTER_MANIFEST=1 USE_MU=1 ENABLE_MU=1 ADD_PATH=1" -Wait
    Remove-Item $msiPath -ErrorAction SilentlyContinue
}
# Refresh PATH
$env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
if (Get-Command pwsh -ErrorAction SilentlyContinue) {
    $pwshVer = (pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()') 2>$null
    Ok "PowerShell $pwshVer (latest)"
} else {
    Warn "PowerShell 7 installed — restart your terminal and re-run to use pwsh"
}

# ── VS Code ─────────────────────────────────────────────────────────────────
Section "Visual Studio Code"
if (Get-Command code -ErrorAction SilentlyContinue) {
    $codeVer = (code --version 2>$null | Select-Object -First 1)
    Ok "VS Code $codeVer already installed"
} else {
    Log "Installing Visual Studio Code..."
    winget install --id Microsoft.VisualStudioCode --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    if (Get-Command code -ErrorAction SilentlyContinue) {
        $codeVer = (code --version 2>$null | Select-Object -First 1)
        Ok "VS Code $codeVer installed"
    } else {
        Warn "VS Code installed — restart terminal to use 'code' command"
    }
}

# ── Visual Studio Enterprise ────────────────────────────────────────────────
Section "Visual Studio Enterprise"
$vsWhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vsInstalled = $false
if (Test-Path $vsWhere) {
    $vsPath = & $vsWhere -products 'Microsoft.VisualStudio.Product.Enterprise' -latest -property installationPath 2>$null
    if ($vsPath) { $vsInstalled = $true }
}

# Workload IDs
$workloads = @(
    "Microsoft.VisualStudio.Workload.NativeDesktop",     # C++ / CMake
    "Microsoft.VisualStudio.Workload.ManagedDesktop",     # C# / .NET
    "Microsoft.VisualStudio.Workload.NetWeb",             # ASP.NET / Web
    "Microsoft.VisualStudio.Workload.NativeGame"          # Windows Development (DirectX, Win32)
)
# Include the CMake component explicitly
$components = @(
    "Microsoft.VisualStudio.Component.VC.CMake.Project"
)

if ($vsInstalled) {
    $vsVer = & $vsWhere -products 'Microsoft.VisualStudio.Product.Enterprise' -latest -property catalog_productDisplayVersion 2>$null
    Ok "Visual Studio Enterprise $vsVer already installed"
    Log "Ensuring required workloads are present (modify)..."
    $modifyArgs = @("modify", "--installPath", $vsPath, "--passive", "--norestart")
    foreach ($wl in $workloads) { $modifyArgs += "--add"; $modifyArgs += $wl }
    foreach ($comp in $components) { $modifyArgs += "--add"; $modifyArgs += $comp }
    $installer = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vs_installer.exe"
    if (Test-Path $installer) {
        Log "Running VS Installer modify — a progress window will appear..."
        $proc = Start-Process -FilePath $installer -ArgumentList $modifyArgs -Wait -PassThru
        if ($proc.ExitCode -eq 0) {
            Ok "Workloads verified / updated"
        } else {
            Warn "VS Installer exited with code $($proc.ExitCode) — open Visual Studio Installer to verify workloads"
        }
    } else {
        Warn "VS Installer not found — open Visual Studio Installer manually to add workloads"
    }
} else {
    Log "Installing Visual Studio Enterprise with workloads (this will take a while)..."
    $bootstrapperUrl = "https://aka.ms/vs/17/release/vs_enterprise.exe"
    $bootstrapperPath = "$env:TEMP\vs_enterprise.exe"
    Log "Downloading VS Enterprise bootstrapper..."
    Invoke-WebRequest -Uri $bootstrapperUrl -OutFile $bootstrapperPath -UseBasicParsing
    $installArgs = @("--passive", "--wait", "--norestart")
    foreach ($wl in $workloads) { $installArgs += "--add"; $installArgs += $wl }
    foreach ($comp in $components) { $installArgs += "--add"; $installArgs += $comp }
    $installArgs += "--includeRecommended"
    Log "Running installer — a progress window will appear (this may take 15-30+ minutes)..."
    $proc = Start-Process -FilePath $bootstrapperPath -ArgumentList $installArgs -Wait -PassThru
    Remove-Item $bootstrapperPath -ErrorAction SilentlyContinue
    if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 3010) {
        # 3010 = success but reboot required
        if (Test-Path $vsWhere) {
            $vsVer = & $vsWhere -products 'Microsoft.VisualStudio.Product.Enterprise' -latest -property catalog_productDisplayVersion 2>$null
            Ok "Visual Studio Enterprise $vsVer installed"
        } else {
            Ok "Visual Studio Enterprise installed — restart to complete"
        }
        if ($proc.ExitCode -eq 3010) { Warn "A reboot is required to complete VS installation" }
    } else {
        Warn "VS installer exited with code $($proc.ExitCode) — open Visual Studio Installer to verify"
    }
}

# ── Oh My Posh ──────────────────────────────────────────────────────────────
Section "Oh My Posh"
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    Ok "Oh My Posh $(oh-my-posh --version) already installed"
} else {
    Log "Installing Oh My Posh..."
    winget install --id JanDeDobbeleer.OhMyPosh --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
        Ok "Oh My Posh $(oh-my-posh --version) installed"
    } else {
        Warn "Oh My Posh installed — restart terminal to use"
    }
}

# Install a Nerd Font for Oh My Posh icons
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    Log "Installing Meslo Nerd Font (recommended for Oh My Posh)..."
    try {
        oh-my-posh font install Meslo 2>$null
        Ok "Meslo Nerd Font installed — set it as your terminal font"
    } catch {
        Warn "Font install skipped — run 'oh-my-posh font install Meslo' manually"
    }
}

# ── Directories ──────────────────────────────────────────────────────────────
Section "Directories"
Log "Creating ~/local workspace..."
$dirs = @("sources", "tools", "vault", "scratch")
foreach ($d in $dirs) {
    $path = Join-Path $HOME "local\$d"
    if (-not (Test-Path $path)) { New-Item -ItemType Directory -Path $path -Force | Out-Null }
}
Ok "~/local/{$($dirs -join ', ')}"

# ── Git ──────────────────────────────────────────────────────────────────────
Section "Git"
if (Get-Command git -ErrorAction SilentlyContinue) {
    Ok "git $(git --version)"
} else {
    Log "Installing Git..."
    winget install --id Git.Git --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    Ok "git $(git --version)"
}

Log "Applying git settings (same as macOS / WSL)..."
if (-not (git config --global user.name)) {
    $gitName = Read-Host "  Full name for git commits"
    if ($gitName) { git config --global user.name "$gitName" }
}
if (-not (git config --global user.email)) {
    $gitEmail = Read-Host "  Email for git commits"
    if ($gitEmail) { git config --global user.email "$gitEmail" }
}
git config --global init.defaultBranch main
git config --global pull.rebase true
git config --global push.autoSetupRemote true
git config --global fetch.prune true
git config --global rerere.enabled true
git config --global core.editor "code --wait"
git config --global core.autocrlf true
git config --global merge.conflictStyle zdiff3
# Git Credential Manager ships with Git for Windows: browser sign-in for git push
git config --global credential.helper manager
git lfs install --skip-repo 2>$null | Out-Null
$globalIgnore = Join-Path $HOME ".gitignore_global"
if (-not (Test-Path $globalIgnore)) {
    @(".DS_Store", ".env", ".env.local", ".venv/", "__pycache__/", "*.pyc", "node_modules/", ".ipynb_checkpoints/", "wandb/", "mlruns/") | Set-Content $globalIgnore
}
git config --global core.excludesfile "$globalIgnore"
Ok "user: $(git config --global user.name) <$(git config --global user.email)>"
Ok "Git Credential Manager — git push signs in through the browser"
Log "Setting up git tree alias..."
git config --global alias.tree "log --graph --pretty=format:'%C(yellow)%h%Creset%C(auto)%d%Creset %s %Cblue[%an]%Creset %Cgreen(%ar)%Creset' --abbrev-commit --all"
Ok "Alias ready — use: git tree"

# ── GitHub CLI ───────────────────────────────────────────────────────────────
Section "GitHub CLI"
if (Get-Command gh -ErrorAction SilentlyContinue) {
    Ok "$(gh --version | Select-Object -First 1)"
} else {
    Log "Installing GitHub CLI..."
    winget install --id GitHub.cli --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    Ok "$(gh --version | Select-Object -First 1)"
}

# ── Rust ─────────────────────────────────────────────────────────────────────
Section "Rust"
if (Get-Command rustup -ErrorAction SilentlyContinue) {
    Ok "$(rustc --version)  |  cargo $(cargo --version | ForEach-Object { ($_ -split ' ')[1] })"
} else {
    Log "Downloading rustup-init.exe..."
    $rustupPath = "$env:TEMP\rustup-init.exe"
    Invoke-WebRequest -Uri "https://win.rustup.rs/x86_64" -OutFile $rustupPath -UseBasicParsing
    Log "Installing Rust toolchain..."
    & $rustupPath -y --no-modify-path
    Remove-Item $rustupPath -ErrorAction SilentlyContinue
    # Add cargo to PATH for this session
    $cargoBin = Join-Path $HOME ".cargo\bin"
    if ($env:Path -notlike "*$cargoBin*") { $env:Path = "$cargoBin;$env:Path" }
    Ok "$(rustc --version)  |  cargo $(cargo --version | ForEach-Object { ($_ -split ' ')[1] })"
}

# ── fnm + Node.js LTS ───────────────────────────────────────────────────────
Section "fnm + Node.js LTS"
if (Get-Command fnm -ErrorAction SilentlyContinue) {
    Ok "fnm already installed"
} else {
    Log "Installing fnm (Fast Node Manager)..."
    winget install --id Schniz.fnm --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
}

# Initialize fnm for this session
if (Get-Command fnm -ErrorAction SilentlyContinue) {
    fnm env --use-on-cd --shell power-shell | Out-String | Invoke-Expression
    Log "Installing Node.js LTS..."
    fnm install --lts
    fnm use lts-latest
    fnm default lts-latest
    Ok "Node $(node --version)  |  npm $(npm --version)"
} else {
    Warn "fnm not found in PATH — restart terminal and re-run"
}

# ── Bun ──────────────────────────────────────────────────────────────────────
Section "Bun"
if (Get-Command bun -ErrorAction SilentlyContinue) {
    Ok "Bun $(bun --version) already installed"
} else {
    Log "Installing Bun via winget..."
    winget install --id Oven-sh.Bun --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    if (Get-Command bun -ErrorAction SilentlyContinue) {
        Ok "Bun $(bun --version)"
    } else {
        Warn "Bun installed — restart terminal to use"
    }
}

# ── .NET SDK (LTS) ───────────────────────────────────────────────────────────
Section ".NET SDK + Runtime"
if (Get-Command dotnet -ErrorAction SilentlyContinue) {
    Ok ".NET SDK $(dotnet --version) already installed"
} else {
    Log "Downloading dotnet-install.ps1..."
    $dotnetInstall = "$env:TEMP\dotnet-install.ps1"
    Invoke-WebRequest -Uri "https://dot.net/v1/dotnet-install.ps1" -OutFile $dotnetInstall -UseBasicParsing
    Log "Installing .NET SDK (LTS)..."
    & $dotnetInstall -Channel LTS
    Log "Installing .NET Runtime (LTS)..."
    & $dotnetInstall -Channel LTS -Runtime dotnet
    Remove-Item $dotnetInstall -ErrorAction SilentlyContinue
    $dotnetRoot = Join-Path $HOME ".dotnet"
    if ($env:Path -notlike "*$dotnetRoot*") { $env:Path = "$dotnetRoot;$dotnetRoot\tools;$env:Path" }
    Ok ".NET SDK $(dotnet --version)"
}

# ── Packages & Apps (winget-packages.txt) ───────────────────────────────────
# Native tools (winget, npm, git, uv) write progress to stderr, which Windows PowerShell 5.1
# turns into terminating errors under 'Stop'. These sections check exit codes themselves.
$ErrorActionPreference = 'Continue'

Section "Packages & Apps (winget-packages.txt)"
$pkgFile = Join-Path $ScriptDir "winget-packages.txt"
if (-not (Test-Path $pkgFile)) {
    Warn "winget-packages.txt not found next to this script — skipped"
} else {
    $enabled = @{ core = $true; cloud = $SetupCloud; ml = $SetupML; mobile = $SetupMobile; apps = $SetupApps }
    $group = "core"; $new = 0; $present = 0; $failed = @()
    foreach ($line in Get-Content $pkgFile) {
        $line = ($line -split '#')[0].Trim()
        if (-not $line) { continue }
        if ($line -match '^\[(\w+)\]$') { $group = $Matches[1]; continue }
        if (-not $enabled[$group]) { continue }
        Log "$line"
        switch (Install-WingetPackage $line) {
            "present"   { $present++ }
            "installed" { $new++ }
            default     { $failed += $line }
        }
    }
    Refresh-Path
    Ok "winget packages: $new installed, $present already present"
    foreach ($f in $failed) { Warn "winget install failed: $f — retry: winget install --id $f" }
}

# ── Python (uv) ──────────────────────────────────────────────────────────────
Section "Python (uv)"
if (Get-Command uv -ErrorAction SilentlyContinue) {
    uv python install 3.12 2>$null | Out-Null
    foreach ($tool in @("ruff", "jupyterlab", "huggingface_hub")) {
        uv tool install --quiet $tool 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { uv tool upgrade --quiet $tool 2>$null | Out-Null }
    }
    Ok "$(uv --version) · Python 3.12 · ruff, jupyter-lab, hf"
} else {
    Warn "uv not found — restart the terminal and re-run (installed via winget above)"
}
if (Test-Path (Join-Path $HOME ".pyenv")) { Log "Old pyenv-win install found in ~\.pyenv — no longer loaded; uv manages Python now" }

# ── Global npm Packages & AI CLIs ───────────────────────────────────────────
Section "Global npm Packages & AI CLIs"
if (Get-Command npm -ErrorAction SilentlyContinue) {
    $npmGlobals = @("vite", "typescript", "tsx", "npm-check-updates", "vercel", "netlify-cli", "@github/copilot")
    if ($SetupMobile) { $npmGlobals += "eas-cli" }
    foreach ($pkg in $npmGlobals) {
        npm ls -g --depth=0 $pkg 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { Log "$pkg already installed — skipping"; continue }
        npm install -g $pkg --silent 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { Ok $pkg } else { Warn "$pkg failed — run: npm install -g $pkg" }
    }
    if (Get-Command copilot -ErrorAction SilentlyContinue) { Ok "GitHub Copilot CLI $(copilot --version 2>&1 | Select-Object -First 1)" }
} else {
    Warn "Node.js not available yet — skipping npm global installs (restart and re-run)"
}
Refresh-Path
if (Get-Command claude -ErrorAction SilentlyContinue) {
    Ok "Claude Code $(claude --version 2>&1 | Select-Object -First 1)"
} else {
    Warn "Claude Code not found — run: winget install Anthropic.ClaudeCode"
}

# ── Mobile (Android / Flutter) ───────────────────────────────────────────────
if ($SetupMobile) {
    Section "Mobile (Android / Flutter)"
    $flutterDir = Join-Path $HOME "local\tools\flutter"
    if (-not (Test-Path (Join-Path $flutterDir "bin\flutter.bat"))) {
        Log "Cloning Flutter stable SDK → $flutterDir ..."
        git clone --quiet --depth 1 -b stable https://github.com/flutter/flutter.git $flutterDir 2>$null
    }
    if (Test-Path (Join-Path $flutterDir "bin\flutter.bat")) {
        $flutterBin = Join-Path $flutterDir "bin"
        $userPath = [System.Environment]::GetEnvironmentVariable("Path", "User")
        if ($userPath -notlike "*$flutterBin*") { [System.Environment]::SetEnvironmentVariable("Path", "$userPath;$flutterBin", "User") }
        Refresh-Path
        & (Join-Path $flutterBin "flutter.bat") config --no-analytics 2>$null | Out-Null
        Ok "Flutter SDK at $flutterDir"
    } else {
        Warn "Flutter clone failed — see https://docs.flutter.dev/get-started/install/windows"
    }
    if (Test-Path "$env:ProgramFiles\Android\Android Studio") { Ok "Android Studio installed — open it once to download the SDK + an emulator" }
    Log "iOS apps need Xcode, which is macOS-only — use setup-mac.sh for iOS work"
}

# ── VS Code Extensions & Settings ────────────────────────────────────────────
Section "VS Code Extensions & Settings"
Refresh-Path
$extFile = Join-Path $ScriptDir "vscode-extensions.txt"
if ((Get-Command code -ErrorAction SilentlyContinue) -and (Test-Path $extFile)) {
    $installedExt = @(code --list-extensions 2>$null | ForEach-Object { $_.ToLower() })
    $extNew = 0
    foreach ($line in Get-Content $extFile) {
        $ext = ($line -split '#')[0].Trim()
        if (-not $ext -or $installedExt -contains $ext.ToLower()) { continue }
        code --install-extension $ext --force 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { $extNew++ } else { Warn "Extension failed: $ext" }
    }
    code --install-extension ms-vscode-remote.remote-wsl --force 2>$null | Out-Null
    Ok "Extensions: $extNew installed (list: scripts/vscode-extensions.txt) + Remote - WSL"

    $vscSettings = Join-Path $env:APPDATA "Code\User\settings.json"
    $settingsSrc = Join-Path $ScriptDir "vscode-settings.json"
    if ((Test-Path $vscSettings) -and ((Get-Item $vscSettings).Length -gt 0)) {
        Warn "settings.json already exists — left untouched (template: scripts/vscode-settings.json)"
    } elseif (Test-Path $settingsSrc) {
        New-Item -ItemType Directory -Path (Split-Path $vscSettings) -Force | Out-Null
        $mlPython = (Join-Path $HOME ".venvs\ml\Scripts\python.exe") -replace '\\', '\\'
        (Get-Content $settingsSrc -Raw).Replace('~/.venvs/ml/bin/python', $mlPython).Replace('"osx"', '"windows"').Replace('"zsh"', '"PowerShell"').Replace("'JetBrainsMono Nerd Font'", "'CaskaydiaCove Nerd Font'") |
            Set-Content $vscSettings -Encoding utf8
        Ok "settings.json written"
    }
} else {
    Warn "VS Code or vscode-extensions.txt not found — skipped extensions"
}

# ── Local HTTPS & Databases ──────────────────────────────────────────────────
Section "Local HTTPS & Databases"
if (Get-Command mkcert -ErrorAction SilentlyContinue) {
    mkcert -install 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Ok "mkcert local CA trusted (HTTPS on localhost)" } else { Warn "mkcert -install failed" }
}
# Match macOS: databases installed but not running until you start them
$pgService = Get-Service -Name "postgresql*" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($pgService) {
    Set-Service -Name $pgService.Name -StartupType Manual -ErrorAction SilentlyContinue
    Ok "PostgreSQL installed (service '$($pgService.Name)' set to manual — Start-Service $($pgService.Name))"
}
Log "Redis has no native Windows build — run it in WSL (setup-wsl.sh) or with Docker"

$ErrorActionPreference = 'Stop'

# ── PowerShell Profile ───────────────────────────────────────────────────────
Section "PowerShell Profile"
Log "Configuring PowerShell profile..."

$marker = "# >>> windows-setup >>>"
$profileDir = Split-Path $PROFILE -Parent

# Write to both Windows PowerShell and pwsh profiles
$profiles = @($PROFILE)
$pwshProfile = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "PowerShell\Microsoft.PowerShell_profile.ps1"
if ($pwshProfile -ne $PROFILE) { $profiles += $pwshProfile }

$profileBlock = @'

# >>> windows-setup >>>
# Rust
$cargoEnv = Join-Path $HOME ".cargo\bin"
if (Test-Path $cargoEnv) { $env:Path = "$cargoEnv;$env:Path" }

# fnm (Node.js)
if (Get-Command fnm -ErrorAction SilentlyContinue) {
    fnm env --use-on-cd --shell power-shell | Out-String | Invoke-Expression
}

# Bun
$bunBin = Join-Path $HOME ".bun\bin"
if (Test-Path $bunBin) { $env:Path = "$bunBin;$env:Path" }

# .NET
$dotnetRoot = Join-Path $HOME ".dotnet"
if (Test-Path $dotnetRoot) {
    $env:DOTNET_ROOT = $dotnetRoot
    $env:Path = "$dotnetRoot;$dotnetRoot\tools;$env:Path"
}

# Local tools
$localTools = Join-Path $HOME "local\tools"
if (Test-Path $localTools) { $env:Path = "$localTools;$env:Path" }

# Oh My Posh
if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    oh-my-posh init pwsh | Invoke-Expression
}

# uv tools (ruff, jupyter-lab, hf)
$uvTools = Join-Path $HOME ".local\bin"
if (Test-Path $uvTools) { $env:Path = "$uvTools;$env:Path" }

# Shell helpers
if (Get-Command zoxide -ErrorAction SilentlyContinue) { zoxide init powershell | Out-String | Invoke-Expression }
$env:EDITOR = "code --wait"

# Aliases (same as macOS / WSL)
function gohome { Set-Location ~ }
function yolo { claude --dangerously-skip-permissions @args }
function yoloresume { claude --resume --dangerously-skip-permissions @args }
function yoloedge { & "$HOME\local\sources\helpers\scripts\launch-edge.ps1" @args }
function ml { & "$HOME\.venvs\ml\Scripts\Activate.ps1" }
function ll { if (Get-Command eza -ErrorAction SilentlyContinue) { eza -lah --git --group-directories-first @args } else { Get-ChildItem -Force @args } }
function lg { lazygit @args }
# <<< windows-setup <<<
'@

foreach ($prof in $profiles) {
    $profDir = Split-Path $prof -Parent
    if (-not (Test-Path $profDir)) { New-Item -ItemType Directory -Path $profDir -Force | Out-Null }

    # Replace the managed block on every run so updates reach existing machines
    if (Test-Path $prof) {
        $content = Get-Content $prof -Raw -ErrorAction SilentlyContinue
        if ($content -and $content.Contains($marker)) {
            $content = [regex]::Replace($content, '(?s)\r?\n?# >>> windows-setup >>>.*?# <<< windows-setup <<<\r?\n?', '')
            Set-Content -Path $prof -Value $content -NoNewline
        }
    }

    Add-Content -Path $prof -Value $profileBlock
    Ok "$prof updated"
}

# ── AI / ML Environment ──────────────────────────────────────────────────────
if ($SetupML) {
    $ErrorActionPreference = 'Continue'
    Section "AI / ML Environment"
    $aiScript = Join-Path $ScriptDir "setup-ai-devtools.ps1"
    if (-not (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) {
        Warn "No NVIDIA GPU driver found — skipped the CUDA ML environment (install the driver, then run setup-ai-devtools.ps1)"
    } elseif (Test-Path $aiScript) {
        Log "NVIDIA GPU found — running setup-ai-devtools.ps1 (its own summary follows)..."
        $env:SETUP_NO_BANNER = "1"
        try { & $aiScript; Ok "ML environment ready → ~\.venvs\ml (activate with: ml)" }
        catch { Warn "setup-ai-devtools.ps1 reported errors — re-run it: $_" }
        Remove-Item Env:\SETUP_NO_BANNER -ErrorAction SilentlyContinue
    } else {
        Warn "setup-ai-devtools.ps1 not found next to this script"
    }
}

# ── Windows Settings, Terminal & WSL Distro (winget configure) ────────────────
# Runs LAST: the WSL distro step reboots the machine to activate Virtual Machine
# Platform, then a RunOnce key resumes `winget configure` on next login to finish
# installing Ubuntu. Anything after this point would not run before that reboot.
Section "Windows Settings + Terminal + WSL Distro"
$devConfig = Join-Path $ScriptDir "dev-config.winget"
if (-not (Test-Path $devConfig)) {
    Warn "dev-config.winget not found next to this script — skipping"
} elseif (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Warn "winget not available — skipping Windows settings / WSL distro configuration"
} else {
    Log "Enabling winget configuration feature..."
    winget configure --enable 2>$null
    Warn "Applying OS settings, Terminal, fonts, extra tools, and installing Ubuntu."
    Warn "The machine WILL REBOOT to finish WSL — it resumes automatically at login."
    Log "Running winget configure (this may take a while)..."
    winget configure -f $devConfig --accept-configuration-agreements --disable-interactivity
    if ($LASTEXITCODE -eq 0) {
        Ok "Windows settings and WSL distro configuration applied"
    } else {
        Warn "winget configure exited with code $LASTEXITCODE — review the output above"
    }
}

# ── Done ─────────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host @"

  ╔══════════════════════════════════════════════════════╗
  ║                                                      ║
  ║              Environment Ready!                      ║
  ║                                                      ║
  ╚══════════════════════════════════════════════════════╝

"@ -ForegroundColor Green

# ── Summary ─────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host "  ┌─ Setup Summary " -ForegroundColor Cyan -NoNewline; Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray
Write-Host ""

$okCount = ($script:summary | Where-Object { $_.Icon -eq "✓" }).Count
$warnCount = ($script:summary | Where-Object { $_.Icon -eq "⚠" }).Count
$failCount = ($script:summary | Where-Object { $_.Icon -eq "✗" }).Count

foreach ($entry in $script:summary) {
    $color = switch ($entry.Icon) { "✓" { "Green" } "⚠" { "Yellow" } "✗" { "Red" } default { "White" } }
    Write-Host "  $($entry.Icon)" -ForegroundColor $color -NoNewline
    Write-Host " [$($entry.Section)]" -ForegroundColor DarkGray -NoNewline
    Write-Host " $($entry.Message)"
}

Write-Host ""
Write-Host "  Totals: " -NoNewline
Write-Host "$okCount passed" -ForegroundColor Green -NoNewline
Write-Host ", " -NoNewline
Write-Host "$warnCount warnings" -ForegroundColor Yellow -NoNewline
Write-Host ", " -NoNewline
Write-Host "$failCount failed" -ForegroundColor Red
Write-Host ""

Write-Host "  Next steps:" -ForegroundColor White
Write-Host "  1." -ForegroundColor DarkGray -NoNewline; Write-Host "  Restart your terminal (or run: . `$PROFILE)"
Write-Host "  2." -ForegroundColor DarkGray -NoNewline; Write-Host "  gh auth login   (then: git push signs in through the browser)"
Write-Host "  3." -ForegroundColor DarkGray -NoNewline; Write-Host "  Set terminal font to 'MesloLGM Nerd Font' for Oh My Posh icons"
Write-Host "  4." -ForegroundColor DarkGray -NoNewline; Write-Host "  Configure the WSL / Linux shell (Ubuntu was installed above):"
Write-Host "       " -NoNewline; Write-Host "wsl -d Ubuntu   " -ForegroundColor Cyan -NoNewline; Write-Host "(first launch — create your Linux user)"
Write-Host "       " -NoNewline; Write-Host "then inside Ubuntu run: " -NoNewline; Write-Host "curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-wsl.sh | bash" -ForegroundColor Cyan
Write-Host "  5." -ForegroundColor DarkGray -NoNewline; Write-Host "  Consider running from pwsh (PowerShell 7) going forward"
Write-Host ""
Write-Host "  Log file: $logFile" -ForegroundColor DarkGray
Write-Host "  Finished: $(Get-Date -Format 'HH:mm')" -ForegroundColor DarkGray
Write-Host ""

Stop-Transcript | Out-Null
