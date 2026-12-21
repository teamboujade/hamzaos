#!/bin/bash
# HamzaOS - build de l'ISO. À exécuter DANS un conteneur debian:trixie lancé avec --privileged.
#   docker run --rm --privileged -v "$PWD:/src" debian:trixie bash /src/scripts/ci-build.sh
# Variables : HAMZA_MIRROR, HAMZA_SECURITY_MIRROR, HAMZA_BUILD_ID (défaut : date du jour),
#             HAMZA_GPU (intel par défaut, ou nvidia), HAMZA_SRC (/src), HAMZA_BUILD (/build), HAMZA_OUT (/src/out).
set -Eeuo pipefail

SRC="${HAMZA_SRC:-/src}"
BUILD="${HAMZA_BUILD:-/build}"
OUT="${HAMZA_OUT:-$SRC/out}"
MIRROR="${HAMZA_MIRROR:-http://deb.debian.org/debian/}"
SECURITY_MIRROR="${HAMZA_SECURITY_MIRROR:-http://deb.debian.org/debian-security/}"
GPU_PROFILE="${HAMZA_GPU:-intel}"
export HAMZA_MIRROR="$MIRROR" HAMZA_SECURITY_MIRROR="$SECURITY_MIRROR" HAMZA_GPU="$GPU_PROFILE"
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8

mkdir -p "$OUT"

finish() {
    local rc=$?
    if [ -f "$BUILD/build.log" ]; then
        xz -T0 -6 -c "$BUILD/build.log" > "$OUT/build.log.xz" || true
        tail -n 120 "$BUILD/build.log" > "$OUT/build-tail.log" || true
    fi
    chmod -R a+rX "$OUT" || true
    if [ "$rc" -ne 0 ]; then
        echo "::error::Le build HamzaOS a échoué (code $rc). Voir build.log.xz / build-tail.log dans les artefacts."
    fi
    exit "$rc"
}
trap finish EXIT

echo "::group::Dépendances de build (live-build et outils d'image)"
cat > /etc/apt/sources.list.d/debian.sources <<SRC_EOF
Types: deb
URIs: ${MIRROR}
Suites: trixie trixie-updates
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

Types: deb
URIs: ${SECURITY_MIRROR}
Suites: trixie-security
Components: main contrib non-free non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
SRC_EOF
apt-get update
apt-get install -y --no-install-recommends \
    live-build debootstrap squashfs-tools xorriso mtools dosfstools \
    isolinux syslinux syslinux-common syslinux-utils \
    grub-common grub-pc-bin grub-efi-amd64-bin grub-efi-amd64-signed shim-signed \
    cpio file gnupg xz-utils zstd rsync git procps kmod apt-utils ca-certificates fdisk
echo "::endgroup::"

echo "::group::Préparation de l'arbre de build"
rsync -a --delete --exclude '/out' --exclude '/.git' --exclude '/chroot' --exclude '/binary' --exclude '/cache' "$SRC"/ "$BUILD"/
cd "$BUILD"
# Copier-coller depuis Windows : on normalise les fins de ligne et on rétablit les bits d'exécution.
find auto scripts config packages profiles VERSION -type f -exec sed -i 's/\r$//' {} +
case "$GPU_PROFILE" in
    intel)  ;;
    nvidia) cp -a profiles/nvidia/config/. config/ ;;
    *)      echo "HAMZA_GPU doit valoir intel ou nvidia (reçu : $GPU_PROFILE)" >&2; exit 2 ;;
esac
chmod +x auto/* scripts/*.sh config/hooks/live/* profiles/nvidia/config/hooks/live/* config/includes.chroot_after_packages/usr/local/bin/* config/includes.chroot_after_packages/usr/local/sbin/*
VERSION="$(cat VERSION)"
BUILD_ID="${HAMZA_BUILD_ID:-$(date +%Y%m%d)}"
echo "HamzaOS ${VERSION} - profil GPU ${GPU_PROFILE} - build ${BUILD_ID} - live-build $(dpkg-query -W -f='${Version}' live-build)"
echo "::endgroup::"

echo "::group::Vérification des paquets"
./scripts/verify-packages.sh
./scripts/resolve-optional-packages.sh
echo "::endgroup::"

echo "::group::lb config"
lb config
echo "::endgroup::"

echo "::group::lb build (20 à 60 minutes)"
lb build
echo "::endgroup::"

ISO_SRC="$(find . -maxdepth 1 -name '*.iso' | head -n 1)"
[ -n "$ISO_SRC" ] || { echo "Aucune ISO produite par live-build" >&2; exit 1; }
if [ "$GPU_PROFILE" = "nvidia" ]; then
    ISO_NAME="hamzaos-${VERSION}-nvidia-${BUILD_ID}-amd64.iso"
else
    ISO_NAME="hamzaos-${VERSION}-${BUILD_ID}-amd64.iso"
fi
cp "$ISO_SRC" "$OUT/$ISO_NAME"
( cd "$OUT" && sha256sum "$ISO_NAME" > SHA256SUMS )

echo "::group::Contrôle de l'ISO"
./scripts/check-iso.sh "$OUT/$ISO_NAME"
echo "::endgroup::"

echo "ISO : $OUT/$ISO_NAME"
