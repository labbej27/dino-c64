#!/usr/bin/env python3
"""Cartouche normale de 8 Ko : mkcrt.py rom.bin sortie.crt NOM"""
import struct, sys
rom = open(sys.argv[1], "rb").read()
assert len(rom) == 0x2000 and rom[4:9] == b"\xc3\xc2\xcd80"
# Type 0, EXROM actif (0), GAME inactif (1) : 8 Ko en $8000.
crt = (b"C64 CARTRIDGE   " + struct.pack(">IHHBB", 0x40, 0x0100, 0, 0, 1) + bytes(6)
       + sys.argv[3].upper().encode()[:32].ljust(32, b"\0")
       + b"CHIP" + struct.pack(">IHHHH", 0x2010, 0, 0, 0x8000, 0x2000) + rom)
open(sys.argv[2], "wb").write(crt)
print(f"{sys.argv[2]} : {len(crt)} octets, {len(rom.rstrip(bytes([255])))} utilisés sur 8192")
