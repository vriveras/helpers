#!/bin/bash
# WSL AI/CUDA Development Environment Setup Script
set -euo pipefail

# Everything runs inside main() so bash reads the whole file before executing:
# with `curl | bash` (or the sed | bash from setup-ai-devtools.ps1), a command
# reading stdin could otherwise eat the rest of the script.
main() {

# ── Config ────────────────────────────────────────────────────────────────────
PYTHON_VERSION="${PYTHON_VERSION:-3.12}"     # same as macOS / Windows
ML_VENV="${ML_VENV:-$HOME/.venvs/ml}"
RAW_BASE="https://raw.githubusercontent.com/vriveras/helpers/main/scripts"
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
shared_file() {   # ml-requirements.txt / ml-smoke-test.py: local copy, else fetch from the repo
    if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/$1" ]; then
        echo "$SCRIPT_DIR/$1"
    else
        local tmp="${TMPDIR:-/tmp}/helpers-$1"
        curl -fsSL "$RAW_BASE/$1" -o "$tmp" && echo "$tmp"
    fi
}

# Ensure common system paths are available (WSL non-login shell may have minimal PATH)
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH"

# ── Log File ──────────────────────────────────────────────────────────────────
LOG_DIR="$HOME/local/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/setup-ai-wsl_$(date '+%Y%m%d_%H%M%S').log"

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
echo "                 █████╗ ██╗    ██████╗ ███████╗██╗   ██╗"
echo "                ██╔══██╗██║    ██╔══██╗██╔════╝██║   ██║"
echo "                ███████║██║    ██║  ██║█████╗  ██║   ██║"
echo "                ██╔══██║██║    ██║  ██║██╔══╝  ╚██╗ ██╔╝"
echo "                ██║  ██║██║    ██████╔╝███████╗ ╚████╔╝ "
echo "                ╚═╝  ╚═╝╚═╝    ╚═════╝ ╚══════╝  ╚═══╝  "
echo -e "${NC}"
echo -e "  ${DIM}Setting up CUDA/AI Development Environment (shared stack with macOS / Windows)${NC}"
echo -e "  ${DIM}WSL · Ubuntu · $(date '+%A, %B %d %Y  %H:%M')${NC}"
echo ""

# ── Sudo Check ────────────────────────────────────────────────────────────────
# Non-interactive sessions (e.g. invoked from Windows/PowerShell) cannot prompt
# for a password; detect this early so sudo-requiring steps degrade gracefully.
if sudo -n true 2>/dev/null; then
    CAN_SUDO=true
else
    CAN_SUDO=false
    warn "sudo requires a password — package installation steps will be skipped"
    warn "Run interactively or configure passwordless sudo for full setup"
fi

# ── NVIDIA GPU Detection (WSL) ────────────────────────────────────────────────
section "NVIDIA GPU Detection (WSL)"
if ! command -v nvidia-smi &>/dev/null; then
    die "nvidia-smi not found — install the NVIDIA driver on Windows first (GPU passthrough requires the Windows host driver)"
fi

log "Detecting GPU via nvidia-smi..."
GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader,nounits 2>/dev/null | head -1 | xargs)
DRIVER_VERSION=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader,nounits 2>/dev/null | head -1 | xargs)
SUPPORTED_CUDA=$(nvidia-smi 2>/dev/null | sed -n 's/.*CUDA Version: \([0-9.]*\).*/\1/p' | head -1)
SUPPORTED_CUDA="${SUPPORTED_CUDA:-unknown}"

log "GPU: ${GPU_NAME}"
log "Driver: ${DRIVER_VERSION}"
log "Max CUDA supported: ${SUPPORTED_CUDA}"
ok "GPU detected: ${GPU_NAME} (driver ${DRIVER_VERSION}, CUDA ${SUPPORTED_CUDA})"

# ── CUDA Toolkit ──────────────────────────────────────────────────────────────
section "CUDA Toolkit"

# Source CUDA env if already installed
if [ -d "/usr/local/cuda" ]; then
    export CUDA_HOME=/usr/local/cuda
    export PATH=$CUDA_HOME/bin:$PATH
    export LD_LIBRARY_PATH=${CUDA_HOME}/lib64:${LD_LIBRARY_PATH:-}
fi

if command -v nvcc &>/dev/null; then
    NVCC_VER=$(nvcc --version | sed -n 's/.*release \([0-9.]*\).*/\1/p')
    ok "CUDA Toolkit already installed: nvcc ${NVCC_VER}"
else
    log "Installing CUDA Toolkit from NVIDIA repository..."

    # Detect Ubuntu version and map to nearest NVIDIA-supported repo
    UBUNTU_VER_RAW=$(lsb_release -rs)
    UBUNTU_VER=$(echo "$UBUNTU_VER_RAW" | tr -d '.')
    ARCH="x86_64"

    # NVIDIA CUDA repos exist for specific Ubuntu versions.
    # Map to the nearest supported version if the exact one isn't available.
    SUPPORTED_DISTROS="2404 2204 2004"
    DISTRO=""
    for supported in $SUPPORTED_DISTROS; do
        if [ "$UBUNTU_VER" = "$supported" ]; then
            DISTRO="ubuntu${supported}"
            break
        fi
    done
    # If no exact match, use the highest supported version that's <= current
    if [ -z "$DISTRO" ]; then
        for supported in $SUPPORTED_DISTROS; do
            if [ "$UBUNTU_VER" -ge "$supported" ] 2>/dev/null; then
                DISTRO="ubuntu${supported}"
                log "Ubuntu ${UBUNTU_VER_RAW} not in NVIDIA repos — using ${DISTRO} (nearest compatible)"
                break
            fi
        done
    fi
    # Final fallback
    if [ -z "$DISTRO" ]; then
        DISTRO="ubuntu2404"
        warn "Could not determine NVIDIA repo — falling back to ${DISTRO}"
    fi

    log "Using NVIDIA repo: ${DISTRO} (${ARCH})"

    # Add NVIDIA package repository
    KEYRING_URL="https://developer.download.nvidia.com/compute/cuda/repos/${DISTRO}/${ARCH}/cuda-keyring_1.1-1_all.deb"
    if ! wget -q "$KEYRING_URL" -O /tmp/cuda-keyring.deb; then
        warn "Failed to download CUDA keyring from ${KEYRING_URL}"
        warn "Install CUDA toolkit manually: https://developer.nvidia.com/cuda-downloads"
    elif ! $CAN_SUDO; then
        warn "CUDA keyring downloaded but sudo unavailable — skipping CUDA toolkit install"
        rm -f /tmp/cuda-keyring.deb
    else
        sudo -n dpkg -i /tmp/cuda-keyring.deb
        rm -f /tmp/cuda-keyring.deb
        sudo -n apt-get update -y -q

        # Install CUDA toolkit (use meta-package that matches the driver's supported version)
        log "Installing cuda-toolkit (this may take a while)..."
        sudo -n apt-get install -y -q cuda-toolkit 2>/dev/null || {
            warn "cuda-toolkit install failed — try manually: sudo apt-get install cuda-toolkit"
        }

        export CUDA_HOME=/usr/local/cuda
        export PATH=$CUDA_HOME/bin:$PATH
        export LD_LIBRARY_PATH=${CUDA_HOME}/lib64:${LD_LIBRARY_PATH:-}

        if command -v nvcc &>/dev/null; then
            NVCC_VER=$(nvcc --version | sed -n 's/.*release \([0-9.]*\).*/\1/p')
            ok "CUDA Toolkit installed: nvcc ${NVCC_VER}"
        else
            warn "CUDA Toolkit installed but nvcc not found — may need to restart shell"
        fi
    fi
fi

# Verify nvcc
log "Verifying nvcc..."
if command -v nvcc &>/dev/null; then
    nvcc --version | tail -1
    ok "nvcc verified"
else
    warn "nvcc not found — CUDA toolkit may not be installed"
fi


# ── cuDNN ─────────────────────────────────────────────────────────────────────
section "cuDNN"
# PyTorch wheels bundle their own cuDNN; the system copy is for building CUDA code.
CUDA_MAJOR="$(nvcc --version 2>/dev/null | sed -n 's/.*release \([0-9]*\)\..*/\1/p')"
CUDA_MAJOR="${CUDA_MAJOR:-12}"
if dpkg -s "libcudnn9-cuda-${CUDA_MAJOR}" &>/dev/null; then
    ok "cuDNN 9 for CUDA ${CUDA_MAJOR} already installed"
elif ! $CAN_SUDO; then
    warn "cuDNN not installed and sudo unavailable — skipping (PyTorch bundles its own)"
elif sudo -n apt-get install -y -q "libcudnn9-cuda-${CUDA_MAJOR}" "libcudnn9-dev-cuda-${CUDA_MAJOR}"; then
    ok "cuDNN 9 for CUDA ${CUDA_MAJOR} installed"
else
    warn "cuDNN apt install failed — PyTorch bundles cuDNN, so this only matters for custom CUDA builds"
fi

# ── Build Dependencies ────────────────────────────────────────────────────────
section "Build Dependencies"
if $CAN_SUDO; then
    log "Installing build packages (for flash-attn / custom CUDA kernels)..."
    sudo -n apt-get install -y -q build-essential cmake ninja-build git python3-dev \
        libffi-dev libssl-dev zlib1g-dev ffmpeg
    ok "Build dependencies installed"
else
    warn "sudo unavailable — skipping build dependency installation"
fi

# ── uv + Python ───────────────────────────────────────────────────────────────
section "Python ${PYTHON_VERSION} (uv)"
export PATH="$HOME/.local/bin:$PATH"
if ! command -v uv &>/dev/null; then
    log "Installing uv..."
    curl -LsSf https://astral.sh/uv/install.sh | sh -s -- --no-modify-path
fi
command -v uv &>/dev/null || die "uv install failed — see https://docs.astral.sh/uv/"
ok "$(uv --version)"
uv python install "$PYTHON_VERSION"
ok "Python ${PYTHON_VERSION} available via uv"
for tool in ruff jupyterlab huggingface_hub; do
    uv tool install --quiet "$tool" 2>/dev/null || uv tool upgrade --quiet "$tool" 2>/dev/null || true
done
ok "ruff, jupyter-lab, hf on PATH (~/.local/bin)"

# ── ML virtualenv ─────────────────────────────────────────────────────────────
section "ML Environment"
if [ -x "$ML_VENV/bin/python" ]; then
    log "Reusing existing venv: ${ML_VENV}"
else
    log "Creating venv: ${ML_VENV}"
    uv venv "$ML_VENV" --python "$PYTHON_VERSION"
fi
ok "venv ready → activate with: ml"

pip_install() {
    local label="$1"; shift
    log "Installing ${label}..."
    if uv pip install --python "$ML_VENV/bin/python" --upgrade --quiet "$@"; then
        ok "${label}"
    else
        warn "${label} — some packages failed, see log"
    fi
}

section "PyTorch + AI Libraries"
# Same package list as macOS and Windows. --torch-backend auto reads the NVIDIA
# driver and installs the matching CUDA build of PyTorch (and Triton with it).
pip_install "Shared ML stack (ml-requirements.txt: PyTorch CUDA, HF, research toolkit, tracking…)" \
    --torch-backend auto -r "$(shared_file ml-requirements.txt)"
# NVIDIA-only extras: quantization, fused kernels, multi-GPU training
pip_install "CUDA extras (bitsandbytes, liger-kernel, deepspeed)" bitsandbytes liger-kernel deepspeed
log "Installing flash-attention (prebuilt wheel or a long compile — may fail on new CUDA)..."
if uv pip install --python "$ML_VENV/bin/python" --quiet --no-build-isolation flash-attn; then
    ok "flash-attention installed"
else
    warn "flash-attention not installed — PyTorch's built-in SDPA attention works without it"
fi

# ── Jupyter kernel ────────────────────────────────────────────────────────────
section "Jupyter Kernel"
if "$ML_VENV/bin/python" -m ipykernel install --user --name ml --display-name "Python (ml)" >/dev/null 2>&1; then
    ok "Kernel 'Python (ml)' registered — pick it in VS Code / Jupyter"
else
    warn "Could not register Jupyter kernel"
fi

# ── Shell config (.bashrc) ────────────────────────────────────────────────────
section "Shell Configuration"
BASHRC="$HOME/.bashrc"
touch "$BASHRC"
MARKER_BEGIN="# >>> ai-setup >>>"
MARKER_END="# <<< ai-setup <<<"
# Replace the managed block on every run so updates reach existing machines
sed -i "/^${MARKER_BEGIN}\$/,/^${MARKER_END}\$/d" "$BASHRC"
cat >> "$BASHRC" <<BASHRC_AI
${MARKER_BEGIN}
# CUDA Toolkit
export CUDA_HOME=/usr/local/cuda
export PATH="\$CUDA_HOME/bin:\$PATH"
export LD_LIBRARY_PATH="\$CUDA_HOME/lib64:\${LD_LIBRARY_PATH:-}"
export HF_HOME="\$HOME/.cache/huggingface"
alias ml='source ${ML_VENV}/bin/activate'
${MARKER_END}
BASHRC_AI
ok "~/.bashrc → CUDA paths, HF_HOME, 'ml' alias"

# ── Verification ──────────────────────────────────────────────────────────────
section "Verification"
log "nvidia-smi:"
nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader || true
log "GPU + looped transformer smoke test (scripts/ml-smoke-test.py, shared with Mac/Windows):"
SMOKE_OUT="$("$ML_VENV/bin/python" "$(shared_file ml-smoke-test.py)" 2>&1)" && SMOKE_RC=0 || SMOKE_RC=$?
echo "$SMOKE_OUT" | grep -v '^SMOKE_TEST_DEVICE='
SMOKE_DEV="$(echo "$SMOKE_OUT" | sed -n 's/^SMOKE_TEST_DEVICE=//p')"
if [ "$SMOKE_RC" -eq 0 ] && [ "$SMOKE_DEV" = "cuda" ]; then
    ok "Looped transformer trains on the NVIDIA GPU (CUDA)"
elif [ "$SMOKE_RC" -eq 0 ]; then
    warn "Looped transformer trains, but on ${SMOKE_DEV:-cpu} — PyTorch cannot see the GPU"
else
    warn "Looped transformer smoke test failed — see log"
fi
for mod in triton bitsandbytes flash_attn; do
    if "$ML_VENV/bin/python" -c "import ${mod}" &>/dev/null; then
        ok "${mod} imports"
    else
        warn "${mod} not importable"
    fi
done

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}"
echo "  ╔══════════════════════════════════════════════════════╗"
echo "  ║                                                      ║"
echo "  ║           AI Environment Ready! 🚀                   ║"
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
echo -e "  ${DIM}1.${NC}  source ~/.bashrc && ml"
echo -e "  ${DIM}2.${NC}  hf auth login      ${DIM}(Hugging Face — gated models like Llama)${NC}"
echo -e "  ${DIM}3.${NC}  wandb login        ${DIM}(experiment tracking, optional)${NC}"
echo ""
echo -e "  ${DIM}Log file: ${LOG_FILE}${NC}"
echo -e "  ${DIM}Finished: $(date '+%H:%M')${NC}"
echo ""
}

main "$@"
