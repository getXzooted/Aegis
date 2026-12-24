#!/bin/bash
# SHIM: Aegis Status Command

function aegis_status() {
    local svc_state fw_state model_count temp_c ram_info zram_info

    svc_state="$(systemctl is-active aegis-llm.service 2>/dev/null || echo "inactive")"

    if iptables -S INPUT 2>/dev/null | grep -q "^-P INPUT DROP$" \
        && iptables -S OUTPUT 2>/dev/null | grep -q "^-P OUTPUT DROP$"; then
        fw_state="DROP"
    else
        fw_state="OPEN"
    fi

    model_count="$(find "$AEGIS_SYSTEM_MODELS_DIR" -maxdepth 2 -type f \
        \( -name "*.gguf" -o -name "*.safetensors" -o -name "*.onnx" -o -name "*.pt" -o -name "*.pth" -o -name "*.bin" \) \
        2>/dev/null | wc -l)"

    if [[ -r /sys/class/thermal/thermal_zone0/temp ]]; then
        temp_c="$(awk '{printf "%.1fC", $1/1000}' /sys/class/thermal/thermal_zone0/temp)"
    else
        temp_c="N/A"
    fi

    ram_info="$(free -m | awk '/^Mem:/ {printf "%s/%sMB", $3, $2}')"
    zram_info="$(free -m | awk '/^Swap:/ {printf "%s/%sMB", $3, $2}')"

    printf "\033[1;36mSERVICE:\033[0m %s | \033[1;36mFW:\033[0m %s | \033[1;36mMODELS:\033[0m %s | \033[1;36mTEMP:\033[0m %s | \033[1;36mRAM:\033[0m %s | \033[1;36mZRAM:\033[0m %s\n" \
        "$svc_state" "$fw_state" "$model_count" "$temp_c" "$ram_info" "$zram_info"

    log_step "Aegis Service Status"
    systemctl --no-pager -l status aegis-llm.service || true
}