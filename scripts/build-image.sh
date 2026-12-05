#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
branch=${1:-edge}
profile=${2:-demo}
kernel_version=${3:-}
assets=$(realpath "${4:-$project/boot-assets}")
release=${6:-resolute}
image_type=${7:-server}
networking=${8:-auto}
upstream=$(<"$project/config/armbian.commit")
[[ $branch == edge || $branch == current ]]
[[ $profile == demo || $profile == upstream ]]
[[ -z $kernel_version || $kernel_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ $release == resolute || $release == trixie ]]
[[ $image_type == server || $image_type == minimal ]]
[[ $networking == auto || $networking == network-manager || $networking == systemd-networkd ]]
[[ $upstream =~ ^[0-9a-f]{40}$ ]]
build_minimal=no
if [[ $image_type == minimal ]]; then
    build_minimal=yes
fi
if [[ $networking == auto ]]; then
    networking=network-manager
    if [[ $build_minimal == yes ]]; then
        networking=systemd-networkd
    fi
fi
python3 "$project/scripts/boot-assets.py" check-assets "$profile" "$assets"
mkdir -p "$project/work" "$project/dist/logs"
exec 9>"$project/work/build.lock"
if ! flock -n 9; then
    echo 'Another build is using this project directory' >&2
    exit 1
fi
if [[ -e $project/dist/release ]]; then
    echo 'Move the previous dist/release before starting another build' >&2
    exit 1
fi

work=$(mktemp -d "$project/work/build.XXXXXXXX")
build="$work/armbian"
logs="$project/dist/logs"
collect_logs() {
    if [[ -d $build/output/logs ]]; then
        cp -r "$build/output/logs/." "$logs/"
    fi
}
trap collect_logs EXIT

git init -q "$build"
git -C "$build" remote add origin https://github.com/armbian/build.git
git -C "$build" fetch --no-tags --depth=1 origin "$upstream"
git -C "$build" checkout -q --detach FETCH_HEAD
[[ $(git -C "$build" rev-parse HEAD) == "$upstream" ]]

mkdir -p "$project/work/package-cache" "$build/output"
ln -s "$project/work/package-cache" "$build/output/packages-hashed"
cp -a "$project/userpatches" "$build/"
mkdir -p "$build/userpatches/overlay"
dtb="$build/userpatches/overlay/rk3399-sv-33a6x.dtb"
bash "$project/scripts/prepare-dtb.sh" "$assets/rk3399-sv-33a6x.dtb" "$dtb"

options=()
cve_commit=none
if [[ $branch == edge && -z $kernel_version ]]; then
    cve_lock="$project/config/armbian-cve.json"
    git_sources="$build/config/sources/git_sources.json"
    cve_commit=$(jq -er '.sha1 | select(test("^[0-9a-f]{40}$"))' "$cve_lock")
    jq -s '.[1] as $pin | (.[0] | map(select(.source != $pin.source or .branch != $pin.branch))) + [$pin]' \
        "$git_sources" "$cve_lock" > "$work/git_sources.json"
    mv "$work/git_sources.json" "$git_sources"
    options+=(KERNEL_CVE_PATCHES=yes)
fi
if [[ ${5:-false} == true ]]; then
    options+=(DONT_BUILD_ARTIFACTS=kernel)
fi

(
    cd "$build"
    sudo ./compile.sh build \
        BOARD=fe-som-rk3399 "BRANCH=$branch" "RELEASE=$release" \
        "BUILD_MINIMAL=$build_minimal" BUILD_DESKTOP=no KERNEL_CONFIGURE=no \
        "NETWORKING_STACK=$networking" \
        EXPERT=yes PREFER_DOCKER=no SHARE_LOG=no \
        IMAGE_PARTITION_TABLE=msdos ROOTFS_TYPE=ext4 BOOTSIZE=0 \
        ENABLE_EXTENSIONS=sv33a6x "SV33A6X_KERNEL_VERSION=$kernel_version" \
        COMPRESS_OUTPUTIMAGE=img KEEP_HASHED_DEB_ARTIFACTS=yes DEB_COMPRESS=xz \
        "SET_OWNER_TO_UID=$(id -u)" "${options[@]}"
) 2>&1 | tee "$logs/armbian-build.log"
printf '%s\n' "$upstream" > "$project/work/package-cache-ready"

shopt -s nullglob
images=("$build"/output/images/*.img)
[[ ${#images[@]} == 1 ]]
raw=${images[0]}
python3 "$project/scripts/boot-assets.py" install-boot "$profile" "$assets" "$raw"
staging="$work/release"
mkdir "$staging"
status="$work/dpkg-status"
sudo "$project/scripts/verify-image.sh" "$raw" "$profile" "$assets" "$branch" \
    "$kernel_version" "$status" "$dtb" "$project/userpatches/overlay" \
    "$release" "$networking" | tee "$logs/image-verification.log"

stem="SV-33A6X_${raw##*/}"
stem=${stem%.img}_$profile
if [[ $image_type == server ]]; then
    stem=${stem}_server
fi
export LC_ALL=C
awk 'BEGIN { RS=""; FS="\n"; OFS="\t" }
    { package=version=arch=status="";
      for (i=1; i<=NF; i++) {
        if ($i ~ /^Package: /) package=substr($i,10);
        if ($i ~ /^Version: /) version=substr($i,10);
        if ($i ~ /^Architecture: /) arch=substr($i,15);
        if ($i ~ /^Status: /) status=substr($i,9);
      }
      if (status == "install ok installed") print package,version,arch;
    }' "$status" | sort > "$staging/packages.tsv"
test -s "$staging/packages.tsv"

{
    printf 'source_commit=%s\n' "$(git -C "$project" rev-parse HEAD)"
    printf 'armbian_commit=%s\n' "$upstream"
    printf 'armbian_cve_pin=%s\n' "$cve_commit"
    printf 'asset_commit=%s\n' "$(git -C "$assets" rev-parse HEAD)"
    printf 'release=%s\narchitecture=arm64\nboard=fe-som-rk3399\n' "$release"
    printf 'image_type=%s\nnetworking_stack=%s\n' "$image_type" "$networking"
    printf 'branch=%s\nrequested_kernel=%s\nboot_profile=%s\n' "$branch" "${kernel_version:-framework}" "$profile"
    printf 'source_dtb_sha256=%s\n' "$(sha256sum "$assets/rk3399-sv-33a6x.dtb" | cut -d ' ' -f 1)"
    printf 'dtb_sha256=%s\n' "$(sha256sum "$dtb" | cut -d ' ' -f 1)"
    printf 'raw_image_sha256=%s\n' "$(sha256sum "$raw" | cut -d ' ' -f 1)"
    printf 'runner_os=%s\nrunner_arch=%s\nrunner_image=%s\n' "${ImageOS:-local}" "$(uname -m)" "${ImageVersion:-unknown}"
    cat "$logs/image-verification.log"
} > "$staging/build-info.txt"
xz -T2 -6 --check=crc64 -c "$raw" > "$staging/$stem.img.xz"
xz -t "$staging/$stem.img.xz"
(
    cd "$staging"
    sha256sum -- *.img.xz packages.tsv build-info.txt > SHA256SUMS
    sha256sum -c SHA256SUMS
)
mv "$staging" "$project/dist/release"
