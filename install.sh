#!/bin/bash
# AEGIS BOOTSTRAP INSTALLER (Single-Call Curl Target)
set -euo pipefail

REPO_URL="${AEGIS_REPO:-https://github.com/getXrooted/aegis.git}"
INSTALL_DIR="/opt/aegis"
TMP_DIR="$(mktemp -d /tmp/aegis-install.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [[ $EUID -ne 0 ]]; then
    echo "[ERROR] Run installer as root: curl -sSL <url> | sudo bash"
    exit 1
fi

command -v git >/dev/null 2>&1 || { apt-get update -qq && apt-get install -y -qq git curl; }

echo "[*] Cloning Aegis from $REPO_URL..."
git clone --depth 1 "$REPO_URL" "$TMP_DIR"

echo "[*] Deploying runtime files to $INSTALL_DIR..."
mkdir -p "$INSTALL_DIR"
for item in bin config core lib modules env.sh; do
    [[ -e "$TMP_DIR/$item" ]] && cp -r "$TMP_DIR/$item" "$INSTALL_DIR/"
done

chmod +x "$INSTALL_DIR/bin/aegis"
find "$INSTALL_DIR" -type f -name "*.sh" -exec chmod +x {} +
ln -sf "$INSTALL_DIR/bin/aegis" /usr/local/bin/aegis

echo "[*] Handing off to Aegis bootstrap engine..."
bash "$INSTALL_DIR/modules/install/bootstrap.sh"
echo "[+] Aegis installed cleanly. Git leftovers purged."
