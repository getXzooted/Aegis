#!/bin/bash
# LIB: Aegis TUI Workstation Console (aegis desktop)

function aegis_desktop() {
    local health_url="http://${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT}/health"

    export NEWT_COLORS='
root=,cyan
window=black,white
border=blue,white
shadow=,blue
title=blue,white
button=white,blue
actbutton=black,cyan
compactbutton=black,white
checkbox=black,white
actcheckbox=white,blue
entry=black,cyan
disentry=gray,white
label=blue,white
listbox=black,white
actlistbox=white,blue
sellistbox=blue,white
actsellistbox=white,blue
textbox=black,white
acttextbox=black,cyan
emptyscale=,white
fullscale=,blue
helpline=white,blue
roottext=black,cyan
'

    local temp status choice user_q ans scan_path

    while true; do
        temp="$(awk '{printf "%.1f°C", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo "N/A")"
        if curl -sf "$health_url" >/dev/null 2>&1; then
            status="ONLINE (${AEGIS_RUNTIME_BIND_HOST}:${AEGIS_RUNTIME_BIND_PORT})"
        else
            status="OFFLINE"
        fi

        choice=$(whiptail --title "[ AEGIS WORKSTATION // LOCAL AI DESKTOP ]" \
            --menu "HOST: $(hostname) | CPU: $temp | ENGINE: $status\nChoose a module:" 18 72 7 \
            "1" "QUERY      - Direct prompt console" \
            "2" "BENCHMARK  - Run tok/s & thermal sweep" \
            "3" "STATUS     - Service, firewall, RAM & ZRAM" \
            "4" "VERIFY     - Run network, process & memory audit" \
            "5" "SCAN       - Verify & promote a model (0440)" \
            "6" "LOGS       - Tail Aegis system log" \
            "7" "EXIT       - Return to shell" \
            3>&1 1>&2 2>&3) || break

        case "$choice" in
            1)
                user_q=$(whiptail --title "[ AEGIS DIRECT QUERY ]" \
                    --inputbox "Enter prompt for local model:" 10 70 3>&1 1>&2 2>&3) || continue
                [[ -z "$user_q" ]] && continue
                whiptail --title "[ PROCESSING ]" --infobox "Querying local model (CPU: $temp)..." 7 54
                ans=$(aegis query "$user_q" 2>&1)
                whiptail --title "[ AEGIS RESPONSE ]" --scrolltext --msgbox "$ans" 20 76
                ;;
            2)
                clear
                aegis benchmark
                read -rp $'\nPress Enter to return to Aegis Desktop...'
                ;;
            3)
                clear
                aegis status
                read -rp $'\nPress Enter to return to Aegis Desktop...'
                ;;
            4)
                clear
                aegis verify
                read -rp $'\nPress Enter to return to Aegis Desktop...'
                ;;
            5)
                scan_path=$(whiptail --title "[ AEGIS MODEL SCAN ]" \
                    --inputbox "Full path to model file to scan & pin:" 10 70 3>&1 1>&2 2>&3) || continue
                [[ -z "$scan_path" ]] && continue
                clear
                aegis scan "$scan_path" --pin
                read -rp $'\nPress Enter to return to Aegis Desktop...'
                ;;
            6)
                clear
                if [[ -f "$AEGIS_LOG_FILE" ]]; then
                    tail -n 40 "$AEGIS_LOG_FILE"
                else
                    log_warning "No log file found at $AEGIS_LOG_FILE yet."
                fi
                read -rp $'\nPress Enter to return to Aegis Desktop...'
                ;;
            7)
                clear
                return 0
                ;;
        esac
    done
    clear
}