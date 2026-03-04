#!/bin/bash
# ============================================================
#  Fedora Post-Install Setup Script
#  - Adds RPM Fusion (free + non-free)
#  - Installs Steam, Discord, cabextract, Zen Browser
#  - Installs gaming codecs + AMD acceleration
#  - Installs GameMode
#  - Installs CachyOS kernel and sets it as default
# ============================================================

# ── Log file setup ───────────────────────────────────────────
LOG_FILE="$HOME/setup-log.txt"
exec > >(tee -a "$LOG_FILE") 2>&1
echo "======================================================"
echo "  Setup started: $(date)"
echo "======================================================"

# ── Colors ───────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# ── Summary tracking ─────────────────────────────────────────
SUMMARY_SUCCESS=()
SUMMARY_SKIPPED=()
SUMMARY_FAILED=()

log()  { echo -e "${GREEN}[✔]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
info() { echo -e "${BLUE}[→]${NC} $1"; }
err()  { echo -e "${RED}[✘]${NC} $1"; }

# ── Helper: run a step with error catching ───────────────────
# Usage: run_step "Label" "check_command" "install_command"
# check_command: returns 0 if already installed (skip)
run_step() {
    local label="$1"
    local check="$2"
    local install="$3"

    info "Processing: $label"

    if eval "$check" &>/dev/null; then
        warn "$label already present, skipping."
        SUMMARY_SKIPPED+=("$label")
        return 0
    fi

    if eval "$install"; then
        log "$label — done."
        SUMMARY_SUCCESS+=("$label")
    else
        err "$label — FAILED. Check $LOG_FILE for details."
        SUMMARY_FAILED+=("$label")
    fi
}

# ── Sanity checks ────────────────────────────────────────────
if [ "$EUID" -eq 0 ]; then
    err "Do not run this script as root. It will use sudo when needed."
    exit 1
fi

if ! command -v dnf &>/dev/null; then
    err "This script is for Fedora/DNF-based systems only."
    exit 1
fi

echo ""
echo "======================================================"
echo "        Fedora Post-Install Setup Script"
echo "  Log file: $LOG_FILE"
echo "======================================================"
echo ""

# ── Step 1: System update ────────────────────────────────────
info "Updating system packages..."
if sudo dnf update -y; then
    SUMMARY_SUCCESS+=("System update")
else
    err "System update failed — continuing anyway."
    SUMMARY_FAILED+=("System update")
fi

# ── Step 2: RPM Fusion ───────────────────────────────────────
FEDORA_VERSION=$(rpm -E %fedora)

run_step \
    "RPM Fusion Free" \
    "dnf repolist | grep -q rpmfusion-free" \
    "sudo dnf install -y https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm"

run_step \
    "RPM Fusion Non-Free" \
    "dnf repolist | grep -q rpmfusion-nonfree" \
    "sudo dnf install -y https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VERSION}.noarch.rpm"

# ── Step 3: Apps ─────────────────────────────────────────────
run_step \
    "Steam" \
    "rpm -q steam" \
    "sudo dnf install -y steam"

run_step \
    "Discord" \
    "rpm -q discord" \
    "sudo dnf install -y discord"

run_step \
    "cabextract" \
    "rpm -q cabextract" \
    "sudo dnf install -y cabextract"

# Zen Browser (Flatpak — needs special handling)
info "Processing: Zen Browser"
if flatpak list | grep -q "app.zen_browser.zen"; then
    warn "Zen Browser already installed, skipping."
    SUMMARY_SKIPPED+=("Zen Browser")
else
    if ! flatpak remotes | grep -q "flathub"; then
        info "Adding Flathub remote..."
        flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    fi
    if flatpak install -y flathub app.zen_browser.zen; then
        log "Zen Browser — done."
        SUMMARY_SUCCESS+=("Zen Browser")
    else
        err "Zen Browser — FAILED."
        SUMMARY_FAILED+=("Zen Browser")
    fi
fi

# ── Step 4: Codecs & Multimedia ──────────────────────────────
run_step \
    "FFmpeg" \
    "rpm -q ffmpeg" \
    "sudo dnf install -y ffmpeg ffmpeg-libs"

info "Processing: GStreamer plugins"
if sudo dnf install -y \
    gstreamer1-plugins-base \
    gstreamer1-plugins-good \
    gstreamer1-plugins-bad-free \
    gstreamer1-plugins-bad-freeworld \
    gstreamer1-plugins-ugly \
    gstreamer1-plugin-openh264 \
    gstreamer1-libav; then
    log "GStreamer plugins — done."
    SUMMARY_SUCCESS+=("GStreamer plugins")
else
    err "GStreamer plugins — FAILED."
    SUMMARY_FAILED+=("GStreamer plugins")
fi

info "Processing: Media codecs"
if sudo dnf install -y \
    x264 x265 libvpx aom lame faad2 faac libmad opus flac; then
    log "Media codecs — done."
    SUMMARY_SUCCESS+=("Media codecs")
else
    err "Media codecs — FAILED."
    SUMMARY_FAILED+=("Media codecs")
fi

info "Processing: AMD VA-API / VDPAU"
if sudo dnf install -y \
    mesa-va-drivers mesa-vdpau-drivers \
    libva libva-utils libvdpau vdpauinfo rocm-opencl; then
    log "AMD VA-API / VDPAU — done."
    SUMMARY_SUCCESS+=("AMD VA-API / VDPAU")
else
    err "AMD VA-API / VDPAU — FAILED."
    SUMMARY_FAILED+=("AMD VA-API / VDPAU")
fi

info "Processing: Vulkan / Mesa"
if sudo dnf install -y \
    vulkan-loader vulkan-tools mesa-vulkan-drivers libdrm; then
    log "Vulkan / Mesa — done."
    SUMMARY_SUCCESS+=("Vulkan / Mesa")
else
    err "Vulkan / Mesa — FAILED."
    SUMMARY_FAILED+=("Vulkan / Mesa")
fi

# ── Step 5: GameMode ─────────────────────────────────────────
info "Processing: GameMode"
if rpm -q gamemode &>/dev/null; then
    warn "GameMode already installed, skipping."
    SUMMARY_SKIPPED+=("GameMode")
else
    if sudo dnf install -y gamemode gamemode-devel; then
        systemctl --user enable gamemoded
        systemctl --user start gamemoded
        log "GameMode — done."
        SUMMARY_SUCCESS+=("GameMode")
    else
        err "GameMode — FAILED."
        SUMMARY_FAILED+=("GameMode")
    fi
fi

# ── Step 6: CachyOS Kernel ───────────────────────────────────
info "Processing: CachyOS COPR repo"
if dnf repolist | grep -q "bieszczaders-kernel-cachyos"; then
    warn "CachyOS repo already present, skipping."
    SUMMARY_SKIPPED+=("CachyOS COPR repo")
else
    if sudo dnf copr enable -y bieszczaders/kernel-cachyos; then
        log "CachyOS COPR repo — done."
        SUMMARY_SUCCESS+=("CachyOS COPR repo")
    else
        err "CachyOS COPR repo — FAILED."
        SUMMARY_FAILED+=("CachyOS COPR repo")
    fi
fi

run_step \
    "CachyOS kernel" \
    "rpm -q kernel-cachyos" \
    "sudo dnf install -y kernel-cachyos kernel-cachyos-devel-matched"

# ── Step 7: Set CachyOS as default kernel ────────────────────
info "Setting CachyOS kernel as default boot entry..."
CACHY_ENTRY=$(sudo grep -l "cachyos" /boot/loader/entries/*.conf 2>/dev/null | head -1)

if [ -n "$CACHY_ENTRY" ]; then
    ENTRY_ID=$(basename "$CACHY_ENTRY" .conf)
    if sudo grub2-set-default "$ENTRY_ID"; then
        log "Default kernel set to: $ENTRY_ID"
        SUMMARY_SUCCESS+=("CachyOS default boot")
    else
        err "Failed to set default kernel."
        SUMMARY_FAILED+=("CachyOS default boot")
    fi
else
    warn "CachyOS boot entry not found yet — may appear after reboot."
    warn "Run manually after reboot: sudo grub2-set-default <entry-id>"
    warn "List entries with: sudo grubby --info=ALL"
    SUMMARY_SKIPPED+=("CachyOS default boot (set manually after reboot)")
fi

# ── Step 8: Rebuild GRUB ─────────────────────────────────────
info "Rebuilding GRUB config..."
if [ -d /sys/firmware/efi ]; then
    GRUB_CMD="sudo grub2-mkconfig -o /boot/efi/EFI/fedora/grub.cfg"
else
    GRUB_CMD="sudo grub2-mkconfig -o /boot/grub2/grub.cfg"
fi

if eval "$GRUB_CMD"; then
    log "GRUB config rebuilt."
    SUMMARY_SUCCESS+=("GRUB rebuild")
else
    err "GRUB rebuild — FAILED."
    SUMMARY_FAILED+=("GRUB rebuild")
fi

# ── Summary ──────────────────────────────────────────────────
echo ""
echo "======================================================"
echo "                    Setup Summary"
echo "======================================================"

if [ ${#SUMMARY_SUCCESS[@]} -gt 0 ]; then
    echo ""
    echo -e "${GREEN}  Succeeded:${NC}"
    for item in "${SUMMARY_SUCCESS[@]}"; do
        echo -e "    ${GREEN}[✔]${NC} $item"
    done
fi

if [ ${#SUMMARY_SKIPPED[@]} -gt 0 ]; then
    echo ""
    echo -e "${YELLOW}  Skipped (already present):${NC}"
    for item in "${SUMMARY_SKIPPED[@]}"; do
        echo -e "    ${YELLOW}[!]${NC} $item"
    done
fi

if [ ${#SUMMARY_FAILED[@]} -gt 0 ]; then
    echo ""
    echo -e "${RED}  Failed:${NC}"
    for item in "${SUMMARY_FAILED[@]}"; do
        echo -e "    ${RED}[✘]${NC} $item"
    done
    echo ""
    echo -e "${RED}  Some steps failed. Check $LOG_FILE for details.${NC}"
else
    echo ""
    echo -e "${GREEN}  All steps completed successfully!${NC}"
fi

echo ""
echo "  Full log saved to: $LOG_FILE"
echo "  Completed: $(date)"
echo "======================================================"
echo ""

if [ ${#SUMMARY_FAILED[@]} -eq 0 ]; then
    warn "Please reboot to boot into the CachyOS kernel."
    echo "  After reboot, verify with: uname -r"
    echo ""
fi
