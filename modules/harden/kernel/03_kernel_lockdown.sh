#!/bin/bash
# KERNEL 03: Restrict kernel pointers, dmesg, ptrace, and SysRq

[[ "${AEGIS_HARDENING_KERNEL_LOCKDOWN:-true}" == "true" ]] || return 0

cat <<EOF > /etc/sysctl.d/92-aegis-kernel.conf
kernel.kptr_restrict = 2
kernel.dmesg_restrict = 1
kernel.yama.ptrace_scope = 2
kernel.sysrq = 0
fs.protected_hardlinks = 1
fs.protected_symlinks = 1
EOF

sysctl --system >/dev/null
log_success "Kernel sysctl lockdown applied."
