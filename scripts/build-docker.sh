#!/bin/bash
# HamzaOS - build local de l'ISO dans Docker (Linux, ou WSL2 sous Windows avec Docker Desktop).
#   scripts/build-docker.sh
# Nécessite ~25 Go libres. Résultat dans out/. Même procédure que GitHub Actions.
set -Eeuo pipefail
cd "$(dirname "$0")/.."

command -v docker >/dev/null 2>&1 || { echo "Docker est requis (https://docs.docker.com/get-docker/)" >&2; exit 1; }
mkdir -p out
docker run --rm --privileged \
    -v "$PWD:/src" \
    -e HAMZA_MIRROR -e HAMZA_SECURITY_MIRROR -e HAMZA_BUILD_ID \
    debian:trixie bash /src/scripts/ci-build.sh
ls -lh out/*.iso
