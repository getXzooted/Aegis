#!/usr/bin/env bash
# LIB: Aegis Atlas Installer (MOTD + systemd unit)

_atlas_install() {
    local motd_src="$CONFIG_DIR/templates/motd/99-aegis"
    local motd_dst="/etc/update-motd.d/99-aegis"
    local svc_src="$CONFIG_DIR/templates/systemd/aegis-atlas.service.tpl"
    local svc_dst="/etc/systemd/system/aegis-atlas.service"

    if [[ -f "$motd_src" ]]; then
        cp "$motd_src" "$motd_dst"
        chmod +x "$motd_dst"
        log_success "[atlas] Installed MOTD banner -> $motd_dst"
    else
        log_warning "[atlas] MOTD template missing: $motd_src"
    fi

    if [[ -f "$svc_src" ]]; then
        cp "$svc_src" "$svc_dst"
        systemctl daemon-reload
        systemctl enable --now aegis-atlas.service
        log_success "[atlas] Installed and started aegis-atlas.service"
    else
        log_error "[atlas] Service template missing: $svc_src"
        return 1
    fi
}