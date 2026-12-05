; Santa's Sleigh for an unexpanded NTSC VIC-20.
; Original BBC BASIC game by Andrew Waite, (c) The Micro User.
; Everything fits in $1001-$1DFF; the screen is at $1E00.

.setcpu "6502"

CHARSET = $1C00
SCREEN  = $1E00
COLRAM  = $9600
CHARROM = $8000
SCNKEY  = $FF9F         ; KERNAL keyboard scan, used only to type a name
GETIN   = $FFE4
NOKEY   = $CB           ; 64 when no key is down

; Top three, kept in the cassette buffer: five score digits, eight letters
TABLE   = $0340
ENTRY   = 13

; Game tick in tenths of a video frame (screen 1, 2, 3+), as on the C64
TICK1 = 26
TICK3 = 39

IN_LEFT  = 1
IN_RIGHT = 2
IN_FIRE  = 4

CH_BRICK   = 1
CH_LEDGE   = 2
CH_PRESENT = 4
CH_PRTOP   = 5
CH_THREAD  = 6
CH_SPIDER  = 8
CH_BOUNCE  = 10
CH_BUF     = 12         ; four characters for the moving sleigh
CH_0       = 16
CH_L       = 26
CH_F       = 27
CH_S       = 28
CH_BURST   = 32         ; nine characters for the explosion
CH_OVER    = 41         ; seven letters: G A M E O V R
BURSTCH    = CHARSET + CH_BURST*8
BURSTLEN   = 9*8

.segment "ZEROPAGE": zeropage
ptr:    .res 2
cptr:   .res 2          ; colour RAM for ptr
gptr:   .res 2          ; character definition
src:    .res 2
xpos:   .res 2
ypos:   .res 2
px:     .res 2
py:     .res 2
speed:  .res 1
tmp:    .res 1
tmp2:   .res 1
tile:   .res 1
col:    .res 1
face:   .res 1          ; 0 or 8: offset into the sleigh shapes
walk:   .res 1
started:.res 1
input:  .res 1
alive:  .res 1
lives:  .res 1
stage:  .res 1
tres:   .res 1
extra:  .res 1
sy:     .res 1
su:     .res 1
by:     .res 1
bup:    .res 1
pa:     .res 1
pb:     .res 1
pc_:    .res 1
pd:     .res 1
acc:    .res 1
beeptm: .res 1
count:  .res 1
idx:    .res 1
seed:   .res 1
sx:     .res 1          ; sleigh cell, and pixel offsets within it
srow:   .res 1
shx:    .res 1
shy:    .res 1
cell:   .res 1
taken:  .res 8
score:  .res 5          ; decimal digits, most significant first
rank:   .res 1          ; offset of the new table entry
len:    .res 1
fuel:   .res 3
sndmask:.res 1          ; $FF sound on, $F0 off
under:  .res 16         ; what the sleigh covers: address, character, colour

.segment "LOADADDR"
        .word $1001
.segment "EXEHDR"
        .word nextline
        .word 10
        .byte $9E, "4109", 0
nextline:
        .word 0

.segment "CODE"
; ---------------------------------------------------------------- main flow
main:
        sei
        cld
        ldx #$FF
        txs
        jsr init                        ; one-time set-up, see INIT2
        ldx #6                          ; letters for GAME OVER
@gl:    ldy over_rom,x
        lda over_dest,x
        sta gptr
        lda #>(CHARSET+CH_OVER*8)
        sta gptr+1
        stx idx
        ldx #8
@gb:    lda CHARROM,y
        sty tmp
        ldy #0
        sta (gptr),y
        ldy tmp
        iny
        inc gptr
        dex
        bne @gb
        ldx idx
        dex
        bpl @gl
        lda #t_none-texts
        jsr title
        jsr wait_start
newgame:
        lda #4
        sta lives
        lda #1
        sta stage
        ldx #4
        lda #0
        sta tres
        sta extra
@sc:    sta score,x
        dex
        bpl @sc
        jsr reset_presents
play:
        jsr new_screen
@loop:  jsr wait_tick
        jsr read_input
        jsr tick
        lda alive
        bne @loop
        lda lives
        bne play
        ldx #0
@go:    stx idx
        lda over_text,x
        sta SCREEN+15*20+5,x
        lda #1
        sta COLRAM+15*20+5,x
        ldx #12
        jsr pause_x
        ldx idx
        inx
        cpx #10
        bne @go
        jsr pause
        jsr insert
        lda #t_over-texts
        jsr title
        lda rank
        bmi @wait
        jsr enter_name
@wait:  jsr wait_start
        jmp newgame

reset_presents:
        ldx #7
        lda #0
        sta tres
@l:     sta taken,x
        dex
        bpl @l
        rts

; ---------------------------------------------------------------- text screens
; ROM characters; A = offset of the first line to show
title:
        pha
        jsr text_screen
        pla
        pha
        jsr print
        pla
        bne @nos                        ; offset 0 = after a game
        ldx #4
@s:     lda score,x
        ora #'0'
        sta SCREEN+6*20+13,x
        lda #1
        sta COLRAM+6*20+13,x
        dex
        bpl @s
@nos:   lda #t_name-texts
        jsr print
        jmp draw_table

wait_start:
        lda #t_fire-texts
        jsr print
@rel:   jsr fire_held                   ; let go first
        beq @rel
@w:     jsr wait_frame
        jsr sparkle
        jsr fire_held
        bne @w
@up:    jsr fire_held                   ; or it would thrust at once
        beq @up
        rts

sparkle:                                ; stars twinkling down both sides
        lda seed
        asl
        bcc @n
        eor #$1D
@n:     bne @ok
        lda #$A7
@ok:    sta seed
        and #$0E                        ; every other row, so no strings
        clc
        adc #2
        tax
        jsr row_ptr
        ldy #0
        lda seed
        bpl @side
        ldy #19
@side:  and #$10                        ; a bit the row does not use
        beq @put
        lda #$0A
@put:   ora #$20                        ; '*' or space
        sta (ptr),y
        lda seed                        ; white, cyan, green or yellow
        lsr
        lsr
        lsr
        lsr
        and #7
        sta (cptr),y
        rts

draw_table:
        ldx #0                          ; table offset
        lda #'1'
        sta tile
        lda #8*20+2
        sta ptr
@row:   lda #>SCREEN
        sta ptr+1
        jsr set_cptr
        ldy #15
        lda #7
@col:   sta (cptr),y
        dey
        bpl @col
        iny
        lda tile
        sta (ptr),y
        ldy #2
@name:  lda TABLE+5,x
        sta (ptr),y
        inx
        iny
        cpy #10
        bne @name
        txa                             ; back to this entry's digits
        sec
        sbc #8
        tax
        ldy #11
@num:   lda TABLE,x
        ora #'0'
        sta (ptr),y
        inx
        iny
        cpy #16
        bne @num
        txa
        clc
        adc #8
        tax
        inc tile
        lda ptr
        clc
        adc #20
        sta ptr
        cpx #3*ENTRY
        bne @row
        rts

enter_name:
        lda #t_ask-texts
        jsr print
        lda #0
        sta len
@rel:   jsr wait_frame                  ; thrust is probably still held
        jsr SCNKEY
        lda NOKEY
        cmp #64
        bne @rel
        lda #0
        sta $C6                         ; empty the key buffer
@fire:  lda $911F
        and #$20
        beq @fire
@show:  jsr draw_table
        lda len
        cmp #8
        beq @key
        ldx #0                          ; cursor
        lda rank
        beq @at
        ldx #20
        cmp #ENTRY
        beq @at
        ldx #40
@at:    txa
        clc
        adc len
        tax
        lda #$A0
        sta SCREEN+8*20+4,x
@key:   jsr wait_frame
        lda $911F                       ; joystick fire finishes too
        and #$20
        beq @done
        jsr SCNKEY
        jsr GETIN
        cmp #13
        beq @done
        cmp #20
        bne @char
        lda len
        beq @key
        dec len
        lda #'.'
        bne @put
@char:  cmp #$20
        bcc @key
        cmp #$5B
        bcs @key
        and #$3F
        ldx len
        cpx #8
        beq @key
        inc len
        bne @at2
@put:   pha                             ; delete: len already points at it
        jsr name_at
        pla
        sta TABLE+5,x
        jmp @show
@at2:   pha
        jsr name_at
        pla
        sta TABLE+4,x                   ; len was advanced
        jmp @show
@done:  jsr text_screen                 ; redraw without cursor and prompt
        lda #t_over-texts
        jmp title

text_screen:
        lda #$F0                        ; ROM upper case characters
        sta $9005
        ldx #0
@l:     lda #' '
        sta SCREEN,x
        sta SCREEN+244,x
        inx
        bne @l
        rts

print:                                  ; entries: position, colour, text, 0
        tax
@line:  lda texts,x
        cmp #$FF
        beq @done
        sta ptr
        lda #>SCREEN
        sta ptr+1
        jsr set_cptr
        lda texts+1,x
        sta tmp
        inx
        inx
        ldy #0
@c:     lda texts,x
        inx
        cmp #0
        beq @line
        and #$3F                        ; ASCII -> screen code
        sta (ptr),y
        lda tmp
        sta (cptr),y
        iny
        bne @c
@done:  rts

set_cptr:
        lda ptr
        sta cptr
        lda ptr+1
        clc
        adc #>(COLRAM-SCREEN)
        sta cptr+1
        rts

; ---------------------------------------------------------------- screen setup
new_screen:
        jsr wait_frame
        lda #$FF                        ; our characters at $1C00
        sta $9005
        lda #0
        sta idx                         ; row
@row:   lda #0
        sta col
@col:   lda idx                         ; cell number in the half map
        asl
        asl
        clc
        adc idx                         ; row*5
        asl                             ; row*10 (0-240)
        clc
        adc col
        pha
        lsr
        lsr
        tax
        pla
        and #3
        tay
        lda level,x
@sh:    dey
        bmi @got
        lsr
        lsr
        jmp @sh
@got:   and #3
        pha
        ldx idx
        jsr put
        lda #19                         ; mirror image
        sec
        sbc col
        tay
        pla
        ldx idx
        jsr put_y
        inc col
        lda col
        cmp #10
        bne @col
        inc idx
        lda idx
        cmp #25
        bne @row

        ldx #7
@pr:    stx idx
        lda taken,x
        bne @next
        jsr present_col
        txa
        and #3
        tax
        lda pr_row,x
        tax
        lda #CH_PRESENT
        jsr put
        ldx idx
        txa
        and #3
        tax
        lda pr_row,x
        tax
        dex
        lda #CH_PRTOP
        jsr put
@next:  ldx idx
        dex
        bpl @pr

        ldx #2                          ; status labels
@lab:   ldy lab_col,x
        lda lab_char,x
        sta SCREEN+24*20,y
        dex
        bpl @lab
        lda #1                          ; white, both sides of the shaft
        ldx #6
@white: sta COLRAM+24*20+1,x
        sta COLRAM+24*20+12,x
        dex
        bpl @white
        ldx #0                          ; fuel = 400
        stx fuel+1
        stx fuel+2
        lda #4
        sta fuel
        jsr draw_status

        lda #10
        sta sy
        lda #3
        sta by
        lda #1
        sta bup
        sta alive
        lda #<628
        sta xpos
        lda #>628
        sta xpos+1
        lda #40
        sta ypos
        lda #0
        sta ypos+1
        sta su
        sta speed
        sta walk
        sta face
        sta started
        ldx #3                          ; nothing covered yet
@u:     txa
        asl
        asl
        tay
        lda #0
        sta under+1,y
        dex
        bpl @u
        jmp draw_sleigh

present_col:                            ; X = present -> col
        lda #2
        cpx #4
        bcc @l
        lda #17
@l:     sta col
        rts

; A = character, X = row; put uses col, put_y has the column in Y
put:    ldy col
put_y:  sta tile
        sty tmp2
        jsr row_ptr
        ldy tmp2
        lda tile
        sta (ptr),y
        tax
        lda tilecol,x
        sta (cptr),y
        rts

row_ptr:                                ; X = row -> ptr, cptr
        lda rows_lo,x
        sta ptr
        lda #>SCREEN
        cpx #13
        adc #0
        sta ptr+1
        jmp set_cptr

draw_status:
        ldx #4
@s:     lda score,x
        ora #CH_0
        sta SCREEN+24*20+1,x
        dex
        bpl @s
        lda lives
        ora #CH_0
        sta SCREEN+24*20+7
        lda stage
        and #7
        ora #CH_0
        sta SCREEN+24*20+18
draw_fuel:
        ldx #2
@f:     lda fuel,x
        ora #CH_0
        sta SCREEN+24*20+13,x
        dex
        bpl @f
        rts

; ---------------------------------------------------------------- input, timing
wait_frame:                             ; line 244, just below the picture
@a:     lda $9004
        cmp #122
        beq @a
@b:     lda $9004
        cmp #122
        bne @b
        lda beeptm
        beq @done
        dec beeptm
        bne @done
        lda #0
        sta $900C
@done:  rts

wait_tick:
        ldy #TICK1
        lda stage
        cmp #3
        bcc @l
        ldy #TICK3
@l:     sty count
@f:     jsr wait_frame
        lda acc
        clc
        adc #10
        sta acc
        cmp count
        bcc @f
        sbc count
        sta acc
        lda #0
        sta $900D                       ; end the thrust noise
        rts

pause:  ldx #90
pause_x:
@l:     jsr wait_frame
        dex
        bne @l
        rts

read_input:
        lda #0
        sta input
        lda $9113                       ; joystick lines are inputs
        and #$C3
        sta $9113
        lda $911F
        and #$10
        bne @nl
        lda #IN_LEFT
        sta input
@nl:    lda #$7F                        ; right is on the other VIA
        sta $9122
        lda $9120
        bmi @nr
        lda #IN_RIGHT
        jsr add_input
@nr:    lda #$FF
        sta $9122
        lda $911F
        and #$20
        bne @nf
        lda #IN_FIRE
        jsr add_input
@nf:    ldx #3                          ; keys Z, X, RETURN, SPACE
@k:     lda key_col,x
        sta $9120
        lda $9121
        and key_row,x
        bne @no
        lda key_in,x
        jsr add_input
@no:    dex
        bpl @k
        rts
add_input:
        ora input
        sta input
        rts

fire_held:                              ; Z set: fire, space or RETURN down
        lda $9113
        and #$C3
        sta $9113
        lda $911F
        and #$20
        beq @done
        lda #$FF
        sta $9122
        lda #$EF                        ; space
        sta $9120
        lda $9121
        and #$01
        beq @done
        lda #$FD                        ; RETURN
        sta $9120
        lda $9121
        and #$80
@done:  rts

; ---------------------------------------------------------------- one game step
tick:
        lda started
        bne @go
        lda input
        bne @begin
        rts
@begin: inc started
@go:    jsr erase_sleigh
        lda input
        and #IN_LEFT
        beq @notl
        lda xpos
        sec
        sbc #12
        sta xpos
        bcs @left
        dec xpos+1
@left:  lda #8
        sta face
        bne @thrust
@notl:  lda input
        and #IN_RIGHT
        beq @thrust
        lda xpos
        clc
        adc #12
        sta xpos
        bcc @right
        inc xpos+1
@right: lda #0
        sta face
@thrust:
        lda input
        and #IN_FIRE
        beq @move
        jsr burn
        bcc @move
        lda speed
        bmi @add
        cmp #100
        bcs @noise
@add:   inc speed
        inc speed
@noise: lda #$A0
        sta $900D
@move:  ldx #0
        lda speed
        bpl @pos
        dex
@pos:   clc
        adc ypos
        sta ypos
        txa
        adc ypos+1
        sta ypos+1
        lda walk
        bne @foes
        dec speed
@foes:  lda stage
        cmp #2
        bcc @nobad
        jsr spider
        lda stage
        cmp #3
        bcc @nobad
        jsr bouncers
@nobad: jsr draw_fuel
        jsr corners
        lda #0
        sta walk
        lda pc_
        cmp #3
        beq @floor
        lda pd
        cmp #3
        bne @nofloor
@floor: lda speed
        bpl @land
        cmp #<-8
        bcc @nofloor
@land:  lda #0
        sta speed
        lda #1
        sta walk
@nofloor:
        lda walk
        beq @air
        lda pa
        ora pb
        beq @draw
@air:   lda pa
        ora pb
        ora pc_
        ora pd
        beq @draw
        lda pc_
        cmp #$FF
        bne @tre
        lda tres
        cmp #8
        bne @tre
        jsr escape
        jmp @over
@tre:   lda tres
        pha
        jsr treasure
        pla
        clc
        adc #1
        cmp tres
        beq @draw
        jsr explode
@over:  lda #0
        sta alive
        rts
@draw:  jmp draw_sleigh

burn:                                   ; use one unit of fuel; C clear if empty
        ldx #2
@l:     dec fuel,x
        bpl @ok
        lda #9
        sta fuel,x
        dex
        bpl @l
        ldx #2                          ; was already empty
        lda #0
@z:     sta fuel,x
        dex
        bpl @z
        clc
        rts
@ok:    sec
        rts

corners:
        jsr px_left
        lda ypos
        sta py
        lda ypos+1
        sta py+1
        jsr point
        sta pa
        jsr px_right
        jsr point
        sta pb
        lda ypos
        sec
        sbc #32
        sta py
        lda ypos+1
        sbc #0
        sta py+1
        jsr point
        sta pd
        jsr px_left
        jsr point
        sta pc_
        rts

px_left:
        lda xpos
        sta px
        lda xpos+1
        sta px+1
        rts
px_right:
        lda xpos
        clc
        adc #56
        sta px
        lda xpos+1
        adc #0
        sta px+1
        rts

; world (px,py) -> tmp = pixel x 0-159, A = pixel y; C set if off screen
pixel:
        lda px+1
        cmp #>1280
        bcs @off
        lsr
        sta tmp2
        lda px
        ror
        lsr tmp2
        ror
        lsr tmp2
        ror
        sta tmp
        lda #<799                       ; y = (799-py)/4
        sec
        sbc py
        sta tmp2
        lda #>799
        sbc py+1
        bmi @off
        lsr
        ror tmp2
        lsr
        ror tmp2
        lda py+1
        bmi @off
        lda tmp2
        clc
        rts
@off:   sec
        rts

glyph_ptr:                              ; A = character (< 32) -> gptr
        asl
        asl
        asl
        sta gptr
        lda #>CHARSET
        adc #0
        sta gptr+1
        rts

; BASIC's POINT(): 0 empty, 3 floor (white), 1 anything else, $FF off screen
point:
        jsr pixel
        bcs @off
        pha
        lsr
        lsr
        lsr
        tax
        jsr row_ptr
        lda tmp
        lsr
        lsr
        lsr
        tay
        lda (ptr),y
        sta tile
        lda (cptr),y
        and #15
        sta tmp2                        ; colour of the cell
        lda tile
        jsr glyph_ptr
        pla
        and #7
        tay
        cpy #7                          ; the ledge under a present is floor
        bne @bits
        lda tile
        cmp #CH_PRESENT
        beq @floor
@bits:  lda (gptr),y
        sta tile
        lda tmp
        and #7
        tax
        lda tmp2
        and #8
        bne @multi
        lda tile
        and bitmask,x
        beq @empty
        bne @set
@multi: lda tile
        and pairmask,x
        beq @empty
        and #$55                        ; pair 10 is the cell colour
        bne @other
@set:   lda tmp2
        and #7
        cmp #1
        beq @floor
@other: lda #1
        rts
@floor: lda #3
        rts
@empty: lda #0
        rts
@off:   lda #$FF
        rts

; ---------------------------------------------------------------- the sleigh
draw_sleigh:
        jsr px_left
        lda ypos
        sta py
        lda ypos+1
        sta py+1
        jsr pixel
        bcs @done
        pha
        and #7
        sta shy
        pla
        lsr
        lsr
        lsr
        sta srow
        lda tmp
        and #7
        sta shx
        lda tmp
        lsr
        lsr
        lsr
        sta sx
        lda #3
        sta cell
@c:     jsr draw_cell
        dec cell
        bpl @c
@done:  rts

; cell bit 0 = right-hand column, bit 1 = lower row
draw_cell:
        lda cell
        and #2
        lsr
        clc
        adc srow
        cmp #25
        bcc @in25
        rts
@in25:
        tax
        jsr row_ptr
        lda cell
        and #1
        clc
        adc sx
        cmp #20
        bcc @in20
        rts
@in20:
        clc
        adc ptr
        sta ptr
        sta cptr
        bcc @nc
        inc ptr+1
        inc cptr+1
@nc:    ldy #0
        lda (cptr),y
        and #8                          ; leave multicolour cells alone
        bne @skip
        lda cell
        asl
        asl
        tax
        lda ptr
        sta under,x
        lda ptr+1
        sta under+1,x
        lda (cptr),y
        sta under+3,x
        lda (ptr),y
        sta under+2,x
        jsr glyph_ptr                   ; start from what is there
        lda gptr
        sta src
        lda gptr+1
        sta src+1
        lda cell
        clc
        adc #CH_BUF
        pha
        jsr glyph_ptr
        ldy #7
@line:  tya                             ; sleigh line = y + 8*lower - shy
        sta tmp
        lda cell
        and #2
        asl
        asl
        clc
        adc tmp
        sec
        sbc shy
        cmp #8
        bcs @none                       ; also catches negative
        ora face
        tax
        lda sleigh,x
        ldx shx
        sta tmp
        lda cell
        and #1
        bne @rightc
        lda tmp
        cpx #0
        beq @or
@r:     lsr
        dex
        bne @r
        beq @or
@rightc:
        txa                             ; shift left by 8-shx
        eor #7
        tax
        lda tmp
@lf:    asl
        dex
        bpl @lf
        bmi @or
@none:  lda #0
@or:    ora (src),y
        sta (gptr),y
        dey
        bpl @line
        pla
        ldy #0
        sta (ptr),y
        lda #2                          ; red
        sta (cptr),y
@skip:  rts

erase_sleigh:
        ldx #12
@l:     lda under+1,x
        beq @next
        sta ptr+1
        lda under,x
        sta ptr
        jsr set_cptr
        ldy #0
        lda under+2,x
        sta (ptr),y
        lda under+3,x
        sta (cptr),y
        lda #0
        sta under+1,x
@next:  dex
        dex
        dex
        dex
        bpl @l
        rts

; ---------------------------------------------------------------- presents
treasure:
        lda #7
        sta idx
@l:     ldx idx
        lda taken,x
        bne @next
        cpx #4
        bcs @right
        lda #<196                       ; left side: X <= 196
        sec
        sbc xpos
        lda #>196
        sbc xpos+1
        bcc @next
        bcs @height
@right: lda xpos                        ; right side: X+40 >= 1052
        cmp #<(1052-40)
        lda xpos+1
        sbc #>(1052-40)
        bcc @next
@height:
        lda idx
        and #3
        tax
        lda ypos                        ; ty-8 < Y < ty+36
        sec
        sbc pr_ty_lo,x
        sta tmp
        lda ypos+1
        sbc pr_ty_hi,x
        tay
        lda tmp
        clc
        adc #7
        sta tmp
        tya
        adc #0
        bne @next
        lda tmp
        cmp #43
        bcs @next
        jsr collect
@next:  dec idx
        bpl @l
        rts

collect:
        ldx idx
        lda #1
        sta taken,x
        inc tres
        jsr present_col
        txa
        and #3
        tax
        lda pr_row,x
        pha
        tax
        lda #CH_LEDGE
        jsr put
        pla
        tax
        dex
        lda #0
        jsr put
        lda #0
        sta speed
        ldx #2                          ; add 100
        jsr add_point
        lda #193                        ; BBC pitch 100
        sta $900C
        lda #15
        sta beeptm
        lda extra                       ; extra life at 2000
        bne @st
        lda score
        bne @give
        lda score+1
        cmp #2
        bcc @st
@give:  inc extra
        inc lives
        jsr draw_status
        jsr draw_sleigh                 ; stay visible during the jingle
        lda #3
        sta count
@j:     lda #240
        sta $900C
        lda #15
        sta beeptm
        ldx #19
        jsr pause_x
        dec count
        bne @j
        jmp erase_sleigh
@st:    jmp draw_status

add_point:                              ; add 1 at score digit X
@l:     inc score,x
        lda score,x
        cmp #10
        bcc @done
        lda #0
        sta score,x
        dex
        bpl @l
@done:  rts

; ---------------------------------------------------------------- enemies
rowmap:                                 ; A = BBC row -> X = row here
        tax
        cmp #16
        bcc @done
        dex
        cmp #22
        bcc @done
        dex
@done:  rts

; draw characters A (left) and A+1, or blanks, at BBC row Y, column col
pair:
        sta cell
        tya
        jsr rowmap
        stx srow
        lda cell
        jsr put
        inc col
        ldx srow
        lda cell
        beq @b
        clc
        adc #1
@b:     jmp put

spider:
        lda #9
        sta col
        lda sy
        lsr
        tay
        lda su
        beq @down
        lda #0
        jsr pair
        dec sy
        jmp @body
@down:  lda #CH_THREAD
        jsr pair
        inc sy
@body:  lda #9
        sta col
        lda sy
        lsr
        tay
        lda #CH_SPIDER
        jsr pair
        lda sy
        cmp #51
        bcc @low
        lda #1
        sta su
        rts
@low:   cmp #12
        bcs @done
        lda #0
        sta su
@done:  rts

bouncers:
        lda #0
        jsr both
        lda by
        cmp #3
        bcs @hi
        lda #0
        sta bup
        beq @mv
@hi:    cmp #23
        bcc @mv
        lda #1
        sta bup
@mv:    lda bup
        beq @dn
        dec by
        dec by
@dn:    inc by
        lda #CH_BOUNCE
both:   pha
        lda #4
        sta col
        ldy by
        pla
        pha
        jsr pair
        lda #14
        sta col
        lda #25
        sec
        sbc by
        tay
        pla
        jmp pair

; ---------------------------------------------------------------- endings
explode:                                ; sparks flying out from the sleigh
        dec lives
        jsr px_left
        lda ypos
        sta py
        lda ypos+1
        sta py+1
        jsr pixel
        bcc @on
        lda #195                        ; left through the bottom
@on:    clc
        adc #4
        cmp #200                        ; keep the centre on screen
        bcc @ys
        lda #199
@ys:
        ldx #22                         ; top row of a 3 x 3 character box
        jsr box_axis
        stx srow
        sty shy                         ; centre within the box
        lda tmp
        clc
        adc #4
        ldx #17
        jsr box_axis
        stx sx
        sty shx
        lda #1
        sta count                       ; radius
@frame: ldx #BURSTLEN-1
        lda #0
@clr:   sta BURSTCH,x
        dex
        bpl @clr
        lda count
        jsr ring
        lda count                       ; and a trail behind
        sec
        sbc #3
        bcc @show
        jsr ring
@show:  jsr wait_frame
        jsr show_burst
        lda #$B0
        sta $900D
        lda #17                         ; noise dies away (high nibble = red)
        sec
        sbc count
        sbc count
        ora #$20
        and sndmask
        sta $900E
        ldx #5
@hold:  jsr wait_frame
        dex
        bne @hold
        inc count
        lda count
        cmp #9
        bne @frame
        lda #0
        sta $900D
volume_full:
        lda #$2F                        ; red auxiliary, full volume
        and sndmask
        sta $900E
        rts

ring:                                   ; A = radius: plot eight sparks
        sta tile
        lsr
        lsr
        sta tmp
        lda tile
        sec
        sbc tmp
        sta tmp                         ; shorter step for the diagonals
        ldx #7
@s:     lda shx
        ldy dir_x,x
        jsr offset
        sta tmp2
        lda shy
        ldy dir_y,x
        jsr offset
        cmp #24
        bcs @next
        ldy tmp2
        cpy #24
        bcs @next
        stx idx
        sta cell                        ; byte = (y/8*3 + x/8)*8 + (y & 7)
        and #$18
        sta col
        asl
        adc col
        sta col
        tya
        and #$18
        adc col
        sta col
        lda cell
        and #7
        ora col
        tax
        tya
        and #7
        tay
        lda bitmask,y
        ora BURSTCH,x
        sta BURSTCH,x
        ldx idx
@next:  dex
        bpl @s
        rts

; A = centre, Y = direction (0, 1 or $FF), X = spark number
offset:
        cpy #0
        beq @done
        sty col
        sta cell
        txa
        and #1                          ; odd sparks are diagonal
        beq @straight
        lda tmp
        bne @have
@straight:
        lda tile
@have:  bit col
        bpl @plus
        eor #$FF
        sec
        adc cell
        rts
@plus:  clc
        adc cell
@done:  rts

show_burst:
        lda #8
        sta idx
@c:     ldx idx
        lda box_row,x
        clc
        adc srow
        tax
        jsr row_ptr
        ldx idx
        lda box_col,x
        clc
        adc sx
        tay
        txa
        clc
        adc #CH_BURST
        sta (ptr),y
        ldx count
        lda spark_col-1,x
        sta (cptr),y
        dec idx
        bpl @c
        rts

escape:
@l:     lda fuel                        ; one point for each unit of fuel left
        ora fuel+1
        ora fuel+2
        beq @done
        lda #4
        sta count
@u:     jsr burn
        bcc @show
        ldx #4
        jsr add_point
        dec count
        bne @u
@show:  jsr draw_status
        lda fuel+2
        asl
        asl
        ora #$C0
        sta $900C
        jsr wait_frame
        jmp @l
@done:  sta $900C
        jsr reset_presents
        inc stage
        jsr text_screen
        lda #t_esc-texts
        jsr print
        jmp pause

; One-time set-up, kept in character memory that is only written once the game
; is running: the unused and explosion characters, then the sleigh buffer.
; Nothing here may be called again after main.
.segment "INIT2"                        ; $1CE8-$1D47
init:
        ldx #79                         ; digits and three letters
@dig:   lda CHARROM+48*8,x
        sta CHARSET+CH_0*8,x
        dex
        bpl @dig
        ldx #7
@let:   lda CHARROM+12*8,x
        sta CHARSET+CH_L*8,x
        lda CHARROM+6*8,x
        sta CHARSET+CH_F*8,x
        lda CHARROM+19*8,x
        sta CHARSET+CH_S*8,x
        dex
        bpl @let
        ldx #3*ENTRY-1                  ; empty table: dots and noughts
        lda #'.'
@dots:  sta TABLE,x
        dex
        bpl @dots
        ldx #4
        lda #0
@zero:  sta TABLE,x
        sta TABLE+ENTRY,x
        sta TABLE+2*ENTRY,x
        dex
        bpl @zero
        sta beeptm
        sta acc
        sta $900A
        sta $900B
        sta $900C
        sta $900D
        lda #6                          ; NTSC position for 20 x 25
        sta $9000
        lda #21
        sta $9001
        jmp init_vic

.segment "INIT1"                        ; $1C60-$1C7F
init_vic:
        lda #$80+20                     ; screen at $1E00
        sta $9002
        lda #25*2
        sta $9003
        lda #$08
        sta $900F
        ldy #$F0                        ; the loader left the volume at 0 or 15
        lda $900E
        and #$0F
        beq @quiet
        ldy #$FF
@quiet: sty sndmask
        jmp volume_full

; Code in the 128 bytes above the last character in use ($1D80-$1DFF)
.segment "HIGH"
; A = pixel position, X = highest first cell -> X = first cell, Y = A - X*8
box_axis:
        sta tmp2
        lsr
        lsr
        lsr
        sec
        sbc #1
        bcs @low
        lda #0
@low:   stx cell
        cmp cell
        bcc @ok
        txa
@ok:    tax
        asl
        asl
        asl
        sta cell
        lda tmp2
        sec
        sbc cell
        tay
        rts

insert:                                 ; put score in the table; rank < 0 if not
        ldx #0
@entry: stx rank
        ldy #0
@cmp:   lda score,y
        cmp TABLE,x
        bcc @lower
        bne @place
        inx
        iny
        cpy #5
        bne @cmp
@lower: lda rank
        clc
        adc #ENTRY
        tax
        cpx #3*ENTRY
        bne @entry
        lda #$FF
        sta rank
        rts
@place: ldx #2*ENTRY                    ; move this and later entries down
@move:  cpx rank
        beq @store
        dex
        lda TABLE,x
        sta TABLE+ENTRY,x
        jmp @move
@store: ldy #0
@d:     lda score,y
        sta TABLE,x
        inx
        iny
        cpy #5
        bne @d
        lda #'.'
@dot:   sta TABLE,x
        inx
        iny
        cpy #ENTRY
        bne @dot
        rts

name_at:                                ; X = rank + len
        lda rank
        clc
        adc len
        tax
        rts

.segment "CODE"
; ---------------------------------------------------------------- tables
.segment "RODATA"
rows_lo:  .repeat 25, i
            .byte <(SCREEN+i*20)
          .endrepeat
bitmask:  .byte $80,$40,$20,$10,$08,$04,$02,$01
pairmask: .byte $C0,$C0,$30,$30,$0C,$0C,$03,$03
; Z, X, RETURN, SPACE: $9120 column select and $9121 row bit (KERNAL table at $EC5E)
; explosion: eight directions, 3 x 3 box, colour for each radius
dir_x:    .byte 1, 1, 0, $FF, $FF, $FF, 0, 1
dir_y:    .byte 0, 1, 1, 1, 0, $FF, $FF, $FF
box_row:  .byte 0,0,0, 1,1,1, 2,2,2
box_col:  .byte 0,1,2, 0,1,2, 0,1,2
spark_col:.byte 1,1,1, 7,7,7, 2,2
over_rom: .byte 7*8, 1*8, 13*8, 5*8, 15*8, 22*8, 18*8
over_dest:
          .repeat 7, i
            .byte <(CHARSET+(CH_OVER+i)*8)
          .endrepeat
over_text:.byte CH_OVER,CH_OVER+1,CH_OVER+2,CH_OVER+3,0,0
          .byte CH_OVER+4,CH_OVER+5,CH_OVER+3,CH_OVER+6
key_col:  .byte $EF, $F7, $FD, $EF
key_row:  .byte $02, $04, $80, $01
key_in:   .byte IN_LEFT, IN_RIGHT, IN_FIRE, IN_FIRE
lab_col:  .byte 6, 12, 17
lab_char: .byte CH_L, CH_F, CH_S

; screen offset (first page only), colour, text, 0; $FF ends a group
texts:
t_over:   .byte 6*20+2, 3, "YOUR SCORE", 0
t_none:   .byte $FF
t_name:   .byte 2*20+3, 7, "SANTA'S SLEIGH", 0, 4*20+2, 3, "BY ANDREW WAITE", 0, $FF
t_fire:   .byte 12*20+5, 5, "PRESS FIRE", 0, $FF
t_ask:    .byte 12*20+5, 5, "YOUR NAME?", 0, $FF
t_esc:    .byte 8*20+1, 1, "YOU ESCAPE TO FIND", 0, 10*20+2, 1, "MORE PRESENTS...", 0, $FF

.include "vicu.inc"
