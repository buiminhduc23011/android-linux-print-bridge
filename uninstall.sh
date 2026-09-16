#!/usr/bin/env bash
# ==============================================================================
# Android-Linux Print Bridge: Uninstaller
# ==============================================================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}[ERROR] Please run as root or with sudo.${NC}"
    exit 1
fi

PRINTER_NAME="AIYIN_A70"

echo -e "${YELLOW}Removing printer '${PRINTER_NAME}'...${NC}"
cupsdisable "${PRINTER_NAME}" 2>/dev/null || true
lpadmin -x "${PRINTER_NAME}" 2>/dev/null || true

echo -e "${YELLOW}Removing filters and backend...${NC}"
rm -f /usr/lib/cups/filter/tspl-autocrop
rm -f /usr/lib/cups/filter/rastertotspl
rm -f /usr/lib/cups/backend/tspl
rm -f /usr/share/ppd/tspl/AIYIN_A70.ppd
rm -f /etc/avahi/services/aiyin_a70.service
rm -f /etc/udev/rules.d/99-aiyin-printer.rules
udevadm control --reload-rules 2>/dev/null || true

echo -e "${YELLOW}Disabling autostart services...${NC}"
systemctl disable --now aiyin-printer.service 2>/dev/null || true
systemctl disable --now aiyin-ip-watcher.timer 2>/dev/null || true
systemctl disable --now aiyin-ip-watcher.service 2>/dev/null || true
rm -f /etc/systemd/system/aiyin-printer.service
rm -f /etc/systemd/system/aiyin-ip-watcher.service
rm -f /etc/systemd/system/aiyin-ip-watcher.timer
rm -f /usr/local/bin/aiyin-ip-watcher
rm -f /run/aiyin-last-ip
systemctl daemon-reload 2>/dev/null || true

echo -e "${YELLOW}Restarting CUPS and Avahi...${NC}"
systemctl restart cups avahi-daemon 2>/dev/null || true

echo -e "${GREEN}Uninstallation completed successfully.${NC}"
