#!/bin/bash
set -uo pipefail

AEGIS_DIR="${AEGIS_DIR:-/opt/aegis}"
HEALTH_URL="${HEALTH_URL:-http://127.0.0.1:8080/health}"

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

get_temp() {
    awk '{printf "%.1f°C", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo "N/A"
}

get_status() {
    if curl -sf "$HEALTH_URL" >/dev/null; then
        echo "ONLINE (127.0.0.1:8080)"
    else
        echo "OFFLINE"
    fi
}

while true; do
    TEMP="$(get_temp)"
    STATUS="$(get_status)"

    CHOICE=$(whiptail --title "[ AEGIS WORKSTATION // LOCAL AI DESKTOP ]" \
        --menu "HOST: $(hostname) | CPU: $TEMP | ENGINE: $STATUS\nChoose a module:" 18 70 7 \
        "1" "QUERY      - Direct prompt console" \
        "2" "BENCHMARK  - Run tok/s & thermal sweep" \
        "3" "ECHO       - Run Echo V2 cyberpunk story loop" \
        "4" "REPO-DOCS  - Auto-generate README & audit" \
        "5" "INCUBATOR  - 3-phase business plan loop" \
        "6" "TAIL LOGS  - Read latest Echo story output" \
        "7" "EXIT       - Return to shell" \
        3>&1 1>&2 2>&3) || break

    case "$CHOICE" in
        1)
            USER_Q=$(whiptail --title "[ AEGIS DIRECT QUERY ]" \
                --inputbox "Enter prompt for local model:" 10 70 3>&1 1>&2 2>&3) || continue
            [[ -z "$USER_Q" ]] && continue
            whiptail --title "[ PROCESSING ]" --infobox "Querying local model (CPU: $(get_temp))..." 7 54
            ANS=$(bash "$AEGIS_DIR/lib/query/query.sh" "$USER_Q" 2>&1)
            whiptail --title "[ AEGIS RESPONSE ]" --scrolltext --msgbox "$ANS" 20 76
            ;;
        2)
            clear
            bash "$AEGIS_DIR/lib/benchmark/benchmark.sh"
            read -rp $'\nPress Enter to return to Aegis Desktop...'
            ;;
        3)
            CHAPTERS=$(whiptail --title "[ ECHO: THE ANOMALY // ROGUE AI ]" \
                --inputbox "How many chapters to generate?" 10 58 "3" \
                3>&1 1>&2 2>&3) || continue
            clear
            bash "$AEGIS_DIR/lib/echo/echo.sh" "${CHAPTERS:-3}"
            read -rp $'\nPress Enter to return to Aegis Desktop...'
            ;;
        4)
            clear
            bash /boot/firmware/repo_docs.sh
            read -rp $'\nPress Enter to return to Aegis Desktop...'
            ;;
        5)
            clear
            bash /boot/firmware/biz_incubator.sh
            read -rp $'\nPress Enter to return to Aegis Desktop...'
            ;;
        6)
            clear
            LATEST=$(ls -td "$HOME"/aegis-story/echo_* 2>/dev/null | head -n 1)
            if [[ -n "$LATEST" && -f "$LATEST/echo_diary.txt" ]]; then
                tail -n 40 "$LATEST/echo_diary.txt"
            else
                echo "No echo_diary.txt found yet."
            fi
            read -rp $'\nPress Enter to return to Aegis Desktop...'
            ;;
        7)
            clear
            exit 0
            ;;
    esac
done
clear