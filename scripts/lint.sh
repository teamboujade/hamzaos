#!/bin/bash
# HamzaOS - contrôles statiques locaux et CI : shellcheck, yamllint, XML, Python, SVG, UTF-8, sauts de ligne.
#   scripts/lint.sh
# Prérequis : shellcheck, yamllint, xmllint (libxml2-utils), python3.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

rc=0
step() { printf '\n== %s ==\n' "$*"; }
need() { command -v "$1" >/dev/null 2>&1 || { echo "Outil manquant : $1" >&2; exit 2; }; }
for t in shellcheck yamllint xmllint python3; do need "$t"; done

step "shellcheck (scripts, hooks, outils embarqués)"
mapfile -t sh_files < <(
    {
        find auto scripts config/hooks profiles -type f
        find config/includes.chroot_after_packages/usr/local -type f
    } | sort | while read -r f; do
        grep -Eq '^#!.*(bash|/sh)' <<< "$(head -n 1 "$f")" && echo "$f"
    done
)
shellcheck -x "${sh_files[@]}" && echo "OK : ${#sh_files[@]} scripts shell"  || rc=1

step "Python (compilation)"
mapfile -t py_files < <(
    find config/includes.chroot_after_packages/usr/local -type f | sort | while read -r f; do
        grep -q 'python3' <<< "$(head -n 1 "$f")" && echo "$f"
    done
)
for f in "${py_files[@]}"; do
    python3 - "$f" <<'PY' || rc=1
import ast
import sys

with open(sys.argv[1], encoding="utf-8") as handle:
    ast.parse(handle.read(), sys.argv[1])
PY
done
echo "OK : ${#py_files[@]} scripts Python"

step "yamllint (workflows, modèles d'issue)"
yamllint -c .yamllint.yml .github && echo "OK : YAML" || rc=1

step "XML et SVG (xfconf, wallpaper)"
mapfile -t xml_files < <(find config -type f \( -name '*.xml' -o -name '*.svg' \) | sort)
for f in "${xml_files[@]}"; do xmllint --noout "$f" || rc=1; done
echo "OK : ${#xml_files[@]} fichiers XML/SVG"

step "Fins de ligne et encodage"
bad=$(grep -rIl $'\r' --exclude-dir=.git --exclude='*.ps1' . || true)
if [ -n "$bad" ]; then echo "Fins de ligne CRLF interdites dans :"; echo "$bad"; rc=1; else echo "OK : LF partout (hors .ps1)"; fi
while IFS= read -r f; do
    if grep -qP '[^\x00-\x7F]' "$f"; then echo "Caractère non ASCII dans $f (PowerShell 5.1 lit mal l'UTF-8 sans BOM)"; rc=1; fi
done < <(find . -type f -name '*.ps1')

if [ "$rc" -eq 0 ]; then echo; echo "Tous les contrôles sont passés."; else echo; echo "Des contrôles ont échoué." >&2; fi
exit "$rc"
