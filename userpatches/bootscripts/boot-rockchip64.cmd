# SPDX-License-Identifier: GPL-2.0-only
# Use the same extlinux configuration for both U-Boot entry points.
sysboot ${devtype} ${devnum}:${distro_bootpart} any ${pxefile_addr_r} /boot/extlinux/extlinux.conf
