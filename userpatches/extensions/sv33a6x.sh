#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only

function mainline_kernel_decide_version__650_sv33a6x_pin() {
    [[ -z ${SV33A6X_KERNEL_VERSION:-} ]] && return 0
    if [[ ${SV33A6X_KERNEL_VERSION%.*} != "${KERNEL_MAJOR_MINOR}" ]]; then
        exit_with_error "Kernel version must match ${BRANCH} series ${KERNEL_MAJOR_MINOR}"
    fi
    declare -g KERNELBRANCH="tag:v${SV33A6X_KERNEL_VERSION}"
}

function prepare_root_device__sv33a6x() {
    # Keep the ext4 features used by the original Demo image on the legacy loader.
    export MKE2FS_CONFIG="${USERPATCHES_PATH}/sv33a6x-mke2fs.conf"
}

function sv33a6x_configure_logrotate() {
    local rsyslog=/etc/logrotate.d/rsyslog
    local diverted=/etc/sv33a6x-rsyslog.logrotate.dist
    dpkg-divert --root "${MOUNT}" --local --rename --divert "${diverted}" --add "${rsyslog}"
    # Keep the distribution policy for the other rsyslog files.
    sed -E '/^[[:space:]]*\/var\/log\/(kern\.log|syslog)[[:space:]]*$/d' \
        "${MOUNT}${diverted}" > "${MOUNT}${rsyslog}"
    if grep -Eq '/var/log/(kern\.log|syslog)' "${MOUNT}${rsyslog}"; then
        exit_with_error "Unexpected format in the distribution rsyslog rotation rules"
    fi
}

function pre_umount_final_image__sv33a6x() {
    [[ ${ROOT_PART_UUID} =~ ^[0-9a-f-]{36}$ ]] || exit_with_error "Invalid root UUID"
    install -D -m 0644 "${USERPATCHES_PATH}/overlay/rk3399-sv-33a6x.dtb" \
        "${MOUNT}/boot/rk3399-sv-33a6x.dtb"
    local overlay="${USERPATCHES_PATH}/overlay"
    local config
    for config in \
        etc/rsyslog.d/10-sv33a6x-fusb302.conf \
        etc/systemd/journald.conf.d/50-sv33a6x-runtime-cap.conf \
        etc/sv33a6x-ramlog.logrotate \
        etc/cron.d/sv33a6x-ramlog-rotate; do
        install -D -m 0644 "${overlay}/${config}" "${MOUNT}/${config}"
    done
    install -d -m 0755 "${MOUNT}/var/lib/logrotate"
    sv33a6x_configure_logrotate
    install -d "${MOUNT}/boot/extlinux"
    cat > "${MOUNT}/boot/extlinux/extlinux.conf" <<CONFIG
label Armbian-sv-33a6x
  kernel /boot/Image
  initrd /boot/uInitrd
  fdt /boot/rk3399-sv-33a6x.dtb
  append root=UUID=${ROOT_PART_UUID} console=ttyS2,1500000 console=tty0 rw no_console_suspend consoleblank=0 fsck.fix=yes fsck.repair=yes net.ifnames=0 splash plymouth.ignore-serial-consoles
CONFIG
}
