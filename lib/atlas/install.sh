#!/usr/bin/env bash
# LIB: Aegis Atlas Installer (MOTD + systemd unit + Hyperion ingest receiver)

_atlas_install_hyperion_drop() {
    local drop_user="aegis-drop"
    local staging_dir
    staging_dir="$(_atlas_cfg hyperion_staging_dir /var/lib/aegis/staging/hyperion)"
    local bin_src="$CONFIG_DIR/templates/bin/aegis-ingest-hyperion"
    local bin_dst="/usr/local/bin/aegis-ingest-hyperion"
    local ssh_dir="/home/${drop_user}/.ssh"
    local auth_keys="${ssh_dir}/authorized_keys"

    # 1. Create dedicated unprivileged drop user (idempotent)
    if ! id "$drop_user" >/dev/null 2>&1; then
        useradd -r -m -s /usr/sbin/nologin "$drop_user"
        log_success "[atlas] Created unprivileged drop user: $drop_user"
    else
        log_info "[atlas] Drop user already exists: $drop_user"
    fi

    # 2. Pre-create staging dir
    mkdir -p "$staging_dir"
    chown "${drop_user}:${drop_user}" "$staging_dir"
    chmod 0750 "$staging_dir"
    log_success "[atlas] Ready staging dir: $staging_dir"

    # 3. Install forced-command gatekeeper script
    if [[ -f "$bin_src" ]]; then
        cp "$bin_src" "$bin_dst"
        chmod 0755 "$bin_dst"
        log_success "[atlas] Installed gatekeeper -> $bin_dst"
    else
        log_warning "[atlas] Gatekeeper template missing: $bin_src"
    fi

    # 4. Prepare .ssh dir without overwriting an existing authorized_keys
    mkdir -p "$ssh_dir"
    chmod 0700 "$ssh_dir"
    if [[ ! -f "$auth_keys" ]]; then
        touch "$auth_keys"
        chmod 0600 "$auth_keys"
        log_warning "[atlas] Created empty $auth_keys — authorize Hyperion-Prime's pubkey with forced command."
    fi
    chown -R "${drop_user}:${drop_user}" "$ssh_dir"
}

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

    _atlas_install_hyperion_drop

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