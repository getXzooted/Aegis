#!/bin/bash
# AEGIS BOOTSTRAP INSTALLER (Single-Call Curl Target)
set -euo pipefail

REPO_URL="${AEGIS_REPO:-https://github.com/getXzooted/aegis.git}"
INSTALL_DIR="${AEGIS_ROOT:-/opt/aegis}"
TMP_DIR="$(mktemp -d /tmp/aegis-install.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [[ $EUID -ne 0 ]]; then
    echo "[ERR ] Run installer as root: curl -sSL <url> | sudo bash" >&2
    exit 1
fi

if iptables -S OUTPUT 2>/dev/null | grep -q "^-P OUTPUT DROP$"; then
    echo "[ERR ] Node is already hardened (OUTPUT=DROP). Use 'sudo aegis update' instead." >&2
    exit 1
fi

command -v git >/dev/null 2>&1 || { apt-get update -qq && apt-get install -y -qq git curl zram-tools; }

echo "[INFO] Cloning Aegis from $REPO_URL..."
git clone --depth 1 "$REPO_URL" "$TMP_DIR"

CFG_FILE="$INSTALL_DIR/config/aegis.yml"
SAVED_H_ALLOW=""
SAVED_H_IP=""
SAVED_ADMIN=""

if [[ -f "$CFG_FILE" && -x /usr/local/bin/yq ]]; then
    SAVED_H_ALLOW="$(/usr/local/bin/yq e -r '.network.hyperion_allow // ""' "$CFG_FILE" 2>/dev/null || true)"
    SAVED_H_IP="$(/usr/local/bin/yq e -r '.network.hyperion_ip // ""' "$CFG_FILE" 2>/dev/null || true)"
    SAVED_ADMIN="$(/usr/local/bin/yq e -r '.network.administer // ""' "$CFG_FILE" 2>/dev/null || true)"
fi

echo "[INFO] Deploying runtime files to $INSTALL_DIR..."
mkdir -p "$INSTALL_DIR"
for item in bin config core lib modules policies env.sh; do
    [[ -e "$TMP_DIR/$item" ]] && cp -r "$TMP_DIR/$item" "$INSTALL_DIR/"
done

if [[ -f "$CFG_FILE" && -x /usr/local/bin/yq ]]; then
    if [[ "$SAVED_H_ALLOW" == "true" && -n "$SAVED_H_IP" && "$SAVED_H_IP" != REPLACE_* ]]; then
        /usr/local/bin/yq e -i ".network.hyperion_allow = true | .network.hyperion_ip = \"${SAVED_H_IP}\"" "$CFG_FILE"
        echo "[INFO] Preserved Hyperion allow rule (${SAVED_H_IP}) in $CFG_FILE"
    fi
    if [[ -n "$SAVED_ADMIN" && "$SAVED_ADMIN" != "null" ]]; then
        /usr/local/bin/yq e -i ".network.administer = \"${SAVED_ADMIN}\"" "$CFG_FILE"
    fi
    chmod 0640 "$CFG_FILE"
fi

chmod +x "$INSTALL_DIR/bin/aegis"
find "$INSTALL_DIR" -type f -name "*.sh" -exec chmod +x {} +
ln -sf "$INSTALL_DIR/bin/aegis" /usr/local/bin/aegis

echo "[INFO] Handing off to Aegis bootstrap engine..."
AEGIS_ROOT="$INSTALL_DIR" bash "$INSTALL_DIR/modules/install/bootstrap.sh"
MODEL_FILE="$(/usr/local/bin/yq e '.runtime.model_file // ""' "$INSTALL_DIR/config/aegis.yml" 2>/dev/null || true)"

if [[ -n "$MODEL_FILE" && -f "$PWD/$MODEL_FILE" ]]; then
    echo "[INFO] Found staged model in $PWD/$MODEL_FILE — starting full setup..."
    aegis install "$PWD/$MODEL_FILE"
else
    echo "[ OK ] Aegis installed cleanly to $INSTALL_DIR."
    echo "[INFO] Next step: cd into the folder with $MODEL_FILE and run: sudo aegis install"
    echo "[INFO] Or pass the path directly: sudo aegis install /path/to/${MODEL_FILE:-model.gguf}"
fi