; Instructions for the unexpanded VIC-20 version, then load and start the game.

.setcpu "6502"

CHROUT = $FFD2
GETIN  = $FFE4
SETLFS = $FFBA
SETNAM = $FFBD
LOAD   = $FFD5
STUB   = $033C          ; cassette buffer: survives loading over this program
GAME   = $100D

.segment "LOADADDR"
        .word $1001
.segment "EXEHDR"
        .word nextline
        .word 10
        .byte $9E, "4109", 0
nextline:
        .word 0

.segment "CODE"
        lda #4                          ; NTSC picture position for 22 x 23,
        sta $9000                       ; whatever the machine booted with
        lda #25
        sta $9001
        lda #$08                        ; black screen and border
        sta $900F
        lda #<page1
        ldy #>page1
        jsr show
        lda #<page2
        ldy #>page2
        jsr show
        lda #<ask
        ldy #>ask
        jsr print
        jsr release
@key:   jsr fire                        ; fire, space or RETURN mean yes
        beq @yes
        jsr GETIN
        cmp #'Y'
        beq @yes
        cmp #' '
        beq @yes
        cmp #13
        beq @yes
        cmp #'N'
        bne @key
        lda #0
        beq @vol
@yes:   lda #15
@vol:   sta $900E                       ; the game reads its volume from here
        ldx #stub_end-stub-1
@copy:  lda stub,x
        sta STUB,x
        dex
        bpl @copy
        lda #<loading
        ldy #>loading
        jsr print
        jmp STUB

show:   jsr print
        lda #<more
        ldy #>more
        jsr print
        jsr release
@wait:  jsr fire
        beq @done
        jsr GETIN
        cmp #' '
        beq @done
        cmp #13
        bne @wait
@done:  rts

release:                                ; wait until nothing is held, then
@up:    jsr fire                        ; forget earlier key presses
        beq @up
        lda $CB                         ; 64 = no key down
        cmp #64
        bne @up
@clear: jsr GETIN
        cmp #0
        bne @clear
        rts

fire:   lda $9113
        and #$C3
        sta $9113
        lda $911F
        and #$20
        rts

print:  sta $FB
        sty $FC
        ldy #0
@l:     lda ($FB),y
        beq @done
        jsr CHROUT
        inc $FB
        bne @l
        inc $FC
        bne @l
@done:  rts

stub:   lda #4                          ; name length
        ldx #<(STUB+name-stub)
        ldy #>(STUB+name-stub)
        jsr SETNAM
        lda #1
        ldx $BA                         ; the drive we were loaded from
        ldy #1                          ; load at the file's own address
        jsr SETLFS
        lda #0
        jsr LOAD
        bcs @fail
        jmp GAME
@fail:  rts
name:   .byte "GAME"
stub_end:

CLR = $93
WHT = $05
RED = $1C
CYN = $9F
YEL = $9E
CR  = 13

page1:
        .byte CLR, YEL, "    SANTA'S SLEIGH", CR
        .byte WHT, "   BY ANDREW WAITE", CR, CR
        .byte CYN, "  SOMEONE HAS STOLEN", CR
        .byte " SANTA'S PRESENTS AND", CR
        .byte "HIDDEN THEM IN AN OLD", CR
        .byte "   WAREHOUSE. IT IS", CR
        .byte "GUARDED BY A GRUESOME", CR
        .byte "SPIDER AND TWO GRISLY", CR
        .byte "      BOUNCERS.", CR, CR
        .byte WHT, "  LAND ON THE BRICK", CR
        .byte "FLOORS, BUT WATCH OUT", CR
        .byte "  FOR THE SPIKES AND", CR
        .byte " DON'T LAND TOO FAST!", CR, 0
page2:
        .byte CLR, CYN, " YOUR SLEIGH HAS ONLY", CR
        .byte " SO MUCH FUEL, SO BE", CR
        .byte "    VERY CAREFUL.", CR, CR
        .byte WHT, "   COLLECT ALL THE", CR
        .byte " PRESENTS, THEN LEAVE", CR
        .byte "THROUGH THE TUNNEL AT", CR
        .byte "     THE BOTTOM.", CR, CR
        .byte YEL, "    Z      LEFT", CR
        .byte "    X      RIGHT", CR
        .byte "  SPACE/RETURN THRUST", CR, CR
        .byte "  OR USE A JOYSTICK.", CR, 0
more:   .byte CR, RED, " PRESS SPACE OR FIRE", CR, 0
ask:    .byte CLR, CR, CR, CR, CR, CR, CR, CR, CR, WHT, "  DO YOU WANT SOUND", CR
        .byte "       Y OR N?", CR, 0
loading:
        .byte CLR, WHT, "      LOADING...", 0
