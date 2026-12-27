#!/bin/sh
# Fabrique l'image Docker « dino-c64-vice » (VICE et ses ROM) pour les essais.
set -e
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; cd "$d"
curl -fsSL -o vice.tgz https://sourceforge.net/projects/vice-emu/files/releases/vice-3.10.tar.gz/download
curl -fsSO "https://deb.debian.org/debian/pool/contrib/v/vice/vice_3.9+dfsg-1+b1_amd64.deb"
mkdir roms; tar xzf vice.tgz -C roms --strip-components=2 --wildcards '*/data/C64' '*/data/DRIVES'
cat > Dockerfile <<'D'
FROM debian:sid-slim
COPY vice_3.9+dfsg-1+b1_amd64.deb /tmp/v.deb
RUN apt-get update && apt-get install -y --no-install-recommends /tmp/v.deb xvfb xdotool xauth python3-minimal python3-pil && rm -rf /var/lib/apt/lists
COPY roms/ /usr/share/vice/
D
docker build -t dino-c64-vice .
