; Dino pour Commodore 64, cartouche de 8 Ko.
;
; D'après le jeu « dino_game » de minitel-native
;   programme : Fabio D'Urso, Jean-François Geyelin
;   dessins   : Jean-François Geyelin, Maria Glukhova
; Réécrit pour le C64 en décembre 2026 (labbej27) ; liste des changements : README.md.
; Licence LGPL version 3, comme l'original (voir COPYING.LESSER et COPYING).
;
; Les positions et vitesses horizontales sont en 1/16 de point, une étape de
; jeu par image (50 Hz), avec les constantes de l'original.
        .setcpu "6502"

; --- Mémoire vidéo : banque 1 du VIC ($4000-$7FFF)
ECRAN    = $4000
ECRAN2   = $4400                ; couleurs de l'accueil (mode bitmap)
CARS     = $4800                ; jeu de caractères
SPRITES  = $5000
BITMAP   = $6000
COULEURS = $D800
C_SOL    = 64                   ; caractères du sol (16)
C_DECOR  = 80
C_GRAND  = 128                  ; lettres doubles
SPR0     = (SPRITES - ECRAN) / 64

LIGNE_SOL = 21                  ; rangée de la surface
DINO_X    = 80
SOL_Y     = 50 + LIGNE_SOL * 8 - 20     ; registre Y d'un sprite posé au sol

; Touches (octet « touches »)
T_SAUT  = $01
T_PAUSE = $02
T_QUIT  = $04
T_FEU   = $08                   ; espace ou feu : commencer, rejouer

NB_ENNEMIS = 7
RIEN = 0
CACTUS = 1
OISEAU = 2
ROCHER1 = 3
ROCHER2 = 4

DX_DEPART = 24                  ; 1,5 point par image
DX_MAX    = 240                 ; 15 points par image
GROUPE_3  = 72                  ; 3 obstacles collés dès 4,5 points par image
GROUPE_4  = 164                 ; 4 dès 10,25, jamais plus
ELAN      = 96                  ; saut : 6 points par image
GRAVITE   = 8

        .zeropage
ptr:    .res 2
dst:    .res 2
tmp:    .res 1
tmp2:   .res 1
tmp3:   .res 1
cpt:    .res 1
touches: .res 1
avant:  .res 1                  ; touches de la lecture précédente
neuves: .res 1                  ; touches qui viennent d'être enfoncées
hasard: .res 2
ntsc:   .res 1                  ; 0 = PAL, sinon compteur d'images 1-6
images: .res 1
dx:     .res 1
y_pos:  .res 2
y_vit:  .res 2
haut:   .res 1                  ; partie entière de y_pos (0-39)
anim:   .res 1
sol_x:  .res 2
dist_e: .res 2                  ; distance avant le prochain ennemi
dist_r: .res 2                  ; distance avant le prochain rocher
accu:   .res 1
choc:   .res 1
serie:  .res 1                  ; obstacles collés dans le groupe en cours
decal:  .res 1
gauche: .res 1                  ; image de l'ennemi décalée, 2 octets
droite: .res 1
son_saut: .res 1
son_cent: .res 1
grand:  .res 1                  ; prochain caractère de lettre double

        .bss
sol_table: .res 192             ; 3 bandes x 8 décalages x 8 octets
        .align 256
e_type: .res NB_ENNEMIS
e_lo:   .res NB_ENNEMIS
e_hi:   .res NB_ENNEMIS
e_rang: .res NB_ENNEMIS
score:  .res 5                  ; chiffres affichables, poids fort d'abord
record: .res 5
spr_x:  .res 8                  ; registres préparés pendant l'image
spr_y:  .res 8
spr_p:  .res 8
spr_c:  .res 8
spr_h:  .res 1
spr_on: .res 1

        .macro ptrset adr, val
        lda #<(val)
        sta adr
        lda #>(val)
        sta adr+1
        .endmacro

        .segment "ROML"
        .word demarre, nmi_rom
        .byte $C3, $C2, $CD, $38, $30   ; signature CBM80

nmi_rom:                        ; RESTORE tout au début : le KERNAL a empilé Y, X, A
        pla
        tay
        pla
        tax
        pla
nmi:    rti

demarre:
        sei
        cld
        ldx #$FF
        txs
        stx $D016
        jsr $FDA3               ; IOINIT : CIA, SID, $01
        sei
        lda #$7F
        sta $DC0D               ; aucune interruption : on suit le balayage
        sta $DD0D
        lda $DC0D
        lda $DD0D
        lda #<nmi               ; RESTORE sans effet
        sta $0318
        lda #>nmi
        sta $0319
        lda #0
        sta $D011               ; écran éteint pendant la préparation
        sta $D015
        sta $D01A
        sta $D020
        sta $D021
        sta $D01B
        sta $D01C
        sta $D01D
        ldx #$02                ; variables à zéro
@zp:    sta $00,x
        inx
        bne @zp
@bss:   sta $0800,x
        sta $0900,x
        inx
        bne @bss
        lda #$FF
        sta $D017               ; sprites deux fois plus hauts
        lda $DD02
        ora #$03
        sta $DD02
        lda $DD00
        and #$FC
        ora #$02                ; VIC en $4000
        sta $DD00
        lda #$C8
        sta $D016
        lda #$A5
        sta hasard
        sta hasard+1
        ldx #4
        lda #'0'
@rec:   sta record,x
        dex
        bpl @rec
        jsr detecte_ntsc
        jsr copie_cars
        jsr prepare_sprites
        jsr prepare_sol
        jsr decode_accueil
        jsr son_init

; ---------------------------------------------------------------- Accueil
accueil_ecran:
        jsr attend_image
        lda #0
        sta $D015
        sta $D011
        jsr affiche_record
        jsr attend_image
        lda #$18                ; bitmap $6000, couleurs $4400
        sta $D018
        lda #$3B
        sta $D011
@boucle:
        jsr attend_image
        jsr hasard8
        inc images
        lda images              ; invite clignotante
        and #$20
        beq @clair
        lda #$00
        beq @met
@clair: lda #$10
@met:   ldx #23
@inv:   sta ECRAN2 + 8*40 + 8,x
        dex
        bpl @inv
        jsr lit_touches
        lda neuves
        and #T_FEU
        beq @boucle

; ---------------------------------------------------------------- Partie
nouvelle_partie:
        jsr attend_relache
        jsr attend_image
        lda #0
        sta $D011
        sta $D015
        jsr prepare_partie
        jsr attend_image
        lda #$02                ; écran $4000, caractères $4800
        sta $D018
        lda #$1B
        sta $D011

boucle_jeu:
        jsr attend_image
        jsr montre_sprites      ; dans le retour de balayage
        jsr dessine_sol
        jsr affiche_score
fin_affichage:
        jsr joue_sons
        jsr teste_chocs
        jsr apparitions
        jsr avance
        jsr marque
        lda choc
        beq @vivant
        jmp fin_partie
@vivant:
        lda haut
        eor hasard
        sta hasard
        jsr lit_touches
        lda touches
        and #T_SAUT
        beq @pas_saut
        lda y_pos
        ora y_pos+1
        bne @pas_pause
        lda #ELAN
        sta y_vit
        lda #0
        sta y_vit+1
        lda #1
        sta son_saut
        bne @pas_pause
@pas_saut:
        lda neuves
        and #T_PAUSE
        beq @pas_pause
        jsr pause
        bcc @pas_pause
        jmp accueil_ecran
@pas_pause:
        jsr physique
        jsr prepare_images
fin_etape:
        jmp boucle_jeu

; y += vy ; au sol : y = vy = 0 et les pattes avancent ; vy -= g
physique:
        clc
        lda y_pos
        adc y_vit
        sta y_pos
        lda y_pos+1
        adc y_vit+1
        sta y_pos+1
        bpl @vole
        lda #0
        sta y_pos
        sta y_pos+1
        sta y_vit
        sta y_vit+1
        clc
        lda anim
        adc dx
        sta anim
@vole:  sec
        lda y_vit
        sbc #GRAVITE
        sta y_vit
        bcs @ok
        dec y_vit+1
@ok:    lda y_pos+1             ; partie entière
        sta tmp
        lda y_pos
        ldx #4
@div:   lsr tmp
        ror
        dex
        bne @div
        sta haut
        rts

; ---------------------------------------------------------------- Fin de partie
fin_partie:
        jsr affiche_score
        lda #10                 ; le dino rougit
        sta $D027
        jsr son_choc
        ldx #0                  ; record battu ?
@cmp:   lda record,x
        cmp score,x
        bcc @battu
        bne @perdu
        inx
        cpx #5
        bne @cmp
@perdu: ptrset ptr, t_perdu
        ldx #11
        bne @titre
@battu: ldx #4
@cop:   lda score,x
        sta record,x
        sta ECRAN + 7,x
        dex
        bpl @cop
        ptrset ptr, t_record
        ldx #12
@titre: jsr grand_texte
        jsr aide_fin
        lda #25                 ; une demi-seconde sans rejouer par mégarde
        sta cpt
@tempo: jsr attend_image
        jsr joue_sons
        dec cpt
        bne @tempo
        jsr attend_relache
@choix: jsr attend_image
        jsr joue_sons
        jsr hasard8
        jsr lit_touches
        lda neuves
        and #T_QUIT
        beq @pas_menu
        jmp accueil_ecran
@pas_menu:
        lda neuves
        and #T_FEU
        beq @choix
        jmp nouvelle_partie

; Pause : retour avec C=1 pour revenir à l'accueil.
pause:
        jsr son_muet
        ptrset ptr, t_pause
        ldx #15
        jsr grand_texte
        ptrset ptr, t_aide_pause
        jsr bas_ecran
@att:   jsr attend_image
        jsr lit_touches
        lda neuves
        and #T_QUIT
        bne @menu
        lda neuves
        and #T_PAUSE | T_FEU
        beq @att
        jsr attend_relache
        ldx #79                 ; efface les textes
        lda #' '
@eff:   sta ECRAN + 10*40,x
        dex
        bpl @eff
        ldx #39
@eff2:  sta ECRAN + 24*40,x
        dex
        bpl @eff2
        clc
        rts
@menu:  sec
        rts

; ---------------------------------------------------------------- Mise en place
prepare_partie:
        ldx #0
        lda #' '
@vide:  sta ECRAN,x
        sta ECRAN+$100,x
        sta ECRAN+$200,x
        sta ECRAN+$2E8,x
        inx
        bne @vide
        lda #1
@coul:  sta COULEURS,x
        sta COULEURS+$100,x
        sta COULEURS+$200,x
        sta COULEURS+$2E8,x
        inx
        bne @coul
        jsr pose_decor
        ldx #39                 ; trois rangées de sol
@sol:   txa
        and #7
        ora #C_SOL
        sta ECRAN + LIGNE_SOL*40,x
        ora #8
        sta ECRAN + (LIGNE_SOL+1)*40,x
        txa
        clc
        adc #3
        and #7
        ora #C_SOL + 8
        sta ECRAN + (LIGNE_SOL+2)*40,x
        lda #8
        sta COULEURS + LIGNE_SOL*40,x
        lda #9
        sta COULEURS + (LIGNE_SOL+1)*40,x
        sta COULEURS + (LIGNE_SOL+2)*40,x
        dex
        bpl @sol
        ldx #5                  ; bandeau du haut
@t1:    lda t_haut,x
        and #$3F
        sta ECRAN,x
        lda #15
        sta COULEURS,x
        sta COULEURS+28,x
        dex
        bpl @t1
        ldx #4
@t2:    lda t_haut+7,x
        and #$3F
        sta ECRAN+29,x
        lda record,x
        sta ECRAN+7,x
        lda #'0'
        sta score,x
        dex
        bpl @t2
        ldx #NB_ENNEMIS-1
        lda #RIEN
@enn:   sta e_type,x
        dex
        bpl @enn
        ldx #dist_r + 1 - y_pos ; état du jeu à zéro
@etat:  sta y_pos,x
        dex
        bpl @etat
        sta accu
        sta choc
        sta son_saut
        sta son_cent
        lda #DX_DEPART
        sta dx
        jsr prepare_images
        jsr affiche_score
        jmp dessine_sol

pose_decor:
        ptrset ptr, decor_runs
@suite: ldy #0
        lda (ptr),y
        bmi @fin
        pha
        ora #>ECRAN
        sta dst+1
        iny
        lda (ptr),y
        sta dst
        sta tmp2
        pla
        ora #>COULEURS
        sta tmp3
        iny
        lda (ptr),y
        sta cpt
        iny
        lda (ptr),y
        sta tmp
        lda ptr
        clc
        adc #4
        sta ptr
        bcc @c1
        inc ptr+1
@c1:    ldy cpt
        dey
@case:  lda (ptr),y
        sta (dst),y
        dey
        bpl @case
        lda tmp3
        sta dst+1
        ldy cpt
        dey
        lda tmp
@cl:    sta (dst),y
        dey
        bpl @cl
        lda ptr
        clc
        adc cpt
        sta ptr
        bcc @suite
        inc ptr+1
        bne @suite
@fin:   rts

copie_cars:
        lda #$33                ; le générateur de caractères apparaît en $D000
        sta $01
        ldx #0
@rom:   lda $D000,x
        sta CARS,x
        lda $D100,x
        sta CARS+$100,x
        inx
        bne @rom
        lda #$37
        sta $01
@dec:   lda decor_chars,x
        sta CARS + C_DECOR*8,x
        inx
        bne @dec
@dec2:  lda decor_chars+$100,x
        sta CARS + C_DECOR*8 + $100,x
        inx
        cpx #<(DECOR_BYTES - $100)
        bne @dec2
        ldx #127                ; sol : vide, avec un trait plein en haut
        lda #0
@sol:   sta CARS + C_SOL*8,x
        dex
        bpl @sol
        lda #$FF
        ldx #56
@trait: sta CARS + C_SOL*8,x
        sta CARS + C_SOL*8 + 1,x
        pha
        txa
        sec
        sbc #8
        tax
        pla
        bcs @trait
        rts
        .assert DECOR_BYTES > $100 && DECOR_BYTES < $180, error, "taille du décor"

prepare_sprites:
        ldx #0
        txa
@vide:  sta SPRITES,x
        sta SPRITES+$100,x
        inx
        bne @vide
        ldy #0                  ; dino : 2 octets utiles sur 3
@dino:  lda art_dino1,x
        sta SPRITES,y
        lda art_dino2,x
        sta SPRITES+64,y
        inx
        iny
        lda art_dino1,x
        sta SPRITES,y
        lda art_dino2,x
        sta SPRITES+64,y
        inx
        iny
        iny
        cpx #20
        bne @dino
        ldx #0
        ldy #0
@autre: lda art_cactus,x
        sta SPRITES+2*64,y
        lda art_bird1,x
        sta SPRITES+3*64,y
        lda art_bird2,x
        sta SPRITES+4*64,y
        lda art_rock1,x
        sta SPRITES+5*64,y
        lda art_rock2,x
        sta SPRITES+6*64,y
        iny
        iny
        iny
        inx
        cpx #10
        bne @autre
        rts

; Les 8 décalages de chaque bande de cailloux, calculés une fois pour toutes.
prepare_sol:
        ldx #23                 ; décalage 0 des trois bandes
@b0:    txa
        and #7
        sta tmp
        txa
        and #$18
        asl
        asl
        asl                     ; bande * 64
        ora tmp
        tay
        lda sol_bande0,x
        sta sol_table,y
        dex
        bpl @b0
        ldx #0                  ; décalage n+1 = décalage n tourné à gauche
@dec:   txa
        and #$38
        cmp #$38
        beq @saute
        lda sol_table,x
        sta tmp
        txa                     ; octet suivant dans l'anneau de 8
        and #$F8
        sta tmp2
        txa
        clc
        adc #1
        and #7
        ora tmp2
        tay
        lda sol_table,y
        asl                     ; C = premier point de l'octet suivant
        lda tmp
        rol
        sta sol_table+8,x
@saute: inx
        cpx #192
        bne @dec
        rts

; Accueil : 160x100 points, doublés dans les deux sens.
decode_accueil:
        ptrset ptr, accueil
        ptrset dst, BITMAP
        lda #25
        sta cpt
@rangee:
        ldx #0                  ; X = ligne dans la rangée de caractères : 0,2,4,6
@ligne: lda dst
        pha
        lda dst+1
        pha
        txa
        clc
        adc dst
        sta dst
        bcc @o
        inc dst+1
@o:     lda #20
        sta tmp
@octet: ldy #0
        lda (ptr),y
        sta tmp2
        inc ptr
        bne @p
        inc ptr+1
@p:     stx tmp3
        lsr
        lsr
        lsr
        lsr
        tax
        lda double,x
        sta (dst),y
        iny
        sta (dst),y
        lda tmp2
        and #$0F
        tax
        lda double,x
        ldy #8
        sta (dst),y
        iny
        sta (dst),y
        ldx tmp3
        clc
        lda dst
        adc #16
        sta dst
        bcc @q
        inc dst+1
@q:     dec tmp
        bne @octet
        pla
        sta dst+1
        pla
        sta dst
        inx
        inx
        cpx #8
        bne @ligne
        clc
        lda dst
        adc #<320
        sta dst
        lda dst+1
        adc #>320
        sta dst+1
        dec cpt
        bne @rangee

        ptrset ptr, accueil_couleurs
        ptrset dst, ECRAN2
@coul:  ldy #0
        lda (ptr),y
        beq @textes
        sta tmp
        iny
        lda (ptr),y
        dey
@c2:    sta (dst),y
        iny
        cpy tmp
        bne @c2
        clc
        lda dst
        adc tmp
        sta dst
        bcc @c3
        inc dst+1
@c3:    clc
        lda ptr
        adc #2
        sta ptr
        bcc @coul
        inc ptr+1
        bne @coul
@textes:
        ptrset ptr, t_invite
        ptrset dst, BITMAP + 8*320 + 8*8
        jsr texte_bitmap
        ptrset ptr, t_auteurs
        ptrset dst, BITMAP + 12*320 + 2*8
        jmp texte_bitmap

affiche_record:                 ; « RECORD 00000 » sur l'accueil
        ptrset ptr, t_haut
        ptrset dst, BITMAP + 9*320 + 14*8
        ldx #7
        jsr texte_bitmap2
        ptrset ptr, record
        ldx #5
        bne texte_bitmap2

; Texte (ptr), terminé par 0, dans le bitmap (dst)
texte_bitmap:
        ldx #40
texte_bitmap2:                  ; au plus X caractères
        stx cpt
        lda ptr
        sta tmp
        lda ptr+1
        sta tmp2
        lda #0
        sta tmp3
@car:   lda tmp
        sta ptr
        lda tmp2
        sta ptr+1
        ldy tmp3
        lda (ptr),y
        beq @fin
        jsr adresse_glyphe
        ldy #7
@l:     lda (ptr),y
        sta (dst),y
        dey
        bpl @l
        clc
        lda dst
        adc #8
        sta dst
        bcc @s
        inc dst+1
@s:     inc tmp3
        dec cpt
        bne @car
@fin:   rts

adresse_glyphe:                 ; A = caractère ASCII -> ptr = son dessin
        and #$3F
        ldy #0
        sty ptr+1
        asl
        asl
        asl
        rol ptr+1
        sta ptr
        lda ptr+1
        ora #>CARS
        sta ptr+1
        rts

; Texte (ptr) en lettres doubles, rangées 10 et 11, à partir de la colonne X
grand_texte:
        lda ptr
        sta tmp
        lda ptr+1
        sta tmp2
        lda #C_GRAND
        sta grand
        ptrset dst, CARS + C_GRAND*8
        lda #0
        sta tmp3
@car:   lda tmp
        sta ptr
        lda tmp2
        sta ptr+1
        ldy tmp3
        lda (ptr),y
        beq @fin
        jsr adresse_glyphe
        lda grand
        sta ECRAN + 10*40,x
        clc
        adc #1
        sta ECRAN + 11*40,x
        adc #1
        sta ECRAN + 10*40 + 1,x
        adc #1
        sta ECRAN + 11*40 + 1,x
        adc #1
        sta grand
        lda #1
        sta COULEURS + 10*40,x
        sta COULEURS + 10*40 + 1,x
        sta COULEURS + 11*40,x
        sta COULEURS + 11*40 + 1,x
        inx
        inx
        stx cpt
        ldx #0                  ; moitié gauche (16 lignes) puis droite
@moitie:
        ldy #0
@lig:   lda (ptr),y
        cpx #0
        bne @dr
        lsr
        lsr
        lsr
        lsr
@dr:    and #$0F
        stx decal
        tax
        lda double,x
        ldx decal
        pha
        tya
        sta gauche
        asl
        tay
        pla
        sta (dst),y
        iny
        sta (dst),y
        ldy gauche
        iny
        cpy #8
        bne @lig
        clc
        lda dst
        adc #16
        sta dst
        bcc @d
        inc dst+1
@d:     inx
        cpx #2
        bne @moitie
        ldx cpt
        inc tmp3
        bne @car
@fin:   rts

double: .byte $00,$03,$0C,$0F,$30,$33,$3C,$3F,$C0,$C3,$CC,$CF,$F0,$F3,$FC,$FF

aide_fin:
        ptrset ptr, t_aide_fin
bas_ecran:                      ; 40 caractères sur la dernière rangée
        ldy #39
@c:     lda (ptr),y
        and #$3F
        sta ECRAN + 24*40,y
        lda #15
        sta COULEURS + 24*40,y
        dey
        bpl @c
        rts

; ---------------------------------------------------------------- Affichage
; Prépare les registres des sprites pour la prochaine image.
prepare_images:
        lda #0
        sta spr_h
        lda #1
        sta spr_on
        lda #DINO_X + 24
        sta spr_x
        lda haut
        asl
        sta tmp
        lda #SOL_Y
        sec
        sbc tmp
        sta spr_y
        lda anim                ; pattes : une image tous les 8 points
        asl
        lda #SPR0
        adc #0
        sta spr_p
        lda #13
        sta spr_c
        ldx #NB_ENNEMIS-1
@enn:   ldy e_type,x
        beq @non
        clc                     ; position écran = x / 16 + 24
        lda e_lo,x
        adc #<(24*16)
        sta tmp
        lda e_hi,x
        adc #>(24*16)
        lsr
        ror tmp
        lsr
        ror tmp
        lsr
        ror tmp
        lsr
        ror tmp
        lsr                     ; 9e bit
        lda tmp
        sta spr_x+1,x
        lda bits+1,x
        bcc @bas
        ora spr_h
        sta spr_h
        lda bits+1,x
@bas:   ora spr_on
        sta spr_on
        lda e_couleur,y
        sta spr_c+1,x
        lda e_image,y
        cpy #OISEAU
        bne @img
        sta tmp2                ; battement d'ailes selon la position
        lda tmp
        sec
        sbc #24
        and #$10
        beq @aile
        inc tmp2
@aile:  lda tmp2
@img:   sta spr_p+1,x
        ldy e_rang,x
        lda e_haut,y
        sta spr_y+1,x
@non:   dex
        bpl @enn
        rts

montre_sprites:
        ldx #7
        ldy #14
@s:     lda spr_x,x
        sta $D000,y
        lda spr_y,x
        sta $D001,y
        lda spr_c,x
        sta $D027,x
        lda spr_p,x
        sta ECRAN + $3F8,x
        dey
        dey
        dex
        bpl @s
        lda spr_h
        sta $D010
        lda spr_on
        sta $D015
        rts

bits:   .byte 1,2,4,8,16,32,64,128
e_couleur: .byte 0, 5, 10, 12, 15
e_image:   .byte 0, SPR0+2, SPR0+3, SPR0+5, SPR0+6
e_haut:    .byte SOL_Y, SOL_Y-20, SOL_Y-40

; Le sol défile en redessinant ses 16 caractères.
dessine_sol:
        lda sol_x+1             ; partie entière de sol_x, modulo 64
        sta tmp
        lda sol_x
        lsr tmp
        ror
        lsr tmp
        ror
        lsr
        lsr
        sta tmp
        and #7
        asl
        asl
        asl
        sta tmp2                ; décalage fin * 8
        lda tmp
        lsr
        lsr
        lsr
        sta tmp3                ; décalage en octets
        ldx #0
@c:     lda tmp3
        and #7
        ora tmp2
        tay
        lda sol_table,y
        sta CARS + C_SOL*8 + 4,x
        sta CARS + C_SOL*8 + 5,x
        lda sol_table+64,y
        sta CARS + (C_SOL+8)*8,x
        sta CARS + (C_SOL+8)*8 + 1,x
        lda sol_table+128,y
        sta CARS + (C_SOL+8)*8 + 5,x
        sta CARS + (C_SOL+8)*8 + 6,x
        inc tmp3
        txa
        clc
        adc #8
        tax
        cpx #64
        bne @c
        rts

affiche_score:
        ldx #4
@c:     lda score,x
        sta ECRAN + 35,x
        dex
        bpl @c
        rts

; ---------------------------------------------------------------- Règles
; Collision au point près, sans compter les 4 lignes du bas (les rochers).
teste_chocs:
        ldx #NB_ENNEMIS-1
@enn:   lda e_type,x
        beq @non
        lda bits+1,x
        and spr_h
        bne @non                ; trop à droite
        lda spr_x+1,x
        sec
        sbc #DINO_X + 24 - 8    ; 1 à 23 si les cadres se touchent
        beq @non
        cmp #24
        bcs @non
        sta decal
        jsr choc_ennemi
@non:   dex
        bpl @enn
        rts

choc_ennemi:
        stx cpt
        lda e_type,x
        asl
        tay
        lda e_dessin,y
        sta ptr
        lda e_dessin+1,y
        sta ptr+1
        lda e_type,x
        cmp #OISEAU
        bne @img
        lda spr_p+1,x
        cmp #SPR0+3
        beq @img
        ptrset ptr, art_bird2
@img:   ldy e_rang,x            ; ligne de l'ennemi = ligne du dino + rang*10 - haut
        lda dizaines,y
        sec
        sbc haut
        sta tmp
        ldx #0                  ; ligne du dino
@lig:   txa                     ; hauteur = haut + 9 - ligne ; sous 4 : ignorée
        eor #$FF
        clc
        adc #10
        clc
        adc haut
        cmp #4
        bcc @fin
        txa
        clc
        adc tmp
        cmp #10
        bcs @suite
        tay
        lda #0
        sta droite
        lda (ptr),y
        sta gauche
        lda decal
        and #7
        tay
        beq @pret
@dec:   lsr gauche
        ror droite
        dey
        bne @dec
@pret:  txa
        asl
        ldy spr_p
        cpy #SPR0
        beq @d1
        clc
        adc #20                 ; deuxième image du dino, juste après
@d1:    tay
        lda decal
        cmp #8
        bcc @av
        cmp #16
        bcs @ar
        lda art_dino1,y         ; l'ennemi commence sous l'octet gauche
        and gauche
        bne @touche
        lda art_dino1+1,y
        and droite
        bne @touche
        beq @suite
@av:    lda art_dino1,y         ; il dépasse à gauche
        and droite
        bne @touche
        beq @suite
@ar:    lda art_dino1+1,y       ; il commence sous l'octet droit
        and gauche
        beq @suite
@touche:
        inc choc
        ldx cpt
        rts
@suite: inx
        cpx #10
        bne @lig
@fin:   ldx cpt
        rts

dizaines: .byte 0, 10, 20
e_dessin: .word 0, art_cactus, art_bird1, art_rock1, art_rock2
        .assert art_dino2 = art_dino1 + 20, error, "dessins du dino séparés"

apparitions:
        lda dist_e+1
        bmi @ennemi
        jmp @rocher
@ennemi:
        lda dx                  ; assez vite : parfois deux ennemis de suite
        cmp #3*16+1
        bcc @loin
        jsr hasard8
        cmp #201
        bcc @loin
        ldx #2                  ; groupe limité pour passer en un seul saut
        lda dx                  ; (seuils calculés par tests/equite.py)
        cmp #GROUPE_3
        bcc @limite
        inx
        cmp #GROUPE_4
        bcc @limite
        inx
@limite:
        cpx serie
        beq @loin
        bcc @loin
        lda #0
        sta dist_e
        lda #>(32*16)
        sta dist_e+1
        bne @pose
@loin:  lda #0
        sta serie
        jsr hasard128           ; 20*dx + 2*hasard
        sta dist_e
        lda #0
        ldx #5
@x32:   asl dist_e
        rol
        dex
        bne @x32
        sta dist_e+1
        lda #0
        sta tmp2
        lda dx                  ; dx*4
        asl
        rol tmp2
        asl
        rol tmp2
        sta tmp
        jsr @ajoute             ; + dx*4 + dx*16
        asl tmp
        rol tmp2
        asl tmp
        rol tmp2
        jsr @ajoute
@pose:  inc serie
        jsr dist_rocher
        jsr hasard8
        ldy #CACTUS
        cmp #200
        bcc @c0
        jsr hasard8             ; oiseau : une hauteur sur trois
@mod3:  cmp #3
        bcc @r
        sbc #3
        bcs @mod3
@r:     ldy #OISEAU
        bne @c1
@c0:    lda #0
@c1:    jsr ajoute_ennemi
        lda dx
        cmp #DX_MAX
        bcs @fin
        adc #4
        sta dx
@fin:   rts
@ajoute:
        clc
        lda dist_e
        adc tmp
        sta dist_e
        lda dist_e+1
        adc tmp2
        sta dist_e+1
        rts
@rocher:
        lda dx
        cmp #9*16+1
        bcs @fin
        lda dist_r+1
        bpl @fin
        lda dist_e+1            ; ennemi suivant à plus de 128 points
        cmp #>(128*16)
        bcc @fin
        jsr dist_rocher
        jsr hasard8
        ldy #ROCHER1
        asl
        bcc @r1
        iny
@r1:    lda #0
        jmp ajoute_ennemi

dist_rocher:
        jsr hasard128
        sta dist_r
        lda #0
        ldx #4
@x16:   asl dist_r
        rol
        dex
        bne @x16
        sta dist_r+1
        rts

; Y = type, A = rang
ajoute_ennemi:
        sta tmp
        ldx #0
@ch:    lda e_type,x
        beq @libre
        inx
        cpx #NB_ENNEMIS
        bne @ch
        rts
@libre: tya
        sta e_type,x
        lda tmp
        sta e_rang,x
        lda #<(319*16)
        sta e_lo,x
        lda #>(319*16)
        sta e_hi,x
        rts

avance:                         ; tout le décor avance de dx vers la gauche
        ldx #NB_ENNEMIS-1
@enn:   lda e_type,x
        beq @non
        sec
        lda e_lo,x
        sbc dx
        sta e_lo,x
        lda e_hi,x
        sbc #0
        sta e_hi,x
        bpl @non
        cmp #$FF                ; sorti sous -7 points (-112) ?
        bne @sort
        lda e_lo,x
        cmp #<(-112)
        bcs @non
@sort:  lda #RIEN
        sta e_type,x
@non:   dex
        bpl @enn
        ldx #2
@dist:  sec
        lda dist_e,x
        sbc dx
        sta dist_e,x
        bcs @d2
        dec dist_e+1,x
@d2:    dex
        dex
        bpl @dist
        clc
        lda sol_x
        adc dx
        sta sol_x
        bcc @f
        inc sol_x+1
@f:     rts
        .assert dist_r = dist_e + 2, error, "distances séparées"

marque:                         ; un point tous les 16 points parcourus
        clc
        lda accu
        adc dx
        sta accu
        bcc @fin
        ldx #4
@ret:   inc score,x
        lda score,x
        cmp #'9'+1
        bcc @fini
        lda #'0'
        sta score,x
        dex
        bpl @ret
        rts
@fini:  cpx #2                  ; centaine franchie
        bne @fin
        lda #1
        sta son_cent
@fin:   rts

; ---------------------------------------------------------------- Hasard
hasard8:                        ; registre à décalage de 16 bits
        ldy #8
        lda hasard
@b:     lsr hasard+1
        ror
        bcc @n
        pha
        lda hasard+1
        eor #$B4
        sta hasard+1
        pla
@n:     dey
        bne @b
        sta hasard
        ora hasard+1            ; jamais tout à zéro
        bne @ok
        inc hasard+1
@ok:    lda hasard
        rts

hasard128:                      ; somme de quatre tirages de 0 à 63
        lda #0
        sta tmp
        ldx #4
@t:     jsr hasard8
        and #63
        clc
        adc tmp
        sta tmp
        dex
        bne @t
        rts

; ---------------------------------------------------------------- Entrées
lit_touches:
        lda #$FF
        sta $DC02
        ldy #0
        sty $DC03
        sta $DC00
        lda $DC00               ; manette port 2 (port 1 lu sur $DC01)
        and $DC01
        and #$11                ; haut ou feu
        eor #$11
        beq @clavier
        cmp #$10
        bcc @haut
        ldy #T_FEU | T_SAUT
        bne @clavier
@haut:  ldy #T_SAUT
@clavier:
        sty touches
        lda $DC01               ; manette 1 active : le clavier serait faussé
        cmp #$FF
        bne @fin
        ldx #NB_TOUCHES-1
@t:     lda k_colonne,x
        sta $DC00
        lda $DC01
        and k_ligne,x
        bne @non
        lda k_effet,x
        ora touches
        sta touches
@non:   dex
        bpl @t
        lda #$FF
        sta $DC00
@fin:   lda avant
        eor #$FF
        and touches
        sta neuves
        lda touches
        sta avant
        rts

;                  espace  curseur  fleche^  RUN/STOP  P    Q
k_colonne: .byte   $7F,    $FE,     $BF,     $7F,     $DF, $7F
k_ligne:   .byte   $10,    $80,     $40,     $80,     $02, $40
k_effet:   .byte   T_FEU|T_SAUT, T_SAUT, T_SAUT, T_PAUSE, T_PAUSE, T_QUIT
NB_TOUCHES = 6

attend_relache:
        jsr attend_image
        jsr joue_sons
        jsr hasard8
        jsr lit_touches
        lda touches
        bne attend_relache
        rts

; ---------------------------------------------------------------- Temps
attend_image:                   ; début du retour de balayage
        jsr @une
        lda ntsc                ; à 60 Hz, une image sur six ne compte pas
        beq @fin
        dec ntsc
        bne @fin
        lda #5
        sta ntsc
@une:   lda $D011
        bmi @une
        lda $D012
        cmp #251
        bcs @une
@att:   lda $D012
        cmp #251
        bne @att
@fin:   rts

detecte_ntsc:                   ; dernière ligne : 311 en PAL, 262 ou moins en NTSC
        lda $D011
        bpl detecte_ntsc
@max:   lda $D012
        cmp tmp
        bcc @suite
        sta tmp
@suite: lda $D011
        bmi @max
        lda tmp
        cmp #$20
        bcs @pal
        lda #5
        sta ntsc
@pal:   rts

; ---------------------------------------------------------------- Sons
son_init:
        ldx #$18
        lda #0
@z:     sta $D400,x
        dex
        bpl @z
        lda #$0F
        sta $D418
        lda #$08
        sta $D403               ; voix 1 : onde carrée
        lda #$F0
        sta $D406
        lda #$09
        sta $D40C               ; voix 2 : triangle qui s'éteint
        lda #$0B
        sta $D413               ; voix 3 : bruit
        rts

son_muet:
        lda #0
        sta son_saut
        sta son_cent
        lda #$40
        sta $D404
        lda #$10
        sta $D40B
        rts

son_choc:
        jsr son_muet
        sta $D412
        lda #$08
        sta $D40F
        lda #$81
        sta $D412
        rts

joue_sons:
        ldx son_saut
        beq @cent
        cpx #9
        bcs @coupe
        txa                     ; petite montée
        asl
        asl
        adc #$10
        sta $D401
        lda #$41
        sta $D404
        inc son_saut
        bne @cent
@coupe: lda #$40
        sta $D404
        lda #0
        sta son_saut
@cent:  ldx son_cent
        beq @fin
        inc son_cent
        cpx #1
        beq @n1
        cpx #6
        beq @n2
        cpx #20
        bcc @fin
        lda #0
        sta son_cent
@fin:   rts
@n1:    lda #$2C
        bne @note
@n2:    lda #$42
@note:  sta $D408
        lda #$10
        sta $D40B
        lda #$11
        sta $D40B
        rts

; ---------------------------------------------------------------- Textes
t_haut:    .byte "RECORD SCORE", 0
t_perdu:   .byte "GAME OVER", 0
t_record:  .byte "RECORD !", 0
t_pause:   .byte "PAUSE", 0
t_invite:  .byte "APPUIE SUR FEU OU ESPACE", 0
t_auteurs: .byte "JF.GEYELIN  M.GLUKHOVA  F.D'URSO", 0
t_aide_fin:   .byte "FEU OU ESPACE : REJOUER       Q : MENU  "
t_aide_pause: .byte "RUN/STOP : REPRENDRE          Q : MENU  "

        .include "../build/dessins.inc"
fin_programme:
