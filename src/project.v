/*
 * Copyright (c) 2026 Alexander Co Abad
 * SPDX-License-Identifier: Apache-2.0
 *
 * Philippine flag waving, VGA 640x480 @ 60 Hz, for the Tiny Tapeout micro tile (GF180MCU).
 * A micro tile has clk, rst_n, ui_in[7:0], uo_out[7:0] only (no uio, no ena) and is about 9 % of a 1x2 tile,
 * so the 128x64 bitmap ROM of the original design is replaced by a stylised 64x32 flag built from
 * a few comparators:  blue / red field, white triangle, gold sun with eight rays and three five-point stars, drawn with
 * 8x8-pixel blocks (stars and ray widths use 4-pixel steps), 512x256 pixels. The columns of the flag move up and down with a
 * travelling wave that is pinned at the hoist, and the cloth is shaded: the side of each wave that faces away is darker.
 *
 * uo_out = {hsync, B0, G0, R0, vsync, B1, G1, R1}  (Tiny VGA PMOD, 2 bits per colour = 4 levels: 0, 85, 170, 255)
 * ui_in[0] = 1 freezes the wave.
 *
 * Counter origin: hx = 0 is the left edge of the flag, so the flag needs no horizontal offset logic.
 * hx counts 0..799, the sync pulse is at hx = 592..687 and the visible area at hx = 736..799, 0..575.
 * vy counts 0..524, the flag is at vy ~ 0..288, vsync at vy = 394, 395, the visible area is vy = 429..524, 0..383.
 */

`default_nettype none

module tt_um_alexandercoabad_flag_micro (
    input  wire [7:0] ui_in,    // [0] = freeze the wave
    output wire [7:0] uo_out,   // {hsync, B, G, R, vsync, B, G, R}
    input  wire       clk,      // 25.175 MHz pixel clock
    input  wire       rst_n
);

    // ---------------------------------------------------------------- video timing
    reg [9:0] hx, vy;
    wire hmax = hx[9] & hx[8] & hx[4] & hx[3] & hx[2] & hx[1] & hx[0];   // hx == 799 (only value <= 799 with these bits set)
    wire vmax = vy[9] & vy[3] & vy[2];                                    // vy == 524 (likewise)

    // wave phase: one step every two frames (frame counter, decrementing so the wave travels to the right)
    reg [5:0] ft;
    wire frame_end = hmax & vmax & ~ui_in[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hx <= 10'd0;
            vy <= 10'd0;
            ft <= 6'd0;
        end else begin
            hx <= hmax ? 10'd0 : hx + 10'd1;
            vy <= (hmax & vmax) ? 10'd0 : vy + {9'd0, hmax};
            ft <= ft - {5'd0, frame_end};
        end
    end

    // ---------------------------------------------------------------- wave (stage 1)
    // phase: 16-pixel columns plus time; sine of amplitude 2 rows as sign + magnitude, tapered towards the hoist (no wave at all in the first 224 pixels)
    wire [4:0] ph   = hx[8:4] + ft[5:1];
    wire [2:0] k    = ph[3] ? ~ph[2:0] : ph[2:0];                 // 0..7 distance from the crest side of the sine
    wire [1:0] mag  = k[2] ? 2'd2 : (k[1] | k[0]) ? 2'd1 : 2'd0;   // 0,1,1,1,2,2,2,2
    // taper: flat for hx < 224 (sun, rays and the stars stay undistorted), half amplitude for 224..287, then full
    wire still = ~hx[8] & ~(hx[7] & hx[6] & hx[5]);                // hx[8:5] < 7
    wire half  = ~hx[8] | ~(hx[7] | hx[6] | hx[5]);                // hx[8:5] < 9
    wire [1:0] magt = still ? 2'd0 : half ? {1'b0, mag[1]} : mag;
    wire [2:0] dsp  = ph[4] ? (3'd2 - {1'b0, magt}) : (3'd2 + {1'b0, magt});   // 0..4, 2 = no displacement

    // shade: one dark fold per wave period, 8 columns (128 pixels) wide around the zero crossing that slopes away from the light;
    // no shading at the hoist where the cloth is flat
    wire neg  = ph[3] ^ ph[4];
    wire dk   = neg & (ph[2] == ph[3]) & ~still;

    reg [2:0] dsp_r;
    reg       dark_r;
    always @(posedge clk) begin
        dsp_r  <= dsp;
        dark_r <= dk & ~hmax;                      // no shade on the column after the line end (hx = 799 wraps to 0)
    end

    // ---------------------------------------------------------------- flag (stage 2)
    wire [6:0] u  = vy[9:3] - {4'd0, dsp_r};          // flag row + 32 * (0: inside)
    wire       in = ~hx[9] & (u[6:5] == 2'b00);
    wire [5:0] fx = hx[8:3];                           // 0..63
    wire [4:0] fy = u[4:0];                            // 0..31

    // white triangle: fx < 2 * min(fy, 31 - fy)
    wire [3:0] a   = fy[4] ? ~fy[3:0] : fy[3:0];
    wire       in_tri = (fx[5:1] < {1'b0, a});

    // sun: 8x8 block at fx 12..19, fy 12..19 (centre x = 128, y = 128 pixels: the middle of the white triangle, halfway between
    // the stars at its corners), octagon (|dx| + |dy| <= 4 in block-centred units)
    wire       sun_win = ((fx[5:2] == 4'd3) | (fx[5:2] == 4'd4)) & ((fy[4:2] == 3'd3) | (fy[4:2] == 3'd4));
    wire [1:0] ax = fx[2] ? ~fx[1:0] : fx[1:0];                  // fx 12..19 = local 0..7 with bit 2 inverted
    wire [1:0] ay = fy[2] ? ~fy[1:0] : fy[1:0];
    wire       sun = sun_win & ~((ax[1] & ax[0] & ay[1]) | (ax[1] & ay[1] & ay[0]));

    // sun rays: four straight rays 8 pixels wide (4-pixel steps) and four diagonal blocks
    wire [6:0] h2  = hx[8:2];
    wire ray_v = ((h2 == 7'd31) | (h2 == 7'd32)) & (((fy >= 5'd9) & (fy <= 5'd10)) | ((fy >= 5'd21) & (fy <= 5'd22)));
    wire ray_h = ((fx == 6'd9) | (fx == 6'd10) | (fx == 6'd21) | (fx == 6'd22)) & (((fy == 5'd15) & vy[2]) | ((fy == 5'd16) & ~vy[2]));
    wire ray_d = ((fy == 5'd11) | (fy == 5'd20)) & ((fx == 6'd11) | (fx == 6'd20));

    // three five-point stars, 8 x 8 cells of 4 pixels: two at the hoist corners, one near the apex of the triangle (80 pixels apart from the sun)
    // (the apex star is centred on the middle line: its 32-pixel window is fy = 14..17, no adder needed)
    wire st12 = (fx[5:2] == 4'd1) & ((fy[4:2] == 3'd1) | (fy[4:2] == 3'd6));
    wire st3  = (fx[5:2] == 4'd6) & ((fy[4:1] == 4'd7) | (fy[4:1] == 4'd8));
    wire [2:0] sr = st3 ? {~fy[1], fy[0], vy[2]} : {fy[1:0], vy[2]};
    wire [2:0] sc = {fx[1:0], hx[2]};
    reg  [7:0] srow;
    always @(*) begin
        case (sr)
            3'd0, 3'd1: srow = 8'b00011000;
            3'd2:       srow = 8'b11111111;
            3'd3:       srow = 8'b01111110;
            3'd4, 3'd5: srow = 8'b00111100;
            3'd6:       srow = 8'b01100110;
            default:    srow = 8'b01000010;
        endcase
    end
    wire star = (st12 | st3) & srow[~sc];

    wire gold  = sun | star | ray_v | ray_h | ray_d;

    wire bluef = in & ~gold & ~in_tri & ~fy[4];                   // plain blue field
    wire red   = in & (gold | in_tri | fy[4]);                    // gold = R+G, white = all, red field
    wire green = in & (gold | in_tri);
    wire blue  = in & (~gold & (in_tri | ~fy[4]));                // white or blue field

    // ---------------------------------------------------------------- outputs (registered)
    // levels: lit = 3 (255), dark = 2 (170); the blue field has a little green (1 = 85) when lit: (0,85,255) / (0,0,170)
    reg r1_r, r0_r, g1_r, g0_r, b1_r, b0_r, hs_r, vs_r;
    always @(posedge clk) begin
        r1_r <= red;
        r0_r <= red & ~dark_r;
        g1_r <= green;
        g0_r <= (green | bluef) & ~dark_r;
        b1_r <= blue;
        b0_r <= blue & ~dark_r;
        hs_r <= ~((hx >= 10'd592) & (hx <= 10'd687));
        vs_r <= ~(vy[9:1] == 9'd197);                      // vy = 394, 395
    end

    assign uo_out = {hs_r, b0_r, g0_r, r0_r, vs_r, b1_r, g1_r, r1_r};

    wire _unused = &{ui_in[7:1], 1'b0};

endmodule
