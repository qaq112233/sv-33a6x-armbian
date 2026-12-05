#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

source_dtb=${1:?original DTB required}
target_dtb=${2:?output DTB required}
node=/i2c@ff3d0000/fusb30x@22
saradc=/saradc@ff100000

[[ $(fdtget -t s "$source_dtb" "$node" compatible) == fcs,fusb302 ]]
[[ $(fdtget -t x "$source_dtb" "$node" reg) == 22 ]]
[[ $(fdtget -t s "$source_dtb" "$node" status) == okay ]]
[[ $(fdtget -t s "$source_dtb" "$saradc" compatible) == rockchip,rk3399-saradc ]]
[[ $(fdtget -t s "$source_dtb" "$saradc" status) == okay ]]
[[ ! "$source_dtb" -ef "$target_dtb" ]]

# The controller does not acknowledge its address on the DC-powered test board.
tmp=$(mktemp "${target_dtb}.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
install -m 0644 "$source_dtb" "$tmp"
fdtput -t s "$tmp" "$node" status disabled
[[ $(fdtget -t s "$tmp" "$node" status) == disabled ]]
# The original DTB lacks vref-supply; the mainline driver fails with -EINVAL.
# Disable the unused SAR ADC until its reference voltage wiring is verified.
# The separate TSADC thermal sensors remain enabled.
fdtput -t s "$tmp" "$saradc" status disabled
[[ $(fdtget -t s "$tmp" "$saradc" status) == disabled ]]
mv -fT -- "$tmp" "$target_dtb"
