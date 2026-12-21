#!/bin/bash
# Contrôle d'une ISO HamzaOS : taille, structure de démarrage (BIOS + UEFI), contenu critique du squashfs.
#   scripts/check-iso.sh hamzaos-1.0.0-AAAAMMJJ-amd64.iso
# Limite FAT32 : un fichier de 4 Gio ou plus ne tient pas sur une clé FAT32 (mode « ISO » de Rufus en UEFI).
set -Eeuo pipefail

ISO="${1:?Usage : check-iso.sh image.iso}"
TARGET_MIB="${HAMZA_TARGET_MIB:-3072}"
FAT32_LIMIT=$((4 * 1024 * 1024 * 1024))

fails=0
warns=0
report=""
ok()   { echo "[ OK ] $*";   report+="- ✅ $*"$'\n'; }
warn() { echo "[WARN] $*";   report+="- ⚠️ $*"$'\n'; warns=$((warns + 1)); }
fail() { echo "[FAIL] $*" >&2; report+="- ❌ $*"$'\n'; fails=$((fails + 1)); }

[ -f "$ISO" ] || { echo "ISO introuvable : $ISO" >&2; exit 1; }
for tool in xorriso unsquashfs; do
    command -v "$tool" >/dev/null 2>&1 || { echo "Outil manquant : $tool" >&2; exit 1; }
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

size="$(stat -c %s "$ISO")"
size_mib=$((size / 1048576))
if [ "$size_mib" -le "$TARGET_MIB" ]; then
    ok "Taille de l'ISO : ${size_mib} Mio (cible <= ${TARGET_MIB} Mio)"
else
    warn "Taille de l'ISO : ${size_mib} Mio, au-dessus de la cible ${TARGET_MIB} Mio"
fi

file_list="$(xorriso -indev "$ISO" -find / -type f 2>/dev/null | sed "s/^'//; s/'\$//")"
# expect <fail|warn> <regex> <message si présent> <message si absent>
expect() {
    if grep -Eq "$2" <<< "$file_list"; then
        ok "$3"
    elif [ "$1" = "fail" ]; then
        fail "$4"
    else
        warn "$4"
    fi
}

expect fail '^/live/vmlinuz'             "Noyau /live/vmlinuz*"              "Noyau absent de /live"
expect fail '^/live/initrd'              "Initramfs /live/initrd*"           "Initramfs absent de /live"
expect fail '^/live/filesystem.squashfs' "Système /live/filesystem.squashfs" "filesystem.squashfs absent"
expect fail '^/EFI/(boot|BOOT)/boot(x64|X64)\.(efi|EFI)' "Démarrage UEFI /EFI/boot/bootx64.efi" "bootx64.efi absent : pas de démarrage UEFI"
expect fail '^/boot/grub/grub.cfg'       "Configuration GRUB"                "grub.cfg absent"
expect warn '^/isolinux/isolinux.bin'    "Démarrage BIOS (isolinux)"         "isolinux.bin absent : démarrage BIOS/Legacy indisponible"
expect warn '^/LISEZMOI.txt'             "LISEZMOI.txt à la racine"          "LISEZMOI.txt absent"
expect warn '^/EFI/(boot|BOOT)/(shim|grub)' "Chaîne Secure Boot (shim/grub) présente" "Pas de shim/grub signé : Secure Boot devra être désactivé"

if command -v fdisk >/dev/null 2>&1; then
    part_table="$(fdisk -l "$ISO" 2>/dev/null || true)"
    if grep -qi 'EFI' <<< "$part_table"; then
        ok "Table de partitions hybride avec partition EFI (dd / Rufus mode DD)"
    else
        warn "Aucune partition EFI visible : l'ISO ne démarrera en UEFI qu'en mode ISO de Rufus"
    fi
fi

xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$tmp/fs.squashfs" >/dev/null 2>&1 || true
if [ -f "$tmp/fs.squashfs" ]; then
    sq_size="$(stat -c %s "$tmp/fs.squashfs")"
    if [ "$sq_size" -lt "$FAT32_LIMIT" ]; then
        ok "filesystem.squashfs : $((sq_size / 1048576)) Mio (< 4 Gio : compatible FAT32 / mode ISO de Rufus)"
    else
        fail "filesystem.squashfs : $((sq_size / 1048576)) Mio (>= 4 Gio) : impossible en FAT32, réduisez les paquets"
    fi

    unsquashfs -l "$tmp/fs.squashfs" > "$tmp/list.txt" 2>/dev/null
    need() { # description, regex
        if grep -Eq "$2" "$tmp/list.txt"; then ok "Contenu : $1"; else fail "Contenu manquant : $1"; fi
    }
    need "pilote graphique Intel (i915)"           'lib/modules/[^/]+/.*/i915/i915\.ko'
    need "firmware GPU Intel (i915 : GuC/HuC)"      'lib/firmware/i915/'
    need "firmware Wi-Fi Intel (iwlwifi)"           'lib/firmware/iwlwifi-'
    need "firmware Wi-Fi Realtek (rtw/rtl)"         'lib/firmware/(rtw8|rtlwifi|rtl_bt)'
    if [ "${HAMZA_GPU:-intel}" = "nvidia" ]; then
        need "module noyau NVIDIA compilé (DKMS)"   'lib/modules/[^/]+/.*nvidia(-current)?\.ko'
        need "pilote NVIDIA (nvidia-smi)"           'usr/bin/nvidia-smi'
        need "configuration PRIME offload"          'etc/X11/xorg.conf.d/20-hamza-prime-offload.conf'
    fi
    need "règle de protection Windows (udev)"       'etc/udev/rules.d/90-hamza-windows-guard.rules'
    need "fond d'écran HamzaOS"                     'usr/share/backgrounds/hamza/hamza.png'
    need "hamza-selftest"                           'usr/local/bin/hamza-selftest'
    need "prime-run"                                'usr/local/bin/prime-run'
    need "Firefox ESR"                              'usr/bin/firefox-esr'
    need "NetworkManager"                           'usr/sbin/NetworkManager'
    need "Java (OpenJDK)"                           'usr/lib/jvm/'
    need "Xfce (xfce4-session)"                     'usr/bin/xfce4-session'
    need "LightDM"                                  'usr/sbin/lightdm'
else
    fail "Impossible d'extraire filesystem.squashfs de l'ISO"
fi

echo
echo "Bilan : ${fails} échec(s), ${warns} avertissement(s)"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
        echo "### Contrôle de l'ISO"
        echo
        echo "\`$(basename "$ISO")\` - ${size_mib} Mio - sha256 \`$(sha256sum "$ISO" | cut -d' ' -f1)\`"
        echo
        printf '%s' "$report"
    } >> "$GITHUB_STEP_SUMMARY"
fi
[ "$fails" -eq 0 ]
