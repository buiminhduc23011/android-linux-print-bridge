#!/usr/bin/env bash
# ==============================================================================
# Android-Linux Print Bridge: Automated Installer for AIYIN A70 & TSPL Printers
# ==============================================================================
# Supports: Ubuntu 22.04 / 24.04, Debian 11/12, Raspberry Pi OS
# Shares USB TSPL thermal printer over LAN via CUPS / IPP Everywhere & Avahi mDNS
# Enables direct Shopee printing from Android tablets/phones without custom APKs.
# ==============================================================================

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo -e "${BLUE}================================================================${NC}"
echo -e "${BLUE}      Android-Linux Print Bridge Installer (AIYIN A70 / TSPL)   ${NC}"
echo -e "${BLUE}================================================================${NC}"

# 1. Check Root Privileges
if [[ $EUID -ne 0 ]]; then
    echo -e "${RED}[ERROR] This installer must be run as root or with sudo.${NC}"
    exit 1
fi

# 2. Install System Dependencies
echo -e "\n${YELLOW}[1/8] Installing dependencies...${NC}"
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
    cups \
    cups-client \
    cups-filters \
    cups-ipp-utils \
    avahi-daemon \
    avahi-utils \
    ghostscript \
    python3 \
    python3-pypdf \
    gcc \
    libcups2-dev \
    libcupsimage2-dev

# 3. Disable cups-browsed to prevent duplicate printer loops
echo -e "${YELLOW}[2/8] Disabling cups-browsed service...${NC}"
systemctl stop cups-browsed 2>/dev/null || true
systemctl disable cups-browsed 2>/dev/null || true

# 4. Compile and install rastertotspl filter
echo -e "${YELLOW}[3/8] Compiling rastertotspl filter...${NC}"
gcc -O2 -s -o /usr/lib/cups/filter/rastertotspl \
    "${SCRIPT_DIR}/cups/filter/rastertotspl.c" \
    -lcupsimage -lcups -lm
chmod 755 /usr/lib/cups/filter/rastertotspl
chown root:root /usr/lib/cups/filter/rastertotspl

# 5. Install tspl-autocrop filter (Shopee quadrant crop & 70% scale)
echo -e "${YELLOW}[4/8] Installing tspl-autocrop filter...${NC}"
cp "${SCRIPT_DIR}/cups/filter/tspl-autocrop" /usr/lib/cups/filter/tspl-autocrop
chmod 755 /usr/lib/cups/filter/tspl-autocrop
chown root:root /usr/lib/cups/filter/tspl-autocrop

# 6. Install tspl backend with Android spooler delay & fast cancel
echo -e "${YELLOW}[5/8] Installing tspl backend...${NC}"
cp "${SCRIPT_DIR}/cups/backend/tspl" /usr/lib/cups/backend/tspl
chmod 755 /usr/lib/cups/backend/tspl
chown root:root /usr/lib/cups/backend/tspl

# 7. Install PPD driver
echo -e "${YELLOW}[6/8] Installing PPD driver...${NC}"
mkdir -p /usr/share/ppd/tspl
cp "${SCRIPT_DIR}/cups/ppd/AIYIN_A70.ppd" /usr/share/ppd/tspl/AIYIN_A70.ppd
chmod 644 /usr/share/ppd/tspl/AIYIN_A70.ppd

# 8. Configure CUPS daemon (/etc/cups/cupsd.conf)
echo -e "${YELLOW}[7/8] Configuring CUPS server...${NC}"
CUPSD_CONF="/etc/cups/cupsd.conf"

# Enable remote administration and LAN sharing
cupsctl --remote-any ServerAlias=* DefaultEncryption=Never

python3 - << 'PYEOF'
import re

conf_path = '/etc/cups/cupsd.conf'
with open(conf_path, 'r') as f:
    text = f.read()

# 1. Allow unauthenticated cancel operations & subscriptions from LAN (eliminates Android "Cancelling..." hangs)
for op in ['Cancel-Jobs', 'Cancel-Current-Job', 'Cancel-My-Jobs', 'Cancel-Subscription', 'Close-Job']:
    text = re.sub(rf'\b{op}\s*', '', text)

cancel_limit = """  <Limit Cancel-Job Cancel-Jobs Cancel-Current-Job Cancel-My-Jobs Cancel-Subscription Close-Job>
    Order deny,allow
  </Limit>"""

if re.search(r'  <Limit Cancel-Job.*?>.*?  </Limit>', text, flags=re.DOTALL):
    text = re.sub(r'  <Limit Cancel-Job.*?>.*?  </Limit>', cancel_limit, text, count=1, flags=re.DOTALL)
elif "<Policy default>" in text:
    text = text.replace("<Policy default>", "<Policy default>\n" + cancel_limit)

# 2. Disable CUPS built-in buggy TLS advertisement (managed via Avahi instead)
if 'BrowseLocalProtocols' not in text:
    text += "\nBrowseLocalProtocols none\n"
else:
    text = re.sub(r'BrowseLocalProtocols\s+.*', 'BrowseLocalProtocols none', text)

# 3. Enable job history retention for IPP status polling (PreserveJobFiles No prevents disk filling)
if 'PreserveJobHistory' not in text:
    text += "\nPreserveJobHistory Yes\nPreserveJobFiles No\nMaxJobs 100\n"
else:
    text = re.sub(r'PreserveJobFiles\s+.*', 'PreserveJobFiles No', text)

# 4. Ensure KeepAlive settings for Android HTTP client
if 'KeepAlive' not in text:
    text += "\nKeepAlive Yes\nKeepAliveTimeout 30\nHostNameLookups Off\n"

with open(conf_path, 'w') as f:
    f.write(text)
PYEOF

# 9. Configure Avahi mDNS Service
echo -e "${YELLOW}[8/8] Configuring Avahi mDNS service...${NC}"
cp "${SCRIPT_DIR}/avahi/aiyin_a70.service" /etc/avahi/services/aiyin_a70.service
chmod 644 /etc/avahi/services/aiyin_a70.service

# Detect active primary network IP
PRIMARY_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{print $7}' | head -n1 || echo "127.0.0.1")
sed -i "s|adminurl=http://[0-9.]*:631|adminurl=http://${PRIMARY_IP}:631|g" /etc/avahi/services/aiyin_a70.service

# 10. Register Printer in CUPS
PRINTER_NAME="AIYIN_A70"
DEVICE_URI="tspl://353d-1157"

echo -e "\n${BLUE}Registering printer '${PRINTER_NAME}' (${DEVICE_URI})...${NC}"
lpadmin -x "${PRINTER_NAME}" 2>/dev/null || true
lpadmin -p "${PRINTER_NAME}" -E -v "${DEVICE_URI}" -P "/usr/share/ppd/tspl/AIYIN_A70.ppd" -D "AIYIN A70 Thermal Shipping Label Printer" -L "Local USB"
cupsenable "${PRINTER_NAME}"
cupsaccept "${PRINTER_NAME}"
lpadmin -d "${PRINTER_NAME}"
# Do not stop/disable printer on job errors
lpadmin -p "${PRINTER_NAME}" -o printer-error-policy=retry-job

# 11. Configure Autostart & Hotplug Resilience
echo -e "${YELLOW}[8.1/8] Configuring autostart and hotplug rules...${NC}"

# Configure udev rule so turning the printer on/off automatically enables the queue
cat << 'UDEV_EOF' > /etc/udev/rules.d/99-aiyin-printer.rules
ACTION=="add", SUBSYSTEM=="usbmisc", ATTRS{idVendor}=="353d", ATTRS{idProduct}=="1157", RUN+="/usr/sbin/cupsenable AIYIN_A70"
ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="353d", ATTR{idProduct}=="1157", RUN+="/usr/sbin/cupsenable AIYIN_A70"
UDEV_EOF
udevadm control --reload-rules 2>/dev/null || true

# Configure systemd service for boot autostart & auto-enabling queue
cat << 'SERVICE_EOF' > /etc/systemd/system/aiyin-printer.service
[Unit]
Description=AIYIN A70 Print Bridge Autostart & Queue Health Check
After=network.target cups.service avahi-daemon.service
Wants=cups.service avahi-daemon.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/cupsenable AIYIN_A70
ExecStart=/usr/sbin/cupsaccept AIYIN_A70

[Install]
WantedBy=multi-user.target
SERVICE_EOF

systemctl daemon-reload
systemctl enable aiyin-printer.service

# Enable and restart all print bridge services on boot
systemctl enable cups avahi-daemon
systemctl restart cups avahi-daemon
systemctl start aiyin-printer.service

echo -e "\n${GREEN}================================================================${NC}"
echo -e "${GREEN}       Installation & Configuration Completed Successfully!     ${NC}"
echo -e "${GREEN}================================================================${NC}"
echo -e "Printer Name : ${YELLOW}${PRINTER_NAME}${NC}"
echo -e "Device URI   : ${YELLOW}${DEVICE_URI}${NC}"
echo -e "IPP URL      : ${YELLOW}ipp://${PRIMARY_IP}:631/printers/${PRINTER_NAME}${NC}"
echo -e "Paper Size   : ${YELLOW}76 x 130 mm (Auto-crop Shopee A4, 70% scale)${NC}"
echo -e "\n${BLUE}Next Steps on Android Tablet / Phone:${NC}"
echo -e "1. Ensure Android is connected to the same Wi-Fi network."
echo -e "2. Go to: Settings -> Printing -> Turn ON 'Default Print Service'."
echo -e "3. Open Shopee / Shopee Seller Center -> Print Shipping Label -> Select 'AIYIN A70' -> Print!"
echo -e "================================================================\n"
