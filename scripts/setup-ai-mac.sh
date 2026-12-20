#!/bin/bash
# macOS AI/ML Development Environment Setup Script (Apple Silicon · Metal/MPS · MLX)
# Run on its own, or let setup-mac.sh call it at the end.
set -euo pipefail

# Homebrew may not be on PATH yet when this runs in a fresh, non-login shell.
for p in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    [ -x "$p" ] && eval "$("$p" shellenv)" && break
done
export PATH="$HOME/.local/bin:$PATH"

# ── Config ────────────────────────────────────────────────────────────────────
PYTHON_VERSION="${PYTHON_VERSION:-3.12}"     # best-supported version across ML libs
ML_VENV="${ML_VENV:-$HOME/.venvs/ml}"
RAW_BASE="https://raw.githubusercontent.com/vriveras/helpers/main/scripts"

# Shared files (ml-requirements.txt, ml-smoke-test.py) live next to this script;
# when piped from curl there is no checkout, so fetch them from the repo.
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
shared_file() {
    if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/$1" ]; then
        echo "$SCRIPT_DIR/$1"
    else
        local tmp="${TMPDIR:-/tmp}/helpers-$1"
        curl -fsSL "$RAW_BASE/$1" -o "$tmp" && echo "$tmp"
    fi
}

# ── Log File ──────────────────────────────────────────────────────────────────
LOG_DIR="$HOME/local/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/setup-ai-mac_$(date '+%Y%m%d_%H%M%S').log"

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
if [ -z "${SETUP_NO_BANNER:-}" ]; then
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
echo -e "  ${DIM}Setting up AI/ML Development Environment${NC}"
echo -e "  ${DIM}macOS · Metal/MPS · MLX · $(date '+%A, %B %d %Y  %H:%M')${NC}"
echo ""
fi

# ── Hardware ──────────────────────────────────────────────────────────────────
section "Hardware"
ARCH="$(uname -m)"
CHIP="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo unknown)"
MEM_GB=$(( $(sysctl -n hw.memsize) / 1073741824 ))
GPU_CORES="$(system_profiler SPDisplaysDataType 2>/dev/null | awk -F': ' '/Total Number of Cores/{print $2; exit}')"
log "Chip:   ${CHIP}"
log "Memory: ${MEM_GB} GB unified"
[ -n "$GPU_CORES" ] && log "GPU:    ${GPU_CORES} cores"
if [ "$ARCH" = "arm64" ]; then
    ok "Apple Silicon — PyTorch MPS + MLX available (${MEM_GB} GB unified memory)"
else
    warn "Intel Mac — no Metal training backend or MLX; PyTorch will run on CPU"
fi

# ── uv + Python ───────────────────────────────────────────────────────────────
section "Python ${PYTHON_VERSION} (uv)"
if ! command -v uv &>/dev/null; then
    if command -v brew &>/dev/null; then
        log "Installing uv via Homebrew..."
        brew install uv
    else
        die "uv not found and Homebrew missing — run setup-mac.sh first"
    fi
fi
ok "$(uv --version)"

log "Installing Python ${PYTHON_VERSION}..."
uv python install "$PYTHON_VERSION"
ok "Python ${PYTHON_VERSION} available via uv"

log "Installing global Python CLIs (ruff, jupyterlab, hf)..."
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
# Same package list on every platform (scripts/ml-requirements.txt). --torch-backend auto
# picks the standard PyTorch build here, whose Metal (MPS) backend drives the Apple GPU.
pip_install "Shared ML stack (ml-requirements.txt: PyTorch, HF, research toolkit, tracking…)" \
    --torch-backend auto -r "$(shared_file ml-requirements.txt)"
if [ "$ARCH" = "arm64" ]; then
    # MLX: Apple's array framework; mlx-lm does LoRA/QLoRA fine-tuning on-device.
    pip_install "MLX (Apple Silicon training & LoRA fine-tuning)" mlx mlx-lm coremltools
fi

# ── Jupyter kernel ────────────────────────────────────────────────────────────
section "Jupyter Kernel"
if "$ML_VENV/bin/python" -m ipykernel install --user --name ml --display-name "Python (ml)" >/dev/null 2>&1; then
    ok "Kernel 'Python (ml)' registered — pick it in VS Code / Jupyter"
else
    warn "Could not register Jupyter kernel"
fi

# ── Shell config (.zshrc) ─────────────────────────────────────────────────────
section "Shell Configuration"
ZSHRC="$HOME/.zshrc"
touch "$ZSHRC"
MARKER_BEGIN="# >>> ai-setup >>>"
MARKER_END="# <<< ai-setup <<<"
sed -i '' "/^${MARKER_BEGIN}\$/,/^${MARKER_END}\$/d" "$ZSHRC"
cat >> "$ZSHRC" <<ZSHRC_AI
${MARKER_BEGIN}
# Run ops that MPS lacks on the CPU instead of raising an error
export PYTORCH_ENABLE_MPS_FALLBACK=1
export HF_HOME="\$HOME/.cache/huggingface"
alias ml='source ${ML_VENV}/bin/activate'
${MARKER_END}
ZSHRC_AI
ok "~/.zshrc → PYTORCH_ENABLE_MPS_FALLBACK, HF_HOME, 'ml' alias"

# ── Verification ──────────────────────────────────────────────────────────────
section "Verification"
log "GPU + looped transformer smoke test (scripts/ml-smoke-test.py, shared with WSL/Windows):"
SMOKE_OUT="$("$ML_VENV/bin/python" "$(shared_file ml-smoke-test.py)" 2>&1)" && SMOKE_RC=0 || SMOKE_RC=$?
echo "$SMOKE_OUT" | grep -v '^SMOKE_TEST_DEVICE='
SMOKE_DEV="$(echo "$SMOKE_OUT" | sed -n 's/^SMOKE_TEST_DEVICE=//p')"
if [ "$SMOKE_RC" -eq 0 ] && [ "$SMOKE_DEV" = "mps" ]; then
    ok "Looped transformer trains on the Apple GPU (MPS)"
elif [ "$SMOKE_RC" -eq 0 ]; then
    warn "Looped transformer trains, but on ${SMOKE_DEV:-cpu} — no Apple GPU found"
else
    warn "Looped transformer smoke test failed — see log"
fi

if [ "$ARCH" = "arm64" ]; then
    log "MLX check:"
    if "$ML_VENV/bin/python" -c "import mlx.core as mx; print(f'  MLX {mx.__version__} · default device: {mx.default_device()}')"; then
        ok "MLX verified"
    else
        warn "MLX import failed"
    fi
fi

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
echo -e "  ${DIM}1.${NC}  exec zsh && ml"
echo -e "  ${DIM}2.${NC}  hf auth login      ${DIM}(Hugging Face — gated models like Llama)${NC}"
echo -e "  ${DIM}3.${NC}  wandb login        ${DIM}(experiment tracking, optional)${NC}"
echo -e "  ${DIM}4.${NC}  mlx_lm.lora --help ${DIM}(LoRA fine-tuning on Apple Silicon)${NC}"
echo ""
echo -e "  ${DIM}Log file: ${LOG_FILE}${NC}"
echo -e "  ${DIM}Finished: $(date '+%H:%M')${NC}"
echo ""
