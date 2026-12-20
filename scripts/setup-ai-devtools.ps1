# AI Development Tools Setup Script (Windows + NVIDIA GPU)
# CUDA toolkit, the shared ML environment (~\.venvs\ml, same packages as macOS / WSL),
# a looped-transformer GPU smoke test, then the same setup inside WSL (setup-ai-wsl.sh).
# Run on its own, or let setup-windows.ps1 call it when an NVIDIA GPU is present.

# ── Self-elevate if not running as admin ─────────────────────────────────────
if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    if (-not $PSCommandPath) {
        Write-Host "  ✗  Open PowerShell as Administrator, then run the irm | iex command again." -ForegroundColor Red
        return
    }
    Write-Host "  ⚠  Not running as Administrator — requesting elevation..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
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
if ($PSScriptRoot) {
    $ScriptDir = $PSScriptRoot
} elseif ($PSCommandPath) {
    $ScriptDir = Split-Path -Parent $PSCommandPath
} else {
    # Running via iex (no file on disk) — download companion files from GitHub
    $ScriptDir = Join-Path $env:TEMP "helpers-setup-ai"
    if (-not (Test-Path $ScriptDir)) { New-Item -ItemType Directory -Path $ScriptDir -Force | Out-Null }
    $baseUrl = "https://raw.githubusercontent.com/vriveras/helpers/main/scripts"
    Write-Host "  " -NoNewline; Write-Host "→" -ForegroundColor Blue -NoNewline; Write-Host " Running via Invoke-Expression — downloading companion files..."
    foreach ($f in @("setup-ai-wsl.sh", "ml-requirements.txt", "ml-smoke-test.py")) {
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
$logFile = Join-Path $logDir "setup-ai-devtools_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
Start-Transcript -Path $logFile -Append | Out-Null

# Summary tracking
$script:summary = [System.Collections.ArrayList]::new()
function Add-Summary { param([string]$icon, [string]$section, [string]$msg) $script:summary.Add([PSCustomObject]@{ Icon=$icon; Section=$section; Message=$msg }) | Out-Null }

# ── Colors / Helpers ─────────────────────────────────────────────────────────
function Log     { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "→" -ForegroundColor Blue -NoNewline; Write-Host " $msg" }
function Ok      { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "✓" -ForegroundColor Green -NoNewline; Write-Host " $msg"; Add-Summary "✓" $script:currentSection $msg }
function Warn    { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "⚠" -ForegroundColor Yellow -NoNewline; Write-Host "  $msg"; Add-Summary "⚠" $script:currentSection $msg }
function Fail    { param([string]$msg) Write-Host "  " -NoNewline; Write-Host "✗" -ForegroundColor Red -NoNewline; Write-Host " $msg"; Add-Summary "✗" $script:currentSection $msg; exit 1 }
function Section { param([string]$msg) Write-Host ""; Write-Host "┌─ $msg " -ForegroundColor Cyan -NoNewline; Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray; $script:currentSection = $msg }

# ── Banner ───────────────────────────────────────────────────────────────────
if (-not $env:SETUP_NO_BANNER) { Clear-Host }
Write-Host @"

  ██╗   ██╗██████╗ ██╗██╗   ██╗███████╗██████╗  █████╗ ███████╗
  ██║   ██║██╔══██╗██║██║   ██║██╔════╝██╔══██╗██╔══██╗██╔════╝
  ██║   ██║██████╔╝██║██║   ██║█████╗  ██████╔╝███████║███████╗
  ╚██╗ ██╔╝██╔══██╗██║╚██╗ ██╔╝██╔══╝  ██╔══██╗██╔══██║╚════██║
   ╚████╔╝ ██║  ██║██║ ╚████╔╝ ███████╗██║  ██║██║  ██║███████║
    ╚═══╝  ╚═╝  ╚═╝╚═╝  ╚═══╝  ╚══════╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝

              █████╗ ██╗    ██████╗ ███████╗██╗   ██╗
             ██╔══██╗██║    ██╔══██╗██╔════╝██║   ██║
             ███████║██║    ██║  ██║█████╗  ██║   ██║
           · ██╔══██║██║    ██║  ██║██╔══╝  ╚██╗ ██╔╝
             ██║  ██║██║    ██████╔╝███████╗ ╚████╔╝
             ╚═╝  ╚═╝╚═╝    ╚═════╝ ╚══════╝  ╚═══╝

"@ -ForegroundColor Cyan

Write-Host "  Setting up Vicente's AI Development Environment" -ForegroundColor DarkGray
Write-Host "  Windows · NVIDIA RTX 6000 · $(Get-Date -Format 'dddd, MMMM dd yyyy  HH:mm')" -ForegroundColor DarkGray
Write-Host ""

# ── NVIDIA GPU Detection ─────────────────────────────────────────────────────
Section "NVIDIA GPU Detection"
$nvidiaSmiAvailable = [bool](Get-Command nvidia-smi -ErrorAction SilentlyContinue)
if ($nvidiaSmiAvailable) {
    try {
        $smiOutput = nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>$null
        if ($smiOutput) {
            $parts = $smiOutput.Split(',').Trim()
            $gpuName = $parts[0]
            $driverVer = $parts[1]
            Ok "GPU: $gpuName"
            Ok "Driver: $driverVer"
        }
        $cudaVer = (nvidia-smi 2>$null | Select-String "CUDA Version:" | ForEach-Object { ($_ -split "CUDA Version:\s*")[1].Trim() })
        if ($cudaVer) {
            Ok "CUDA (driver-reported): $cudaVer"
        }
    } catch {
        Warn "nvidia-smi found but failed to query GPU: $_"
    }
} else {
    Warn "nvidia-smi not found — NVIDIA driver may not be installed yet"
    Warn "Install the NVIDIA driver for RTX 6000 from https://www.nvidia.com/drivers/"
}

# ── NVIDIA GPU Driver ────────────────────────────────────────────────────────
Section "NVIDIA GPU Driver"
if ($nvidiaSmiAvailable) {
    $driverInfo = nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>$null
    if ($driverInfo) {
        Ok "NVIDIA driver $($driverInfo.Trim()) active (workstation GPU — managed via NVIDIA Enterprise drivers or Windows Update)"
    } else {
        Warn "Could not query driver version"
    }
} else {
    Warn "NVIDIA driver not detected — install from https://www.nvidia.com/drivers/ (select RTX 6000 / Ada Generation)"
    Warn "After installing the driver, re-run this script"
}

# ── CUDA Toolkit ─────────────────────────────────────────────────────────────
Section "CUDA Toolkit"
$cudaInstalled = $false
$cudaPath = $null

# Check if CUDA is already installed
if ($env:CUDA_PATH -and (Test-Path $env:CUDA_PATH)) {
    $cudaPath = $env:CUDA_PATH
    $cudaInstalled = $true
} else {
    # Search for CUDA installations
    $cudaBase = "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA"
    if (Test-Path $cudaBase) {
        $cudaVersions = Get-ChildItem -Path $cudaBase -Directory | Sort-Object Name -Descending
        if ($cudaVersions) {
            $cudaPath = $cudaVersions[0].FullName
            $cudaInstalled = $true
        }
    }
}

if ($cudaInstalled) {
    $nvccPath = Join-Path $cudaPath "bin\nvcc.exe"
    if (Test-Path $nvccPath) {
        $nvccVer = & $nvccPath --version 2>$null | Select-String "release" | ForEach-Object { ($_ -split "release\s+")[1].TrimEnd(',') }
        Ok "CUDA Toolkit $nvccVer already installed at $cudaPath"
    } else {
        Ok "CUDA path found at $cudaPath (nvcc not in expected location)"
    }
} else {
    Log "Installing CUDA Toolkit via winget..."
    winget install --id Nvidia.CUDA --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity 2>$null
    if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189) {
        # Refresh environment and find CUDA
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
        $cudaBase = "C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA"
        if (Test-Path $cudaBase) {
            $cudaVersions = Get-ChildItem -Path $cudaBase -Directory | Sort-Object Name -Descending
            if ($cudaVersions) {
                $cudaPath = $cudaVersions[0].FullName
                $env:CUDA_PATH = $cudaPath
                [System.Environment]::SetEnvironmentVariable("CUDA_PATH", $cudaPath, "Machine")
                $nvccPath = Join-Path $cudaPath "bin\nvcc.exe"
                if (Test-Path $nvccPath) {
                    $nvccVer = & $nvccPath --version 2>$null | Select-String "release" | ForEach-Object { ($_ -split "release\s+")[1].TrimEnd(',') }
                    Ok "CUDA Toolkit $nvccVer installed at $cudaPath"
                } else {
                    Ok "CUDA Toolkit installed at $cudaPath"
                }
            }
        } else {
            Warn "CUDA installed but path not found — restart terminal and re-run"
        }
    } else {
        Warn "CUDA Toolkit installation failed (winget exit code: $LASTEXITCODE)"
        Warn "Try manually: winget install --id Nvidia.CUDA --source winget"
    }
}

# ── ML Environment (uv) ──────────────────────────────────────────────────────
# Same package list as macOS and WSL (ml-requirements.txt). uv's --torch-backend auto
# reads the NVIDIA driver and installs the matching CUDA build of PyTorch; PyTorch
# bundles cuDNN, so no separate cuDNN install is needed for training.
# Native tools write progress to stderr, which Windows PowerShell 5.1 turns into
# terminating errors under 'Stop'; this section checks exit codes itself.
$ErrorActionPreference = 'Continue'
Section "ML Environment (uv)"
$env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Log "Installing uv via winget..."
    winget install --id astral-sh.uv --exact --source winget --accept-package-agreements --accept-source-agreements --silent --disable-interactivity 2>$null | Out-Null
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
}
$mlVenv = Join-Path $HOME ".venvs\ml"
$mlPython = Join-Path $mlVenv "Scripts\python.exe"
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Warn "uv not available — restart the terminal and re-run"
} else {
    Ok "$(uv --version)"
    uv python install 3.12 2>$null | Out-Null
    if (Test-Path $mlPython) {
        Log "Reusing existing venv: $mlVenv"
    } else {
        uv venv $mlVenv --python 3.12 2>$null | Out-Null
    }
    if (Test-Path $mlPython) { Ok "venv ready → activate with: ml" } else { Warn "Could not create $mlVenv" }

    $reqFile = Join-Path $ScriptDir "ml-requirements.txt"
    if (Test-Path $reqFile) {
        Log "Installing the shared ML stack (PyTorch CUDA, HF, research toolkit, tracking…) — this takes a while..."
        uv pip install --python $mlPython --upgrade --torch-backend auto -r $reqFile
        if ($LASTEXITCODE -eq 0) { Ok "Shared ML stack (ml-requirements.txt)" } else { Warn "Some ML packages failed — see the log" }
    } else {
        Warn "ml-requirements.txt not found next to this script"
    }
    # NVIDIA extras that have Windows builds (flash-attn and deepspeed are Linux-only → WSL)
    Log "Installing CUDA extras for Windows (bitsandbytes, triton-windows)..."
    uv pip install --python $mlPython --upgrade bitsandbytes triton-windows
    if ($LASTEXITCODE -eq 0) { Ok "bitsandbytes + Triton (triton-windows)" } else { Warn "CUDA extras failed — see the log" }

    & $mlPython -m ipykernel install --user --name ml --display-name "Python (ml)" 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Ok "Kernel 'Python (ml)' registered — pick it in VS Code / Jupyter" }

    $smokeTest = Join-Path $ScriptDir "ml-smoke-test.py"
    if (Test-Path $smokeTest) {
        Log "GPU + looped transformer smoke test (ml-smoke-test.py, shared with macOS / WSL):"
        $smokeOut = & $mlPython $smokeTest 2>&1
        $smokeRc = $LASTEXITCODE
        $smokeOut | Where-Object { $_ -notmatch '^SMOKE_TEST_DEVICE=' } | ForEach-Object { Write-Host $_ }
        $smokeDev = ($smokeOut | Select-String '^SMOKE_TEST_DEVICE=(.+)$' | ForEach-Object { $_.Matches[0].Groups[1].Value } | Select-Object -First 1)
        if ($smokeRc -eq 0 -and $smokeDev -eq "cuda") { Ok "Looped transformer trains on the NVIDIA GPU (CUDA)" }
        elseif ($smokeRc -eq 0) { Warn "Looped transformer trains, but on $smokeDev — PyTorch cannot see the GPU" }
        else { Warn "Looped transformer smoke test failed — see the log" }
    }
}
$ErrorActionPreference = 'Stop'

# ── WSL CUDA/AI Development ──────────────────────────────────────────────────
Section "WSL CUDA/AI Development"
$wslAvailable = [bool](Get-Command wsl -ErrorAction SilentlyContinue)
if (-not $wslAvailable) {
    Warn "WSL not available — skipping WSL AI setup"
} else {
    # Check if Ubuntu is installed (wsl --list outputs UTF-16 with null bytes)
    $env:WSL_UTF8 = '1'
    $wslOutput = wsl --list --quiet 2>$null
    $wslDistros = @($wslOutput | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
    $ubuntuDistro = $wslDistros | Where-Object { $_ -match 'Ubuntu' } | Select-Object -First 1
    $ubuntuInstalled = [bool]$ubuntuDistro
    if ($ubuntuInstalled) {
        Log "Found WSL distro: $ubuntuDistro"
    }
    if (-not $ubuntuInstalled) {
        Warn "Ubuntu not found in WSL — install with: wsl --install -d Ubuntu"
    } else {
        # Determine the WSL script path — prefer the Windows repo path converted via wslpath
        $windowsWslScript = Join-Path $ScriptDir "setup-ai-wsl.sh"
        if (-not (Test-Path $windowsWslScript)) {
            # ScriptDir might be temp (iex mode) or repo root — check both
            $repoWslScript = Join-Path (Split-Path $ScriptDir -Parent) "scripts\setup-ai-wsl.sh"
            if (Test-Path $repoWslScript) { $windowsWslScript = $repoWslScript }
        }

        if (Test-Path $windowsWslScript) {
            # Convert Windows path to WSL path
            $winPathForWsl = $windowsWslScript -replace '\\', '/'
            $wslScriptResolved = (wsl -d $ubuntuDistro -- wslpath -u "$winPathForWsl" 2>$null)
            if ($LASTEXITCODE -ne 0 -or -not $wslScriptResolved) {
                # Fallback: construct /mnt/c/... path manually
                $driveLetter = $windowsWslScript.Substring(0, 1).ToLower()
                $remainder = $windowsWslScript.Substring(2) -replace '\\', '/'
                $wslScriptResolved = "/mnt/$driveLetter$remainder"
            }
            $wslScriptResolved = $wslScriptResolved.Trim()
            Log "Running setup-ai-wsl.sh via WSL (path: $wslScriptResolved)..."
            # Use sed to strip any CRLF, pipe to bash --login to ensure PATH is set
            wsl -d $ubuntuDistro -- bash --login -c "sed 's/\r$//' '$wslScriptResolved' | bash --login"
            if ($LASTEXITCODE -eq 0) {
                Ok "WSL AI setup completed successfully"
            } else {
                Warn "WSL AI setup exited with code $LASTEXITCODE — check output above"
            }
        } else {
            Warn "setup-ai-wsl.sh not found"
            Warn "Clone the helpers repo inside WSL:"
            Warn "  wsl -d Ubuntu"
            Warn "  git clone https://github.com/vriveras/helpers ~/local/sources/helpers"
            Warn "  bash ~/local/sources/helpers/scripts/setup-ai-wsl.sh"
        }
    }
}

# ── Verification ─────────────────────────────────────────────────────────────
Section "Verification"
Write-Host ""
Log "System verification summary:"
Write-Host ""

# nvidia-smi
if (Get-Command nvidia-smi -ErrorAction SilentlyContinue) {
    $smiShort = nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader 2>$null
    if ($smiShort) {
        Ok "GPU: $($smiShort.Trim())"
    }
} else {
    Warn "nvidia-smi: not available"
}

# nvcc
if ($cudaPath) {
    $nvccExe = Join-Path $cudaPath "bin\nvcc.exe"
    if (Test-Path $nvccExe) {
        $nvccVer = & $nvccExe --version 2>$null | Select-String "release" | ForEach-Object { ($_ -split "release\s+")[1].TrimEnd(',') }
        Ok "nvcc: CUDA $nvccVer"
    }
} elseif (Get-Command nvcc -ErrorAction SilentlyContinue) {
    $nvccVer = nvcc --version 2>$null | Select-String "release" | ForEach-Object { ($_ -split "release\s+")[1].TrimEnd(',') }
    Ok "nvcc: CUDA $nvccVer"
} else {
    Warn "nvcc: not found in PATH"
}

# WSL CUDA check
if ($wslAvailable -and $ubuntuInstalled) {
    $wslNvidiaSmi = wsl -d $ubuntuDistro -- nvidia-smi --query-gpu=name --format=csv,noheader 2>$null
    if ($LASTEXITCODE -eq 0 -and $wslNvidiaSmi) {
        Ok "WSL CUDA: $($wslNvidiaSmi.Trim()) accessible"
    } else {
        Warn "WSL CUDA: not accessible (may need WSL restart)"
    }
}

# ── Done ─────────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host @"

  ╔══════════════════════════════════════════════════════╗
  ║                                                      ║
  ║          AI Environment Ready!                       ║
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
Write-Host "  1." -ForegroundColor DarkGray -NoNewline; Write-Host "  Restart your terminal to pick up PATH changes"
Write-Host "  2." -ForegroundColor DarkGray -NoNewline; Write-Host "  Activate the ML env: " -NoNewline; Write-Host "ml" -ForegroundColor Cyan -NoNewline; Write-Host "   (or pick the 'Python (ml)' kernel in VS Code)"
Write-Host "  3." -ForegroundColor DarkGray -NoNewline; Write-Host "  flash-attn / deepspeed: use WSL — " -NoNewline; Write-Host "curl -fsSL https://raw.githubusercontent.com/vriveras/helpers/main/scripts/setup-ai-wsl.sh | bash" -ForegroundColor Cyan
Write-Host ""
Write-Host "  Log file: $logFile" -ForegroundColor DarkGray
Write-Host "  Finished: $(Get-Date -Format 'HH:mm')" -ForegroundColor DarkGray
Write-Host ""

Stop-Transcript | Out-Null
