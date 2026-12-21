#!/bin/bash
# HamzaOS - tests de démarrage QEMU de l'ISO (sans VirtualBox, utilisable en CI).
#   scripts/test-qemu.sh <iso> [kernel|uefi|bios|all] [délai_en_secondes]
# Modes :
#   kernel : démarre le noyau + initramfs de l'ISO (même initrd que sur clé USB), ajoute hamza.ci=1 ;
#            la session Xfce s'ouvre, hamza-selftest --ci s'exécute et écrit HAMZA-CI-RESULT sur le port série.
#   uefi   : démarre l'ISO via OVMF (UEFI) et prend des captures d'écran (menu GRUB puis bureau).
#   bios   : idem en BIOS (SeaBIOS + isolinux).
# Le verdict des modes uefi/bios est indicatif (pixels éclairés) : ouvrez les captures PNG. Le mode kernel est le test
# automatique de référence.
# Sorties dans out/qemu/ : serial-*.log, shot-*.png. Code retour 0 = test réussi.
set -Eeuo pipefail

ISO="${1:?Usage : test-qemu.sh image.iso [kernel|uefi|bios|all] [délai]}"
MODE="${2:-all}"
TIMEOUT="${3:-900}"
OUT="${HAMZA_QEMU_OUT:-out/qemu}"
RAM="${HAMZA_QEMU_RAM:-4096}"
CPUS="${HAMZA_QEMU_CPUS:-4}"
mkdir -p "$OUT"

ACCEL=(-accel "tcg,thread=multi")
CPU=(-cpu max)
if [ -w /dev/kvm ]; then
    ACCEL=(-accel kvm)
    CPU=(-cpu host)
    echo "I: KVM disponible : démarrage rapide"
else
    echo "W: pas de KVM : émulation TCG, le démarrage peut prendre 10 minutes ou plus"
fi

tmp="$(mktemp -d)"
QPID=""
cleanup() {
    if [ -n "$QPID" ]; then
        kill "$QPID" 2>/dev/null || true
    fi
    rm -rf "$tmp"
}
trap cleanup EXIT

monitor() { # socket commande
    python3 - "$1" "$2" <<'PY'
import socket
import sys
import time

sock = socket.socket(socket.AF_UNIX)
sock.connect(sys.argv[1])
sock.settimeout(5)
time.sleep(0.3)
sock.sendall((sys.argv[2] + "\n").encode())
time.sleep(1.5)
PY
}

ppm2png() { # entrée.ppm sortie.png -> affiche la part de pixels non sombres
    python3 - "$1" "$2" <<'PY'
import struct
import sys
import zlib

with open(sys.argv[1], "rb") as handle:
    data = handle.read()
parts = data.split(b"\n", 3)
width, height = (int(v) for v in parts[1].split())
pixels = parts[3]
rows = []
bright = 0
for y in range(height):
    row = pixels[y * width * 3:(y + 1) * width * 3]
    rows.append(b"\x00" + row)
    bright += sum(1 for i in range(0, len(row), 3 * 8) if max(row[i:i + 3]) > 48)
raw = b"".join(rows)

def chunk(tag, body):
    blob = tag + body
    return struct.pack(">I", len(body)) + blob + struct.pack(">I", zlib.crc32(blob) & 0xFFFFFFFF)

png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
with open(sys.argv[2], "wb") as handle:
    handle.write(png)
sampled = height * ((width + 7) // 8)
print(f"{100.0 * bright / max(sampled, 1):.1f}")
PY
}

list_iso() { xorriso -indev "$ISO" -find "$1" -type f 2>/dev/null | sed "s/^'//; s/'\$//"; }

test_kernel() {
    local serial="$OUT/serial-kernel.log"
    : > "$serial"
    local k i
    k="$(list_iso /live | grep -E '/live/vmlinuz' | head -n 1)"
    i="$(list_iso /live | grep -E '/live/initrd' | head -n 1)"
    if [ -z "$k" ] || [ -z "$i" ]; then
        echo "FAIL noyau/initrd introuvables dans l'ISO" >&2
        return 1
    fi
    xorriso -osirrox on -indev "$ISO" -extract "$k" "$tmp/vmlinuz" -extract "$i" "$tmp/initrd" >/dev/null 2>&1

    echo "I: [kernel] démarrage de $k (délai ${TIMEOUT}s)"
    qemu-system-x86_64 -machine q35 "${ACCEL[@]}" "${CPU[@]}" -m "$RAM" -smp "$CPUS" \
        -kernel "$tmp/vmlinuz" -initrd "$tmp/initrd" \
        -append "boot=live components username=hamza hostname=hamzaos locales=fr_FR.UTF-8 keyboard-layouts=fr timezone=Africa/Casablanca utc=no console=ttyS0,115200 hamza.ci=1" \
        -drive "file=$ISO,media=cdrom,format=raw,readonly=on" \
        -vga std -display none -serial "file:$serial" -monitor none -no-reboot -net none &
    QPID=$!

    local waited=0
    while [ "$waited" -lt "$TIMEOUT" ]; do
        if grep -q 'HAMZA-CI-RESULT' "$serial" 2>/dev/null; then break; fi
        kill -0 "$QPID" 2>/dev/null || break
        sleep 5
        waited=$((waited + 5))
    done
    kill "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=""

    grep -E 'HAMZA-CI|^\[(FAIL|WARN)\]|Bilan|OK=' "$serial" | tail -n 40 || true
    if grep -q 'HAMZA-CI-RESULT: PASS' "$serial"; then
        echo "OK  [kernel] auto-test réussi"
        return 0
    fi
    echo "FAIL [kernel] pas de verdict PASS (voir $serial)" >&2
    tail -n 40 "$serial" >&2 || true
    return 1
}

find_ovmf() {
    local c
    for c in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
        [ -f "$c" ] && { echo "$c"; return 0; }
    done
    return 1
}

test_screen() { # uefi|bios
    local kind="$1" sock="$tmp/mon-$1.sock" firmware=() code vars
    if [ "$kind" = "uefi" ]; then
        code="$(find_ovmf)" || { echo "FAIL OVMF introuvable (paquet ovmf)" >&2; return 1; }
        firmware=(-drive "if=pflash,format=raw,readonly=on,file=$code")
        vars="${code/CODE/VARS}"
        if [ -f "$vars" ] && [ "$vars" != "$code" ]; then
            cp "$vars" "$tmp/vars.fd"
            firmware+=(-drive "if=pflash,format=raw,file=$tmp/vars.fd")
        fi
    fi

    echo "I: [$kind] démarrage de l'ISO"
    qemu-system-x86_64 -machine q35 "${ACCEL[@]}" "${CPU[@]}" -m "$RAM" -smp "$CPUS" "${firmware[@]}" \
        -drive "file=$ISO,media=cdrom,format=raw,readonly=on" -boot d \
        -vga std -display none -serial "file:$OUT/serial-$kind.log" \
        -monitor "unix:$sock,server,nowait" -no-reboot -net none &
    QPID=$!

    sleep 25
    monitor "$sock" "screendump $tmp/a.ppm"
    local menu_pct desk_pct
    menu_pct="$(ppm2png "$tmp/a.ppm" "$OUT/shot-$kind-menu.png")"
    echo "I: [$kind] capture 1 (menu de démarrage) : ${menu_pct} % de pixels éclairés"

    local waited=25 step=30
    while [ "$waited" -lt "$TIMEOUT" ]; do
        sleep "$step"
        waited=$((waited + step))
        kill -0 "$QPID" 2>/dev/null || break
    done
    monitor "$sock" "screendump $tmp/b.ppm"
    desk_pct="$(ppm2png "$tmp/b.ppm" "$OUT/shot-$kind-desktop.png")"
    echo "I: [$kind] capture 2 (après ${waited}s) : ${desk_pct} % de pixels éclairés"
    kill "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
    QPID=""

    # Un écran entièrement noir = pas d'affichage. Le fond HamzaOS éclaire > 20 % des pixels.
    if awk -v m="$menu_pct" 'BEGIN {exit !(m > 0.2)}'; then
        echo "OK  [$kind] écran non noir au démarrage (verdict indicatif : regardez $OUT/shot-$kind-menu.png)"
    else
        echo "FAIL [$kind] écran noir au menu de démarrage" >&2
        return 1
    fi
    if awk -v d="$desk_pct" 'BEGIN {exit !(d > 20)}'; then
        echo "OK  [$kind] le bureau semble affiché (voir $OUT/shot-$kind-desktop.png)"
    else
        echo "WARN [$kind] bureau non détecté à ${waited}s : regardez la capture (TCG lent ?)" >&2
    fi
    return 0
}

rc=0
case "$MODE" in
    kernel) test_kernel || rc=1 ;;
    uefi)   test_screen uefi || rc=1 ;;
    bios)   test_screen bios || rc=1 ;;
    all)    test_kernel || rc=1; test_screen uefi || rc=1; test_screen bios || rc=1 ;;
    *)      echo "Mode inconnu : $MODE" >&2; exit 2 ;;
esac
cleanup
trap - EXIT
exit "$rc"
