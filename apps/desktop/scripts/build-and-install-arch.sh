#!/usr/bin/env bash
set -euo pipefail

# Build and install Voquill on Arch Linux directly
# This avoids makepkg's temporary directory which causes whisper-rs-sys binding issues

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Go up one level: scripts -> apps/desktop
DESKTOP_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
# Go up two more levels: apps/desktop -> apps -> root
REPO_ROOT="$(cd "${DESKTOP_DIR}/../.." && pwd)"
SETUP_SCRIPT="${DESKTOP_DIR}/scripts/setup-linux.sh"

if [[ "${VOQUILL_DEBUG_SETUP:-}" == "1" ]]; then
  set -x
fi

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

echo "[INFO] Voquill Arch Linux Build & Install"
echo "[INFO] ======================================"

# Check prerequisites
echo "[INFO] Checking prerequisites..."

if ! command_exists pacman; then
  echo "[ERROR] This script is designed for Arch Linux systems with pacman" >&2
  exit 1
fi

if ! command_exists node; then
  echo "[ERROR] Node.js not found. Install with: sudo pacman -S nodejs npm" >&2
  exit 1
fi

if ! command_exists cargo; then
  echo "[ERROR] Rust toolchain not found. Install with: rustup-init" >&2
  exit 1
fi

# Verify setup script exists
if [[ ! -f "${SETUP_SCRIPT}" ]]; then
  echo "[ERROR] Setup script not found at: ${SETUP_SCRIPT}" >&2
  exit 1
fi

# Install system dependencies
echo "[INFO] Installing system dependencies..."
bash "${SETUP_SCRIPT}"

# Navigate to repo root
cd "${REPO_ROOT}"

# Install pnpm if not present
if ! command_exists pnpm; then
  echo "[INFO] Installing pnpm..."
  npm install -g pnpm
fi

# Clean cargo cache to prevent binding mismatches
echo "[INFO] Cleaning cargo cache..."
rm -rf target || true
cargo clean || true

# Install dependencies
echo "[INFO] Installing project dependencies..."
pnpm install --frozen-lockfile

# Build the project
echo "[INFO] Building Voquill frontend..."
pnpm run build --filter desktop

# Build Tauri app
echo "[INFO] Building Tauri application..."
cd "${DESKTOP_DIR}"

# Set cargo environment for reliable builds
export CARGO_BUILD_JOBS=1
export RUSTFLAGS="-C target-cpu=generic"
export CARGO_NET_RETRY=3

# Build without bundling (we'll install manually for Arch)
pnpm tauri build --no-bundle

# Find the built binary
BINARY_FILE=$(find src-tauri/target/release -maxdepth 1 -name "Voquill" -type f | head -1)

if [[ -z "${BINARY_FILE}" ]]; then
  echo "[ERROR] No Voquill binary found after build" >&2
  exit 1
fi

echo "[INFO] Found built binary: ${BINARY_FILE}"
echo "[INFO] Installing binary to /usr/local/bin/voquill..."

# Install binary directly
sudo install -Dm755 "${BINARY_FILE}" /usr/local/bin/voquill

echo "[OK] Voquill installed successfully!"
echo "[INFO] You can now run: voquill"
