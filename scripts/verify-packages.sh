#!/bin/bash
# Vérifie que chaque paquet des listes OBLIGATOIRES existe dans l'index APT courant (trixie complet).
# À lancer dans le conteneur de build (voir ci-build.sh). Échoue avec la liste exacte des paquets absents.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

missing=0
total=0
while IFS= read -r list; do
    while IFS= read -r line; do
        pkg="${line%%#*}"
        pkg="$(printf '%s' "$pkg" | tr -d '[:space:]')"
        [ -n "$pkg" ] || continue
        total=$((total + 1))
        if ! apt-cache show --no-all-versions "$pkg" >/dev/null 2>&1; then
            echo "PAQUET INTROUVABLE : $pkg  (dans $list)" >&2
            missing=$((missing + 1))
        fi
    done < "$list"
done < <(find config/package-lists -name '*.list.chroot' ! -name '90-optional*' | sort)

if [ "$missing" -gt 0 ]; then
    echo "E: $missing paquet(s) obligatoire(s) introuvable(s) sur ${total} vérifiés." >&2
    echo "E: Corrigez le nom dans config/package-lists/ ou déplacez-le dans packages/optional.txt." >&2
    exit 1
fi
echo "I: ${total} paquets obligatoires vérifiés : tous présents dans trixie."
