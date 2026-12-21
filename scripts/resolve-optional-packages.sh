#!/bin/bash
# Génère config/package-lists/90-optional.list.chroot : uniquement les paquets de packages/optional.txt
# qui existent réellement dans Debian trixie. Un paquet absent est ignoré (avertissement), jamais bloquant.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

OUT=config/package-lists/90-optional.list.chroot
: > "$OUT"
kept=0
skipped=0
while IFS= read -r line; do
    pkg="${line%%#*}"
    pkg="$(printf '%s' "$pkg" | tr -d '[:space:]')"
    [ -n "$pkg" ] || continue
    if apt-cache show --no-all-versions "$pkg" >/dev/null 2>&1; then
        echo "$pkg" >> "$OUT"
        kept=$((kept + 1))
    else
        echo "W: paquet facultatif absent de trixie, ignoré : $pkg" >&2
        skipped=$((skipped + 1))
    fi
done < packages/optional.txt
echo "I: paquets facultatifs retenus : ${kept}, ignorés : ${skipped}"
