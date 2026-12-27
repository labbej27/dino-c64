#!/bin/sh
# Essais dans VICE (image Docker dino-c64-vice), PAL et NTSC en parallèle.
cd "$(dirname "$0")/.."
essai() {
  d=build/captures-$(echo $1 | tr " " -); rm -rf "$d"; mkdir -p "$d"
  timeout 100 docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/j" -w /j dino-c64-vice \
    timeout 90 xvfb-run -a python3 tests/essai.py dino.crt build/dino.lbl "$d" $1 $2 > "$d/journal.txt" 2>&1
  code=$?; echo "== $1 : code $code"; tail -25 "$d/journal.txt"; return $code
}
[ "$2" = clavier ] || {
essai pal "${1:-3000}" & a=$!
essai ntsc "${1:-3000}" & b=$!
}
essai "pal clavier" "" & c=$!
essai "ntsc clavier" "" & d=$!
r=0; for p in $a $b $c $d; do wait $p || r=1; done
exit $r
