#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
trap 'printf "Image verification failed at line %s\n" "$LINENO" >&2' ERR

image=${1:?image required}
profile=${2:?profile required}
assets=${3:?assets required}
branch=${4:?branch required}
version=${5:-}
expected_dtb=${7:-$assets/rk3399-sv-33a6x.dtb}
release=${9:-resolute}
networking=${10:-}
scripts=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
python3 "${scripts}/boot-assets.py" inspect-image "$profile" "$image"

root=$(mktemp -d)
loop=
cleanup() {
    if mountpoint -q "$root"; then
        umount "$root"
    fi
    if [[ -n $loop ]]; then
        losetup -d "$loop"
    fi
    rmdir "$root"
}
trap cleanup EXIT
loop=$(losetup --read-only --partscan --find --show "$image")
udevadm settle --timeout=30
partition=${loop}p1
[[ $(blkid -s TYPE -o value "$partition") == ext4 ]]
e2fsck -fn "$partition"
uuid=$(blkid -s UUID -o value "$partition")
mount -t ext4 -o ro,noload,nodev,nosuid,noexec "$partition" "$root"

case "$release" in
    resolute) distro=ubuntu; distro_version=26.04 ;;
    trixie) distro=debian; distro_version=13 ;;
    *) echo "Unknown release: $release" >&2; exit 1 ;;
esac
grep -qx "ID=$distro" "$root/etc/os-release"
grep -qx "VERSION_ID=\"$distro_version\"" "$root/etc/os-release"
grep -qx "VERSION_CODENAME=$release" "$root/etc/os-release"
grep -qx 'ARCH=arm64' "$root/etc/armbian-release"
LC_ALL=C readelf -h "$root/usr/sbin/sshd" | grep -qE 'Machine: +AArch64'
awk -v expected="UUID=$uuid" '$2 == "/" && $1 == expected && $3 == "ext4" { ok=1 } END { exit !ok }' \
    "$root/etc/fstab"

extlinux="$root/boot/extlinux/extlinux.conf"
grep -qx '  kernel /boot/Image' "$extlinux"
grep -qx '  initrd /boot/uInitrd' "$extlinux"
grep -qx '  fdt /boot/rk3399-sv-33a6x.dtb' "$extlinux"
grep -qF "  append root=UUID=$uuid " "$extlinux"
cmp "$expected_dtb" "$root/boot/rk3399-sv-33a6x.dtb"
if [[ -n ${8:-} ]]; then
    overlay=$8
    [[ -d "$overlay/etc" ]]
    while IFS= read -r -d '' expected; do
        installed="$root/${expected#"$overlay"/}"
        cmp "$expected" "$installed"
        [[ $(stat -c '%a:%u:%g' "$installed") == 644:0:0 ]]
    done < <(find "$overlay/etc" -type f -print0)
    [[ -d "$root/var/lib/logrotate" ]]
fi
if [[ $networking == network-manager ]]; then
    nmtui=$(stat -Lc '%a' "$root/usr/bin/nmtui")
    (( (8#$nmtui & 0111) != 0 ))
    [[ -L $root/etc/systemd/system/multi-user.target.wants/NetworkManager.service ]]
    grep -qE '^[[:space:]]+renderer: NetworkManager$' "$root/etc/netplan/00-default-use-network-manager.yaml"
fi

if awk 'BEGIN { RS=""; FS="\n" }
    /^Package: snapd\n/ {
        for (i=1; i<=NF; i++) if ($i == "Status: install ok installed") found=1
    }
    END { exit !found }' "$root/var/lib/dpkg/status"; then
    echo 'Unexpected snapd package in the image' >&2
    exit 1
fi

image_link=$(readlink "$root/boot/Image")
[[ $image_link == vmlinuz-*-"$branch"-rockchip64 ]]
kernel=${image_link#vmlinuz-}
[[ -z $version || $kernel == "$version-$branch-rockchip64" ]]
[[ $(readlink "$root/boot/uInitrd") == "uInitrd-$kernel" ]]
[[ -d $root/lib/modules/$kernel ]]
[[ $(od -An -tx1 -j56 -N4 "$root/boot/$image_link" | tr -d ' \n') == 41524d64 ]]
[[ $(od -An -tx1 -N4 "$root/boot/uInitrd-$kernel" | tr -d ' \n') == 27051956 ]]

kernel_config="$root/boot/config-$kernel"
grep -qx 'CONFIG_IPV6=y' "$kernel_config"
grep -qxE 'CONFIG_TUN=[ym]' "$kernel_config"
grep -qxE 'CONFIG_DWMAC_ROCKCHIP=[ym]' "$kernel_config"
grep -qxE 'CONFIG_MMC_SDHCI_OF_ARASAN=[ym]' "$kernel_config"
grep -qxE 'CONFIG_MMC_DW_ROCKCHIP=[ym]' "$kernel_config"
features=$(tune2fs -l "$partition" | awk '/^Filesystem features:/ {print}')
test -n "$features"
if grep -qwE 'orphan_file|metadata_csum_seed' <<< "$features"; then
    echo 'Unexpected ext4 features for legacy U-Boot' >&2
    exit 1
fi
printf 'Kernel: %s\nRoot UUID: %s\nImage verification passed\n' "$kernel" "$uuid"
cp "$root/var/lib/dpkg/status" "${6:?package status destination required}"
