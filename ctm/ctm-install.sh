#!/usr/bin/env bash
# ===========================================================================
#  ctm-install.sh — CTM Interpreter installer
#  ---------------------------------------------------------------------------
#  Usage:
#    cd /tmp
#    wget https://raw.githubusercontent.com/ringsce/ctm/main/ctm-install.sh
#    chmod a+x ctm-install.sh
#    ./ctm-install.sh
#
#  What this script does:
#    1. Detects OS (Debian/Ubuntu, Fedora/RHEL, Arch, macOS)
#    2. Installs build dependencies (fpc, git, libssl-dev)
#    3. Clones the CTM interpreter source from Codeberg
#    4. Builds ctminterpreter with fpc
#    5. Installs the binary to /usr/local/bin
#    6. Runs `ctm pull` to fetch the plugins repository
#    7. Prints a summary
# ===========================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# Colour helpers
# ---------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${CYAN}[ctm]${RESET} $*"; }
success() { echo -e "${GREEN}[ctm]${RESET} $*"; }
warn()    { echo -e "${YELLOW}[ctm] WARNING:${RESET} $*"; }
die()     { echo -e "${RED}[ctm] ERROR:${RESET} $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Configuration — override with environment variables before running
# ---------------------------------------------------------------------------
CTM_REPO="${CTM_REPO:-https://codeberg.org/ringsce/ctm-interpreter.git}"
PLUGINS_REPO="${PLUGINS_REPO:-https://codeberg.org/ringsce/plugins.git}"
INSTALL_DIR="${INSTALL_DIR:-/usr/local/bin}"
BUILD_DIR="${BUILD_DIR:-/tmp/ctm-build-$$}"
CTM_BIN="ctminterpreter"

# ---------------------------------------------------------------------------
# Banner
# ---------------------------------------------------------------------------
banner() {
  echo ""
  echo -e "${BOLD}${CYAN}"
  echo "  ██████╗████████╗███╗   ███╗"
  echo " ██╔════╝╚══██╔══╝████╗ ████║"
  echo " ██║        ██║   ██╔████╔██║"
  echo " ██║        ██║   ██║╚██╔╝██║"
  echo " ╚██████╗   ██║   ██║ ╚═╝ ██║"
  echo "  ╚═════╝   ╚═╝   ╚═╝     ╚═╝"
  echo -e "${RESET}"
  echo -e "  ${BOLD}CTM Interpreter Installer${RESET}"
  echo    "  https://codeberg.org/ringsce"
  echo ""
}

# ---------------------------------------------------------------------------
# Privilege helper — use sudo only when not already root
# ---------------------------------------------------------------------------
ROOT_CMD=""
if [ "$(id -u)" -ne 0 ]; then
  if command -v sudo &>/dev/null; then
    ROOT_CMD="sudo"
    info "Non-root user detected — will use sudo for system operations."
  else
    die "This installer needs root privileges. Run as root or install sudo."
  fi
fi

# ---------------------------------------------------------------------------
# OS detection
# ---------------------------------------------------------------------------
detect_os() {
  if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID="${ID:-unknown}"
    OS_LIKE="${ID_LIKE:-}"
  elif [ "$(uname)" = "Darwin" ]; then
    OS_ID="darwin"
    OS_LIKE=""
  else
    OS_ID="unknown"
    OS_LIKE=""
  fi
  info "Detected OS: ${OS_ID} ${ID_LIKE:+(like: $ID_LIKE)}"
}

# ---------------------------------------------------------------------------
# Dependency installation
# ---------------------------------------------------------------------------
install_deps_debian() {
  info "Updating apt cache..."
  $ROOT_CMD apt-get update -qq
  info "Installing dependencies: fpc git libssl-dev wget..."
  $ROOT_CMD apt-get install -y fpc git libssl-dev wget curl
}

install_deps_fedora() {
  info "Installing dependencies via dnf..."
  $ROOT_CMD dnf install -y fpc git openssl-devel wget curl
}

install_deps_arch() {
  info "Installing dependencies via pacman..."
  $ROOT_CMD pacman -Sy --noconfirm fpc git openssl wget curl
}

install_deps_macos() {
  if ! command -v brew &>/dev/null; then
    die "Homebrew not found. Install it from https://brew.sh then re-run."
  fi
  info "Installing dependencies via Homebrew..."
  brew install fpc git openssl wget curl || true
}

install_deps() {
  case "${OS_ID}" in
    debian|ubuntu|linuxmint|pop|elementary|kali)
      install_deps_debian ;;
    fedora|rhel|centos|rocky|almalinux)
      install_deps_fedora ;;
    arch|manjaro|endeavouros)
      install_deps_arch ;;
    darwin)
      install_deps_macos ;;
    *)
      # Fall back to ID_LIKE
      case "${OS_LIKE}" in
        *debian*) install_deps_debian ;;
        *fedora*|*rhel*) install_deps_fedora ;;
        *arch*)   install_deps_arch ;;
        *)
          warn "Unknown OS '${OS_ID}'. Attempting to continue without auto-installing deps."
          warn "Please ensure fpc, git, and libssl-dev are installed manually."
          ;;
      esac
      ;;
  esac
}

# ---------------------------------------------------------------------------
# Verify required tools are present
# ---------------------------------------------------------------------------
check_tools() {
  local missing=()
  for tool in fpc git; do
    if ! command -v "$tool" &>/dev/null; then
      missing+=("$tool")
    fi
  done
  if [ ${#missing[@]} -gt 0 ]; then
    die "Missing required tools after install attempt: ${missing[*]}"
  fi
  info "fpc $(fpc -iW 2>/dev/null | head -1)  — OK"
  info "git $(git --version)  — OK"
}

# ---------------------------------------------------------------------------
# Clone source
# ---------------------------------------------------------------------------
clone_source() {
  info "Cloning CTM interpreter from: ${CTM_REPO}"
  if [ -d "${BUILD_DIR}" ]; then
    rm -rf "${BUILD_DIR}"
  fi
  git clone --depth=1 "${CTM_REPO}" "${BUILD_DIR}" \
    || die "Failed to clone repository. Check your internet connection."
  info "Source cloned to: ${BUILD_DIR}"
}

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
build() {
  info "Building CTM interpreter..."
  cd "${BUILD_DIR}"

  # Prefer a Makefile if the repo ships one
  if [ -f Makefile ]; then
    make -j"$(nproc 2>/dev/null || sysctl -n hw.logicalcpu 2>/dev/null || echo 1)" \
      || die "make failed — check compiler errors above."
  elif [ -f "${CTM_BIN}.lpr" ]; then
    fpc -O2 -g -gl -Fu. -o"${CTM_BIN}" "${CTM_BIN}.lpr" \
      || die "fpc build failed — check compiler errors above."
  else
    die "Cannot find Makefile or ${CTM_BIN}.lpr in the cloned repository."
  fi

  if [ ! -x "${CTM_BIN}" ]; then
    die "Build completed but binary '${CTM_BIN}' not found."
  fi
  success "Build successful: ${BUILD_DIR}/${CTM_BIN}"
}

# ---------------------------------------------------------------------------
# Install binary
# ---------------------------------------------------------------------------
install_binary() {
  info "Installing ${CTM_BIN} to ${INSTALL_DIR}..."
  $ROOT_CMD install -m 0755 "${BUILD_DIR}/${CTM_BIN}" "${INSTALL_DIR}/${CTM_BIN}"
  success "Installed: ${INSTALL_DIR}/${CTM_BIN}"

  # Convenience symlink: ctm → ctminterpreter
  if [ ! -e "${INSTALL_DIR}/ctm" ]; then
    $ROOT_CMD ln -s "${INSTALL_DIR}/${CTM_BIN}" "${INSTALL_DIR}/ctm"
    info "Symlink created: ${INSTALL_DIR}/ctm → ${CTM_BIN}"
  fi
}

# ---------------------------------------------------------------------------
# Pull plugins from Codeberg
# ---------------------------------------------------------------------------
pull_plugins() {
  local plugin_dir="${HOME}/.ctm/plugins"
  info "Setting up plugin directory: ${plugin_dir}"
  mkdir -p "${plugin_dir}"

  if [ -d "${plugin_dir}/.git" ]; then
    info "Updating existing plugins..."
    git -C "${plugin_dir}" pull --rebase \
      || warn "Plugin update failed — continuing without latest plugins."
  else
    info "Cloning plugins from: ${PLUGINS_REPO}"
    git clone --depth=1 "${PLUGINS_REPO}" "${plugin_dir}" \
      || warn "Plugin clone failed — you can run 'ctm pull' later."
  fi
  success "Plugins ready at: ${plugin_dir}"
}

# ---------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------
cleanup() {
  if [ -d "${BUILD_DIR}" ]; then
    info "Cleaning up build directory..."
    rm -rf "${BUILD_DIR}"
  fi
}

# ---------------------------------------------------------------------------
# Verify the installed binary works
# ---------------------------------------------------------------------------
verify() {
  info "Verifying installation..."
  if "${INSTALL_DIR}/${CTM_BIN}" --plugins &>/dev/null; then
    success "ctminterpreter is working correctly."
  else
    warn "Verification run returned non-zero — check manually with: ctm --plugins"
  fi
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
summary() {
  echo ""
  echo -e "${GREEN}${BOLD}╔══════════════════════════════════════════╗${RESET}"
  echo -e "${GREEN}${BOLD}║   CTM Interpreter installed successfully  ║${RESET}"
  echo -e "${GREEN}${BOLD}╚══════════════════════════════════════════╝${RESET}"
  echo ""
  echo -e "  Binary  : ${BOLD}${INSTALL_DIR}/ctminterpreter${RESET}"
  echo -e "  Alias   : ${BOLD}${INSTALL_DIR}/ctm${RESET}"
  echo -e "  Plugins : ${BOLD}${HOME}/.ctm/plugins${RESET}"
  echo ""
  echo -e "  ${BOLD}Quick start:${RESET}"
  echo -e "    ctm --plugins            # list DSL plugins"
  echo -e "    ctm pull                 # update plugins from Codeberg"
  echo -e "    ctm myscript.ctm         # run a CTM script"
  echo ""
  echo -e "  ${BOLD}Example script (hello.ctm):${RESET}"
  echo -e "    let x = 42"
  echo -e "    print x"
  echo -e "    math.sqrt 144 r"
  echo -e "    print r"
  echo ""
}

# ---------------------------------------------------------------------------
# Trap for unexpected exits
# ---------------------------------------------------------------------------
trap 'echo -e "\n${RED}[ctm] Installation interrupted.${RESET}"; cleanup; exit 1' INT TERM

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
main() {
  banner
  detect_os
  install_deps
  check_tools
  clone_source
  build
  install_binary
  pull_plugins
  cleanup
  verify
  summary
}

main "$@"
