; Santa's Sleigh - C64 conversion of the BBC Micro BASIC game
; by Andrew Waite, (c) The Micro User.
; Line numbers in comments refer to the original BASIC program.

.setcpu "6502"

SCREEN  = $0400
COLRAM  = $D800
SPRITES = $3000
CHARSET = $3800
SPRPTR  = SCREEN + $3F8
GETIN   = $FFE4

; Length of a game tick in TENTHS of a video frame, for screen 1, 2 and 3+.
; The BASIC original has no timer, so these are tuned by play: bigger = slower.
TICK1 = 26
TICK2 = 26
TICK3 = 39

BEEPLEN = 15            ; SOUND duration 5 = a quarter of a second

IN_LEFT  = 1
IN_RIGHT = 2
IN_FIRE  = 4

NHI     = 10
NAMELEN = 20

.segment "ZEROPAGE": zeropage
ptr:    .res 2
ptr2:   .res 2
src:    .res 2
tmp:    .res 2
xpos:   .res 2          ; world units: 1280 wide, 800 high, y upwards
ypos:   .res 2
px:     .res 2          ; probe point
py:     .res 2
speed:  .res 1          ; signed
fuel:   .res 2
score:  .res 2
lives:  .res 1
stage:  .res 1
tres:   .res 1          ; presents collected on this screen
taken:  .res 8
extra:  .res 1
face:   .res 1          ; 0 right, 1 left
walk:   .res 1
started:.res 1          ; gravity waits for the first control input
input:  .res 1
alive:  .res 1          ; 0 once this screen is over (out%)
sy:     .res 1          ; spider
su:     .res 1
by:     .res 1          ; bouncers
bup:    .res 1
pa:     .res 1          ; corner colours
pb:     .res 1
pc_:    .res 1
pd:     .res 1
sound:  .res 1
seed:   .res 2
cnt:    .res 2
tile:   .res 1
col:    .res 1
row:    .res 1
num:    .res 2
digits: .res 5
rank:   .res 1
len:    .res 1
idx:    .res 1
acc:    .res 1          ; tick timing, tenths of a frame
beeptm: .res 1          ; frames left of the current beep

.segment "BSS"
hiscore_lo: .res NHI+1
hiscore_hi: .res NHI+1
hinames:    .res (NHI+1)*NAMELEN

.segment "LOADADDR"
        .word $0801
.segment "EXEHDR"
        .word nextline
        .word 10
        .byte $9E, "2061", 0
nextline:
        .word 0

.segment "STARTUP"
        jmp main

.segment "CODE"

; ---------------------------------------------------------------- main flow
main:
        cld
        ldx #$FF
        txs
        jsr init
        jsr instructions
newgame:                                ; 60-120
        lda #4
        sta lives
        lda #0
        sta score
        sta score+1
        sta tres
        sta extra
        lda #1
        sta stage
        jsr reset_presents
play:                                   ; 130-570
        jsr new_screen
        sei
@loop:  jsr wait_tick
        jsr read_input
        jsr tick
        lda alive
        bne @loop
        lda lives
        bne play
        jsr game_over
        jsr high_scores
        jmp newgame

init:
        sei
        lda #0
        sta $D020
        sta $D021
        sta $D015
        lda #$33                        ; character ROM visible
        sta $01
        ldx #0
@rom:   lda $D000,x                     ; upper case letters and digits
        sta CHARSET,x
        lda $D100,x
        sta CHARSET+$100,x
        inx
        bne @rom
        lda #$37
        sta $01
        ldx #0
@tc:    lda tile_chars,x
        sta CHARSET+64*8,x
        inx
        cpx #NTILES*16
        bne @tc
        ldx #0
@spr:   lda sprite_data,x
        sta SPRITES,x
        inx
        bne @spr
        lda #2                          ; shared multicolours: red, yellow
        sta $D022
        sta $D025
        lda #7
        sta $D023
        sta $D026
        ldx #$18                        ; clear SID
        lda #0
@sid:   sta $D400,x
        dex
        bpl @sid
        lda #$09                        ; voice 1 thrust
        sta $D405
        lda #$00
        sta $D406
        lda #$0A                        ; voice 2 beeps
        sta $D40C
        lda #$89
        sta $D40D
        lda #$08
        sta $D40A
        lda #$0C                        ; voice 3 explosion
        sta $D413
        lda #$0C
        sta $D414
        lda #15
        sta $D418
        lda #0
        sta acc
        sta beeptm
        lda #1
        sta sound
        lda $D012
        ora #1
        sta seed
        lda #$A5
        sta seed+1
        lda #128                        ; stop SHIFT+C= changing character set
        sta $0291
        ldx #1                          ; 840-890
@hi:    jsr default_entry
        inx
        cpx #NHI+1
        bne @hi
        lda #0                          ; entry 0 is empty
        sta hiscore_lo
        sta hiscore_hi
        ldx #NAMELEN-1
        lda #' '
@e0:    sta hinames,x
        dex
        bpl @e0
        rts

default_entry:                          ; X = rank; keeps X
        txa
        pha
        jsr name_ptr
        ldy #NAMELEN-1
        lda #' '
@sp:    sta (ptr),y
        dey
        bpl @sp
        ldy #DEFAULT_NAME_LEN-1
@nm:    lda default_name,y
        sta (ptr),y
        dey
        bpl @nm
        pla
        tax
        lda #<1100                      ; 1100-100*N
        sta num
        lda #>1100
        sta num+1
        txa
        tay
@sub:   sec
        lda num
        sbc #100
        sta num
        lda num+1
        sbc #0
        sta num+1
        dey
        bne @sub
        lda num
        sta hiscore_lo,x
        lda num+1
        sta hiscore_hi,x
        rts

name_ptr:                               ; X = rank -> ptr; keeps X
        lda #<hinames
        sta ptr
        lda #>hinames
        sta ptr+1
        txa
        beq @done
        tay
@add:   clc
        lda ptr
        adc #NAMELEN
        sta ptr
        bcc @nc
        inc ptr+1
@nc:    dey
        bne @add
@done:  rts

reset_presents:
        ldx #7
        lda #0
@l:     sta taken,x
        dex
        bpl @l
        rts

; ---------------------------------------------------------------- screen setup
new_screen:                             ; 140-555
        sei
        lda #$0B                        ; blank while drawing
        sta $D011
        lda #0
        sta $D015
        lda #$1E                        ; screen $0400, characters $3800
        sta $D018
        lda #$D8                        ; multicolour text
        sta $D016
        ldx #0
@col:   lda #9                          ; multicolour, bit pair 11 = white
        sta COLRAM,x
        sta COLRAM+$100,x
        sta COLRAM+$200,x
        sta COLRAM+$2E8,x
        inx
        bne @col
        lda #<level
        sta src
        lda #>level
        sta src+1
        lda #0
        sta row
@rows:  lda #0
        sta col
@cols:  ldy col
        lda (src),y
        ldx row
        jsr put_tile
        inc col
        lda col
        cmp #20
        bne @cols
        clc
        lda src
        adc #20
        sta src
        bcc @nc
        inc src+1
@nc:    inc row
        lda row
        cmp #25
        bne @rows
        ldx #7                          ; 400-460
@pr:    lda taken,x
        bne @skip
        stx idx
        lda pr_col,x
        sta col
        lda pr_row,x
        tax
        lda #T_PRESENT
        jsr put_tile
        ldx idx
        lda pr_row,x
        tax
        dex
        lda #T_PRTOP
        jsr put_tile
        ldx idx
@skip:  dex
        bpl @pr
        jsr draw_status

        lda #10                         ; 500-530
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
        lda #40                         ; same place in the shaft as Y=200
        sta ypos
        lda #<400
        sta fuel
        lda #>400
        sta fuel+1
        lda #0
        sta ypos+1
        sta su
        sta speed
        sta walk
        sta face
        sta started
        jsr draw_fuel
        lda #2                          ; sleigh: red
        sta $D027
        lda #1                          ; explosion: white
        sta $D028
        lda #3
        sta $D01C                       ; both sprites multicolour
        jsr place_sprite
        lda #1
        sta $D015
        lda #$1B
        sta $D011
        rts

; A = tile, X = row, col = BBC column (0-19).  Draws two C64 cells.
put_tile:
        sta tile
        jsr row_ptr
        lda col
        asl
        tay
        lda tile
        asl
        clc
        adc #64
        sta (ptr),y
        iny
        clc
        adc #1
        sta (ptr),y
        rts

row_ptr:                                ; X = row -> ptr (screen), ptr2 (colour)
        lda rows_lo,x
        sta ptr
        sta ptr2
        lda rows_hi,x
        sta ptr+1
        clc
        adc #>(COLRAM-SCREEN)
        sta ptr2+1
        rts

; Draw a hires status string: src = codes ending 255, Y = column on row 24
status_text:
        sty col
        ldy #0
@l:     lda (src),y
        cmp #255
        beq @done
        sty tmp
        ldy col
        sta SCREEN+24*40,y
        lda #1
        sta COLRAM+24*40,y
        inc col
        ldy tmp
        iny
        bne @l
@done:  rts

.macro STATUS str, column
        lda #<str
        sta src
        lda #>str
        sta src+1
        ldy #column
        jsr status_text
.endmacro

draw_status:                            ; 210-290
        STATUS s_score, 2
        STATUS s_lives, 14
        STATUS s_fuel, 24
        STATUS s_screen, 33
        lda stage                       ; screen number, up to two digits
        sta num
        lda #0
        sta num+1
        jsr to_digits
        lda digits+3
        ldy #36
        cmp #'0'
        beq @one
        jsr status_digit
        iny
@one:   lda digits+4
        jsr status_digit
        jsr draw_score
draw_lives:
        lda lives
        ora #'0'
        ldy #15
status_digit:                           ; A = code, Y = column; red
        sta SCREEN+24*40,y
        lda #2
        sta COLRAM+24*40,y
        rts

draw_score:
        lda score
        sta num
        lda score+1
        sta num+1
        jsr to_digits
        ldx #0
        ldy #8
@l:     lda digits,x
        jsr status_digit
        iny
        inx
        cpx #5
        bne @l
        rts

draw_fuel:
        lda fuel
        sta num
        lda fuel+1
        sta num+1
        jsr to_digits
        ldx #2
        ldy #29
@l:     lda digits,x
        jsr status_digit
        iny
        inx
        cpx #5
        bne @l
        rts

to_digits:                              ; num -> five ASCII digits
        ldx #0
@next:  ldy #'0'
@sub:   sec
        lda num
        sbc pow_lo,x
        sta tmp
        lda num+1
        sbc pow_hi,x
        bcc @done
        sta num+1
        lda tmp
        sta num
        iny
        bne @sub
@done:  tya
        sta digits,x
        inx
        cpx #5
        bne @next
        rts

; ---------------------------------------------------------------- input, timing
wait_frame:
@a:     lda $D012
        cmp #251
        beq @a
@b:     lda $D012
        cmp #251
        bne @b
        lda beeptm                      ; end a beep when its time is up
        beq @done
        dec beeptm
        bne @done
        jsr snd_off
@done:  rts

wait_tick:
        ldx stage
        cpx #4
        bcc @ok
        ldx #3
@ok:    stx cnt
@l:     jsr wait_frame
        clc
        lda acc
        adc #10
        sta acc
        ldx cnt
        cmp ticklen-1,x
        bcc @l
        sbc ticklen-1,x                 ; carry the remainder to the next tick
        sta acc
        lda #$80                        ; end the thrust noise
        sta $D404
        rts

wait_frames:                            ; A = frames
        sta cnt
@l:     jsr wait_frame
        dec cnt
        bne @l
        rts

read_input:                             ; 920-1080
        lda #0
        sta input
        lda #$FF
        sta $DC02
        sta $DC00
        lda #0
        sta $DC03
        lda $DC00                       ; joystick port 2
        and #$04
        bne @nl
        lda #IN_LEFT
        sta input
@nl:    lda $DC00
        and #$08
        bne @nr
        lda input
        ora #IN_RIGHT
        sta input
@nr:    lda $DC00
        and #$10
        bne @keys
        lda input
        ora #IN_FIRE
        sta input
@keys:  lda #$FD                        ; Z
        sta $DC00
        lda $DC01
        and #$10
        bne @nz
        lda input
        ora #IN_LEFT
        sta input
@nz:    lda #$FB                        ; X
        sta $DC00
        lda $DC01
        and #$80
        bne @nx
        lda input
        ora #IN_RIGHT
        sta input
@nx:    lda #$FE                        ; RETURN
        sta $DC00
        lda $DC01
        and #$02
        bne @nf
        lda input
        ora #IN_FIRE
        sta input
@nf:    lda #$7F                        ; SPACE
        sta $DC00
        lda $DC01
        and #$10
        bne @ns
        lda input
        ora #IN_FIRE
        sta input
@ns:    rts

space_or_fire:                          ; Z set if fire, space or RETURN held
        lda #$FF
        sta $DC02
        sta $DC00
        lda #0
        sta $DC03
        lda $DC00
        and #$10
        beq @done
        lda #$7F
        sta $DC00
        lda $DC01
        and #$10
        beq @done
        lda #$FE                        ; RETURN
        sta $DC00
        lda $DC01
        and #$02
@done:  rts

; ---------------------------------------------------------------- one game step
tick:                                   ; PROCgame, 1120-1260
        lda started
        bne @go
        lda input
        bne @begin
        rts
@begin: inc started
@go:    lda input                       ; 1140
        and #IN_LEFT
        beq @notl
        sec
        lda xpos
        sbc #12
        sta xpos
        lda xpos+1
        sbc #0
        sta xpos+1
        lda #1
        sta face
        bne @thrust
@notl:  lda input
        and #IN_RIGHT
        beq @thrust
        clc
        lda xpos
        adc #12
        sta xpos
        bcc @r
        inc xpos+1
@r:     lda #0
        sta face
@thrust:                                ; 1150
        lda input
        and #IN_FIRE
        beq @move
        lda fuel
        ora fuel+1
        beq @move
        lda speed
        bmi @add
        cmp #100
        bcs @burn
@add:   inc speed
        inc speed
@burn:  lda fuel
        bne @f
        dec fuel+1
@f:     dec fuel
        jsr snd_thrust
@move:  ldx #0                          ; 1160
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
        bne @draw
        dec speed
@draw:  jsr place_sprite                ; 1170-1190
        lda stage
        cmp #2
        bcc @nobad
        jsr spider
        lda stage
        cmp #3
        bcc @nobad
        jsr bouncers
@nobad: jsr draw_fuel

        jsr corners                     ; 1200
        lda #0                          ; 1210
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
        lda walk                        ; 1220
        beq @air
        lda pa
        ora pb
        beq @done
@air:   lda pa                          ; 1230
        ora pb
        ora pc_
        ora pd
        beq @done
        lda pc_                         ; 1240
        cmp #$FF
        bne @tre
        lda tres
        cmp #8
        bne @tre
        jsr escape
        lda #0
        sta alive
@done:  rts
@tre:   lda tres                        ; 1250
        pha
        jsr treasure
        pla
        clc
        adc #1
        cmp tres
        beq @done
        jsr explode                     ; 1260
        lda #0
        sta alive
        rts

corners:
        lda xpos
        sta px
        lda xpos+1
        sta px+1
        lda ypos
        sta py
        lda ypos+1
        sta py+1
        jsr point
        sta pa
        jsr probe_right
        jsr point
        sta pb
        sec
        lda ypos
        sbc #32
        sta py
        lda ypos+1
        sbc #0
        sta py+1
        jsr point
        sta pd
        lda xpos
        sta px
        lda xpos+1
        sta px+1
        jsr point
        sta pc_
        rts

probe_right:
        clc
        lda xpos
        adc #56
        sta px
        lda xpos+1
        adc #0
        sta px+1
        rts

; BASIC's POINT(): colour 0-3 of the background at (px,py), $FF off screen
point:
        lda px+1
        cmp #>1280                      ; also catches negative values
        bcs @off
        lda py+1
        cmp #>800
        bcc @yok
        bne @off
        lda py
        cmp #<800
        bcs @off
@yok:   sec                             ; pixel line = (799-py)/4
        lda #<799
        sbc py
        sta tmp
        lda #>799
        sbc py+1
        lsr
        ror tmp
        lsr
        ror tmp
        lda px                          ; pixel column = px/8, 0-159
        sta tmp+1
        lda px+1
        lsr
        ror tmp+1
        lsr
        ror tmp+1
        lsr
        ror tmp+1
        lda tmp                         ; character row
        lsr
        lsr
        lsr
        tax
        jsr row_ptr
        lda tmp+1
        lsr
        lsr
        tay
        lda (ptr),y                     ; character code -> definition
        sta ptr2
        lda #0
        asl ptr2
        rol
        asl ptr2
        rol
        asl ptr2
        rol
        clc
        adc #>CHARSET
        sta ptr2+1
        lda tmp
        and #7
        tay
        lda tmp+1
        and #3
        tax
        lda (ptr2),y
@sh:    cpx #3
        beq @mask
        lsr
        lsr
        inx
        bne @sh
@mask:  and #3
        rts
@off:   lda #$FF
        rts

place_sprite:
        lda xpos                        ; x = 24 + xpos/4
        sta tmp
        lda xpos+1
        cmp #$80
        ror
        ror tmp
        cmp #$80
        ror
        ror tmp
        sta tmp+1
        clc
        lda tmp
        adc #24
        sta $D000
        sta $D002
        lda tmp+1
        adc #0
        and #1
        beq @lo
        lda #3
@lo:    sta $D010
        sec                             ; y = 50 + (799-ypos)/4
        lda #<799
        sbc ypos
        sta tmp
        lda #>799
        sbc ypos+1
        cmp #$80
        ror
        ror tmp
        cmp #$80
        ror
        ror tmp
        clc
        lda tmp
        adc #50
        sta $D001
        sec
        sbc #8
        sta $D003
        lda face
        clc
        adc #SPRITES/64
        sta SPRPTR
        rts

; ---------------------------------------------------------------- presents
treasure:                               ; PROCtreasure
        lda #0
        sta idx
@l:     ldx idx
        lda taken,x
        bne @next
        cpx #4
        bcs @right
        sec                             ; left side: X <= tx
        lda pr_tx_lo,x
        sbc xpos
        lda pr_tx_hi,x
        sbc xpos+1
        bmi @next
        bpl @height
@right: clc                             ; right side: X+40 >= tx
        lda xpos
        adc #40
        sta tmp
        lda xpos+1
        adc #0
        sta tmp+1
        sec
        lda tmp
        sbc pr_tx_lo,x
        lda tmp+1
        sbc pr_tx_hi,x
        bmi @next
@height:
        sec                             ; ty-8 < Y < ty+36
        lda ypos
        sbc pr_ty_lo,x
        sta tmp
        lda ypos+1
        sbc pr_ty_hi,x
        sta tmp+1
        clc                             ; d = Y-ty+7 must be 0..42
        lda tmp
        adc #7
        sta tmp
        lda tmp+1
        adc #0
        bne @next
        lda tmp
        cmp #43
        bcs @next
        jsr collect
@next:  inc idx
        lda idx
        cmp #8
        bne @l
        rts

collect:                                ; PROCscore
        ldx idx
        lda #1
        sta taken,x
        inc tres
        lda pr_col,x
        sta col
        lda pr_row,x
        pha
        tax
        lda #T_LEDGE
        jsr put_tile
        pla
        tax
        dex
        lda #T_BLANK
        jsr put_tile
        clc
        lda score
        adc #100
        sta score
        bcc @s
        inc score+1
@s:     lda #100
        jsr snd_beep
        jsr draw_score
        jsr check_extra
        lda #0
        sta speed
        rts

check_extra:                            ; 1450
        lda extra
        bne @no
        lda score
        cmp #<2000
        lda score+1
        sbc #>2000
        bcc @no
        inc lives
        inc extra
        jsr draw_lives
        lda #3
        sta len
@b:     lda #200
        jsr snd_beep
        lda #15
        jsr wait_frames
        jsr snd_off
        lda #3
        jsr wait_frames
        dec len
        bne @b
@no:    rts

; ---------------------------------------------------------------- enemies
spider:                                 ; PROCspider
        lda su
        beq @down
        lda sy
        lsr
        tay
        ldx rowmap,y
        lda #9
        sta col
        lda #T_BLANK
        jsr put_tile
        inc col
        lda #T_BLANK
        jsr put_tile_again
        dec sy
        jmp @body
@down:  lda sy
        lsr
        tay
        ldx rowmap,y
        lda #9
        sta col
        lda #T_THREADL
        jsr put_tile
        inc col
        lda #T_THREADR
        jsr put_tile_again
        inc sy
@body:  lda sy
        lsr
        tay
        ldx rowmap,y
        lda #9
        sta col
        lda #T_SPIDERL
        jsr put_tile
        inc col
        lda #T_SPIDERR
        jsr put_tile_again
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

put_tile_again:                         ; same row as the previous put_tile
        sta tile
        lda col
        asl
        tay
        lda tile
        asl
        clc
        adc #64
        sta (ptr),y
        iny
        clc
        adc #1
        sta (ptr),y
        rts

; Draw the pair A,A+1 (or blanks if A=0) at column col, BBC row Y
pair:
        sta idx
        ldx rowmap,y
        jsr put_tile
        inc col
        lda idx
        beq @blank
        clc
        adc #1
@blank: jmp put_tile_again

bouncers:                               ; PROCbouncer
        lda #T_BLANK
        jsr both
        lda by                          ; 1820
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
        jmp @draw
@dn:    inc by
@draw:  lda #T_BOUNCEL
both:   pha
        ldy #4
        sty col
        ldy by
        jsr pair
        lda #14
        sta col
        sec
        lda #25
        sbc by
        tay
        pla
        jmp pair

; ---------------------------------------------------------------- endings
explode:                                ; PROCexplode
        dec lives
        lda #$80
        sta $D412
        lda #$08
        sta $D40F
        lda #$81
        sta $D412
        lda #3
        sta $D015
        lda #90                         ; about a second and a half
        sta len
@l:     lda len
        lsr
        lsr
        and #1
        clc
        adc #SPRITES/64+2
        sta SPRPTR+1
        jsr wait_frame
        dec len
        bne @l
        lda #$80
        sta $D412
        lda #0
        sta $D015
        rts

escape:                                 ; PROCend
        lda #0
        sta $D015
@l:     lda fuel+1
        bne @four
        lda fuel
        cmp #5
        bcs @four
        clc
        adc score
        sta score
        bcc @z
        inc score+1
@z:     lda #0
        sta fuel
        beq @show
@four:  clc
        lda score
        adc #4
        sta score
        bcc @s
        inc score+1
@s:     sec
        lda fuel
        sbc #4
        sta fuel
        bcs @show
        dec fuel+1
@show:  jsr draw_score
        jsr draw_fuel
        sec
        lda #200
        sbc fuel
        jsr snd_beep
        jsr wait_frame
        lda fuel
        ora fuel+1
        bne @l
        jsr snd_off
        jsr reset_presents
        lda #0
        sta tres
        jsr text_screen
        lda #<pg_escape
        ldx #>pg_escape
        jsr print_page
        inc stage
        lda #150
        jmp wait_frames

game_over:                              ; 580-620
        lda #0
        sta $D015
        sta idx
@l:     lda #12
        jsr wait_frames
        ldx idx
        txa
        asl
        tay
        lda s_over,x
        sta SCREEN+15*40+10,y
        lda #32
        sta SCREEN+15*40+11,y
        lda #1
        sta COLRAM+15*40+10,y
        sta COLRAM+15*40+11,y
        inc idx
        lda idx
        cmp #10
        bne @l
        lda #150
        jmp wait_frames

; ---------------------------------------------------------------- sound
snd_thrust:
        lda #$00
        sta $D400
        lda #$18
        sta $D401
        lda #$81
        sta $D404
        rts

snd_beep:                               ; A = BBC pitch
        tax
        lda freq_lo,x
        sta $D407
        lda freq_hi,x
        sta $D408
        lda #$40
        sta $D40B
        lda #$41
        sta $D40B
        lda #BEEPLEN
        sta beeptm
        rts

snd_off:
        lda #$40
        sta $D40B
        rts

; ---------------------------------------------------------------- text screens
text_screen:                            ; 40-column upper/lower case, cleared
        lda #0
        sta $D015
        lda #$17
        sta $D018
        lda #$C8
        sta $D016
        lda #$1B
        sta $D011
        ldx #0
@l:     lda #' '
        sta SCREEN,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$2E8,x
        inx
        bne @l
        rts

print_page:                             ; A/X = page table
        sta src
        stx src+1
@item:  ldy #0
        lda (src),y
        sta ptr
        iny
        lda (src),y
        cmp #255
        beq @done
        clc
        adc #>SCREEN
        sta ptr+1
        adc #>(COLRAM-SCREEN)
        sta ptr2+1
        lda ptr
        sta ptr2
        iny
        lda (src),y
        sta tile
        clc
        lda src
        adc #3
        sta src
        bcc @a
        inc src+1
@a:     ldy #0
@ch:    lda (src),y
        cmp #255
        beq @end
        sta (ptr),y
        lda tile
        sta (ptr2),y
        iny
        bne @ch
@end:   tya
        sec                             ; skip the terminator too
        adc src
        sta src
        bcc @item
        inc src+1
        bne @item
@done:  rts

.macro PAGE name
        lda #<name
        ldx #>name
        jsr print_page
.endmacro

instructions:                           ; PROCinst
        jsr text_screen
        PAGE pg_inst
        PAGE pg_sound
        jsr flush_keys
@yn:    jsr GETIN
        cmp #'Y'
        beq @chosen
        cmp #'N'
        bne @yn
        lda #0
        sta sound
        sta $D418
@chosen:
        PAGE pg_press
        sei
@w:     jsr space_or_fire
        bne @w
@up:    jsr space_or_fire               ; or it would thrust at once
        beq @up
        rts

flush_keys:
        lda #0
        sta $C6
        lda #$FF
        sta $DC02
        lda #0
        sta $DC03
        cli
        rts

random:                                 ; 16-bit LFSR
        lsr seed+1
        ror seed
        bcc @done
        lda seed+1
        eor #$B4
        sta seed+1
@done:  lda seed
        rts

; ---------------------------------------------------------------- high scores
insert_score:                           ; 630-650: rank = 0 if not placed
        lda #0
        sta rank
        ldx #8
@l:     lda hiscore_lo,x
        cmp score
        lda hiscore_hi,x
        sbc score+1
        bcs @done                       ; table entry >= score
        stx rank
        dex
        bne @l
@done:  lda rank
        beq @out
        ldx #8                          ; shift lower entries down
@s:     cpx rank
        beq @put
        lda hiscore_lo-1,x
        sta hiscore_lo,x
        lda hiscore_hi-1,x
        sta hiscore_hi,x
        dex
        jsr name_ptr
        lda ptr
        sta src
        lda ptr+1
        sta src+1
        inx
        jsr name_ptr
        ldy #NAMELEN-1
@c:     lda (src),y
        sta (ptr),y
        dey
        bpl @c
        dex
        bne @s
@put:   lda score
        sta hiscore_lo,x
        lda score+1
        sta hiscore_hi,x
        jsr name_ptr
        ldy #NAMELEN-1
        lda #'.'
@d:     sta (ptr),y
        dey
        bpl @d
@out:   rts

print_table:                            ; PROCprinthi
        jsr text_screen
        PAGE pg_hi
        lda #1
        sta idx
@l:     lda idx                         ; screen row 2*N+2
        asl
        clc
        adc #2
        tax
        jsr row_ptr
        lda idx
        and #7
        tax
        lda teletext,x
        sta tile
        ldy #39
@c:     sta (ptr2),y
        dey
        bpl @c
        lda idx
        ora #'0'
        ldy #1
        sta (ptr),y
        ldx idx
        lda hiscore_lo,x
        sta num
        lda hiscore_hi,x
        sta num+1
        lda ptr                         ; keep the screen row
        pha
        lda ptr+1
        pha
        jsr name_ptr
        lda ptr
        sta src
        lda ptr+1
        sta src+1
        pla
        sta ptr+1
        pla
        sta ptr
        ldy #4
        sty col
        ldy #0
@n:     lda (src),y
        sty len
        ldy col
        sta (ptr),y
        inc col
        ldy len
        iny
        cpy #NAMELEN
        bne @n
        ldy #4+NAMELEN
        lda #'.'
@dots:  sta (ptr),y
        iny
        cpy #33
        bne @dots
        jsr to_digits
        ldy #33
        jsr print_number
        inc idx
        lda idx
        cmp #9
        bne @l
        rts

print_number:                           ; digits to (ptr),y without leading zeros
        ldx #0
@skip:  lda digits,x
        cmp #'0'
        bne @p
        inx
        cpx #4
        bne @skip
@p:     lda digits,x
        sta (ptr),y
        iny
        inx
        cpx #5
        bne @p
        rts

high_scores:                            ; PROChi
        jsr insert_score
        jsr print_table
        lda rank
        beq @notin
        PAGE pg_name
        jsr enter_name
        jsr print_table
        jmp @again
@notin: PAGE pg_yours
        lda score
        sta num
        lda score+1
        sta num+1
        jsr to_digits
        ldx #20
        jsr row_ptr
        ldy #24
        jsr print_number
@again: PAGE pg_again
        sei
@rel:   jsr space_or_fire               ; let go first
        beq @rel
@w:     jsr wait_frame                  ; sparkle down the left side, 2060
        jsr random
        and #7
        asl
        clc
        adc #4
        tax
        jsr row_ptr
        jsr random
        and #7
        tax
        lda teletext,x
        ldy #0
        sta (ptr2),y
        lda #$2A
        sta (ptr),y
        jsr space_or_fire
        bne @w
@up:    jsr space_or_fire
        beq @up
        rts

enter_name:
        lda rank                        ; row 2*rank+2, column 4
        asl
        clc
        adc #2
        tax
        jsr row_ptr
        lda ptr
        clc
        adc #4
        sta src
        lda ptr+1
        adc #0
        sta src+1
        lda #0
        sta len
        jsr flush_keys
@show:  ldy len
        cpy #NAMELEN
        beq @key
        lda #$A0                        ; cursor
        sta (src),y
@key:   jsr GETIN
        cmp #0
        beq @key
        cmp #13
        beq @done
        cmp #20
        bne @char
        ldy len
        beq @key
        cpy #NAMELEN
        beq @bk
        lda #'.'
        sta (src),y
@bk:    dec len
        jmp @show
@char:  cmp #$C1                        ; shifted letters -> upper case
        bcc @plain
        cmp #$DB
        bcs @key
        and #$7F
        bne @store
@plain: cmp #$20
        bcc @key
        cmp #$40
        bcc @store
        cmp #$41
        bcc @key
        cmp #$5B
        bcs @key
        sec
        sbc #$40
@store: ldy len
        cpy #NAMELEN
        beq @key
        sta (src),y
        inc len
        jmp @show
@done:  ldx rank
        jsr name_ptr
        ldy #NAMELEN-1
        lda #' '
@clr:   sta (ptr),y
        dey
        bpl @clr
        ldy len
        beq @out
        dey
@cp:    lda (src),y
        sta (ptr),y
        dey
        bpl @cp
@out:   rts

; ---------------------------------------------------------------- tables
.segment "RODATA"
ticklen:  .byte TICK1, TICK2, TICK3
pow_lo:   .byte <10000, <1000, <100, <10, <1
pow_hi:   .byte >10000, >1000, >100, >10, >1
rows_lo:  .repeat 25, i
            .byte <(SCREEN+i*40)
          .endrepeat
rows_hi:  .repeat 25, i
            .byte >(SCREEN+i*40)
          .endrepeat
teletext: .byte 1, 2, 5, 7, 6, 4, 3, 1   ; C64 colours for CHR$128-134
; status line, upper case screen codes
s_score:  .byte 19,3,15,18,5,255                ; SCORE
s_lives:  .byte 12,255                          ; L
s_fuel:   .byte 6,21,5,12,255                   ; FUEL
s_screen: .byte 19,3,18,255                     ; SCR
s_over:   .byte 7,1,13,5,32,32,15,22,5,18       ; GAME  OVER

.include "data.inc"
