# Dino pour Commodore 64

**[Jouer en ligne](https://labbej.eu/dino)** · **[Télécharger dino.crt](https://github.com/labbej27/dino-c64/releases/latest/download/dino.crt)** · [English below](#dino-for-the-commodore-64)

Le petit dino qui court, en cartouche de 8 Ko pour Commodore 64. C'est l'adaptation du jeu
[`dino_game`](https://github.com/fabio-d/minitel-native/tree/main/examples/dino_game) de
[minitel-native](https://github.com/fabio-d/minitel-native), écrit à l'origine pour le Minitel par
**Fabio D'Urso** et **Jean-François Geyelin**, avec des dessins de **Jean-François Geyelin** et **Maria Glukhova**.
Ce dépôt est un portage indépendant, sans lien officiel avec le projet d'origine.

| | |
|---|---|
| ![Accueil](docs/accueil.png) | ![En jeu](docs/jeu.png) |
| ![Saut](docs/saut.png) | ![Record](docs/fin.png) |

## Jouer

Lancez `dino.crt` sur un C64 Ultimate ou dans un émulateur comme VICE. C'est une cartouche
normale de 8 Ko (`.crt` de type 0).

| Action | Manette (port 1 ou 2) | Clavier |
|---|---|---|
| Commencer, rejouer | feu | Espace |
| Sauter | feu ou haut | Espace, curseur haut/bas ou ↑ |
| Pause | | RUN/STOP ou P |
| Reprendre | feu | RUN/STOP ou P |
| Menu (en pause ou en fin de partie) | | Q |

Le record reste en mémoire jusqu'à l'extinction ou la remise à zéro.

## Ce qui change par rapport à l'original

Le programme est réécrit en assembleur 6502. Les dessins, l'accélération, le saut, les collisions
au point près et les règles d'apparition des obstacles suivent l'original, sauf :

- couleurs, sons, sol plus riche et écran d'accueil recomposé (titre, 10 lignes de ciel en moins) ;
- textes en français, saut à la manette ou avec Espace ;
- obstacles collés limités selon la vitesse (2, puis 3, puis 4) : chaque groupe passe en un seul
  saut, ce que l'original ne garantit pas ;
- vitesse plafonnée à 15 points par image ;
- sur une machine à 60 Hz, une image sur six est sautée pour garder le rythme.

## Essais

| Machine | État |
|---|---|
| VICE 3.9, PAL et NTSC | Testé : une partie automatique compare chaque image aux règles d'origine |
| C64 Ultimate (PAL) | Testé |
| C64 d'origine | Pas encore essayé |

## Fabriquer

`make` demande [cc65](https://cc65.github.io/), Python 3 et Pillow. Pour les essais,
`tests/prepare-vice.sh` prépare VICE dans Docker (VICE et ses ROM sont téléchargés, ils ne sont pas
dans ce dépôt), puis `make essais`. `python3 tests/equite.py groupes` vérifie que tous les groupes
d'obstacles permis sont franchissables.

## Licence

[GNU LGPL version 3](COPYING.LESSER), comme le logiciel d'origine ; elle complète la
[GNU GPL version 3](COPYING). Les images du dossier `art/` viennent sans modification de minitel-native.

---

# Dino for the Commodore 64

**[Play online](https://labbej.eu/dino)** · **[Download dino.crt](https://github.com/labbej27/dino-c64/releases/latest/download/dino.crt)**

The little running dino, as an 8 KB Commodore 64 cartridge. This is a port of
[`dino_game`](https://github.com/fabio-d/minitel-native/tree/main/examples/dino_game) from
[minitel-native](https://github.com/fabio-d/minitel-native), originally written for the Minitel by
**Fabio D'Urso** and **Jean-François Geyelin**, with artwork by **Jean-François Geyelin** and **Maria Glukhova**.
It is an independent port, not affiliated with the original project.

## Playing

Run `dino.crt` on a C64 Ultimate or in an emulator such as VICE. It is a plain 8 KB cartridge
(`.crt` type 0). In-game text is in French.

| Action | Joystick (port 1 or 2) | Keyboard |
|---|---|---|
| Start, play again | fire | Space |
| Jump | fire or up | Space, cursor up/down or ↑ |
| Pause | | RUN/STOP or P |
| Resume | fire | RUN/STOP or P |
| Menu (when paused or after a game) | | Q |

The high score is kept until power-off or reset.

## Changes from the original

The program is rewritten in 6502 assembly. Artwork, acceleration, jump physics, pixel-perfect
collisions and obstacle spawning follow the original, except for:

- colours, sound, a richer ground and a rearranged title screen;
- French text, jumping with the joystick or Space;
- a speed-dependent limit on back-to-back obstacles (2, then 3, then 4), so every group can be
  cleared in a single jump, which the original does not guarantee;
- a top speed of 15 pixels per frame;
- one frame in six is skipped on 60 Hz machines to keep the same pace.

Tested in VICE 3.9 (PAL and NTSC) and on a C64 Ultimate (PAL). Not yet tried on an original C64.

## Building

`make` needs [cc65](https://cc65.github.io/), Python 3 and Pillow. `tests/prepare-vice.sh` sets up
VICE in Docker (VICE and its ROMs are downloaded, not included here), then run `make essais`.

## License

[GNU LGPL version 3](COPYING.LESSER), like the original software, which supplements the
[GNU GPL version 3](COPYING). The images in `art/` come unmodified from minitel-native.
