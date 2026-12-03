/*
 * Copyright (c) 2026 Alexander Co Abad
 * SPDX-License-Identifier: Apache-2.0
 *
 * Philippine flag waving, VGA 640x480 @ 60 Hz, for the Tiny Tapeout micro tile (GF180MCU).
 * A micro tile has clk, rst_n, ui_in[7:0], uo_out[7:0] only (no uio, no ena) and is about 9 % of a 1x2 tile,
 * so the 128x64 bitmap ROM of the original design is replaced by a flag built from a few comparators.
 * The flag is 128 x 64 cells of 2 x 2 pixels (256 x 128 pixels, a quarter of the old 512 x 256 flag, centred on the screen):
 * blue / red field, white triangle, gold sun with eight rays and three five-point stars. Columns of 4 pixels move up and
 * down (up to 5 pixels, one pixel steps) with a travelling wave that is flat over the sun.
 * Built to be small: synchronous reset shared with the counter clears, the frame counter is folded into the wave's column counter,
 * and the wave is not pipelined (no displacement register: the whole picture is computed from hx and registered once at the outputs).
 *
 * uo_out = {hsync, B, G, R, vsync, B, G, R}  (Tiny VGA PMOD, both bits of each colour equal)
 * ui_in[0] = 1 freezes the wave.
 *
 * Counter origin: hx = 0 is the left edge of the flag (screen x = 192), vy = 0 is screen line 168 (the flag's nominal top is
 * at vy = 8, the wave moves it by up to 8 lines either way). hx counts 0..799, hsync is low at hx = 464..559, the visible
 * area is hx = 608..799, 0..447. vy counts 0..524, vsync is low at vy = 322, 323, the visible area is vy = 357..524, 0..311.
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
    wire clr = hmax | ~rst_n;                                             // reset reuses the line-end clear: no per-flop reset logic
    wire [9:0] hn = clr ? 10'd0 : hx + 10'd1;                            // next hx

    // Wave phase: the phase of the 4-pixel column that hx is in is held in wc. wc counts up once per flag column (64 per line,
    // so it is back where it started at the next line), and on one line below the flag it counts 63 extra columns: +63 = -1 per
    // frame, so the wave travels to the right by one column (4 pixels) per frame, a period (256 pixels) in 64 frames.
    // No frame counter and no adder: the frame counter is folded into the column counter.
    reg [5:0] wc;
    wire extra   = (vy == 10'd256) & ~ui_in[0];
    wire col_inc = (hx[1:0] == 2'd3) & ((~hx[9] & ~hx[8]) | (extra & ~hx[9] & ~(&hx[8:2])));   // hx < 256, or < 508 on the extra line

    always @(posedge clk) begin                                           // synchronous reset: rst_n must be low for a few clocks
        hx <= hn;
        vy <= (clr & (vmax | ~rst_n)) ? 10'd0 : vy + {9'd0, hmax};
        wc <= rst_n ? wc + {5'd0, col_inc} : 6'd0;
    end

    // ---------------------------------------------------------------- wave (stage 1)
    // phase: 64 columns of 4 pixels = one period across the flag; sine of amplitude 4 cells as sign + magnitude (quarter-wave table)
    wire [5:0] ph = wc;
    wire [3:0] k  = ph[4] ? ~ph[3:0] : ph[3:0];           // 0..15 distance from the zero crossing side of the sine

    reg [2:0] mag;
    always @(*) begin
        case (k)
            4'd0: mag = 3'd0;
            4'd1: mag = 3'd1;
            4'd2: mag = 3'd1;
            4'd3: mag = 3'd2;
            4'd4: mag = 3'd2;
            4'd5: mag = 3'd3;
            4'd6: mag = 3'd3;
            4'd7: mag = 3'd3;
            4'd8: mag = 3'd4;
            4'd9: mag = 3'd4;
            4'd10: mag = 3'd4;
            4'd11: mag = 3'd5;
            4'd12: mag = 3'd5;
            4'd13: mag = 3'd5;
            4'd14: mag = 3'd5;
            4'd15: mag = 3'd5;
        endcase
    end

    // taper: flat for hx < 64 (the sun and its rays, fx 10..29, stay undistorted; the apex star waves a little), then the amplitude is limited to 2, 4 and 5 pixels in
    // bands of 32 pixels (so the cloth never steps by more than 2 pixels where it is clipped)
    wire still = ~hx[7] & ~hx[6];                          // hx < 64
    wire b1    = ~hx[7] & hx[6] & ~hx[5];                  // 64..95: at most 2 pixels
    wire b2    = ~hx[7] & hx[6] & hx[5];                   // 96..127: at most 4 pixels
    wire c2    = mag[2] | mag[1];                          // mag >= 2
    wire [2:0] magt = still ? 3'd0 :
                      b1    ? {1'b0, c2, ~c2 & mag[0]} :
                      b2    ? (mag[2] ? 3'd4 : mag) : mag;
    wire [4:0] dsp  = ph[5] ? (5'd8 - {2'b0, magt}) : (5'd8 + {2'b0, magt});   // 0..16 pixels, 8 = no displacement
    wire [4:0] dsp_r = dsp;                            // not registered: the wave is computed from hx itself, so it is already aligned

    // ---------------------------------------------------------------- flag (stage 2)
    wire [8:0] vp = {1'b0, vy[7:0]} - {4'd0, dsp_r};  // displaced line in pixels (bit 8 set = above the flag)
    wire [6:0] u  = vp[7:1];                           // flag row, 0..63 when inside (vy >= 256 is blanked)
    wire       in = ~hx[9] & ~hx[8] & ~vy[9] & ~vy[8] & ~vp[8] & ~u[6];
    wire [6:0] fx = hx[7:1];                           // 0..127
    wire [5:0] fy = u[5:0];                            // 0..63

    // white triangle: fx < 2 * min(fy, 63 - fy)
    wire [4:0] a      = fy[5] ? ~fy[4:0] : fy[4:0];
    wire       in_tri = (fx[6:1] < {1'b0, a});

    // sun and rays share one 32 x 32 cell window at fx 4..35, fy 16..47 (centre 40 pixels from the hoist, on the middle line: the
    // centroid of the white triangle). dx, dy = distance of the cell from the centre of the window in cells,
    // 0 (the two middle cells) .. 15 (the edge).
    wire       win = ((fx[6:2] >= 5'd1) & (fx[6:2] <= 5'd8)) & (fy[5] ^ fy[4]);
    wire [2:0] wxh = fx[4:2] - 3'd1;                   // wx = fx - 4 (0..31) = {wxh, fx[1:0]}
    wire [3:0] dx  = wxh[2] ? {wxh[1:0], fx[1:0]} : ~{wxh[1:0], fx[1:0]};
    wire [3:0] dy  = fy[4] ? ~fy[3:0] : fy[3:0];       // wy = fy - 16 = {~fy[4], fy[3:0]}
    wire       sun = win & ~dx[3] & ~dy[3] & ~(dx[2] & dx[0]) & ~(dy[2] & dy[0]) & (({1'b0, dx[2:0]} + {1'b0, dy[2:0]}) <= 4'd5);   // round disc, 10 cells across
    wire       ray_s = win & (((dx[3:0] == 4'd0) & ((dy[3] & ~dy[2] & ~dy[1]) | (~dy[3] & dy[2] & (dy[1] | dy[0])))) |     // straight rays, 2 cells wide, 5..9, from the disc edge
                              ((dy[3:0] == 4'd0) & ((dx[3] & ~dx[2] & ~dx[1]) | (~dx[3] & dx[2] & (dx[1] | dx[0])))));
    wire       ray_d = win & (dx[3:1] == dy[3:1]) & ~dx[3] & (dx[2] | dx[1]);                       // four diagonal rays (2 x 2 blocks), touching the disc

    // three five-point stars, 8 x 8 cells. Every window starts on a row = 4 mod 8, so the row cell is {~fy[2], fy[1:0]}:
    // hoist stars at fx 0..7 with fy 4..11 and 52..59 (in the corners), apex star at fx 40..47 with fy 28..35 (middle line)
    wire st12 = (fx[6:3] == 4'd0) & ~a[4] & (a[3] ^ a[2]);                 // rows 4..11 and 52..59 (a = distance from the middle line, shared with the triangle)
    wire st3  = (fx[6:3] == 4'd5) & (a[4:2] == 3'b111);                    // rows 28..35
    wire [2:0] sr = {~fy[2], fy[1:0]};
    wire [2:0] sc = fx[2:0];
    reg  [3:0] srow;                                   // left half of the (mirror-symmetric) star, bit 3 = outer column
    always @(*) begin
        case (sr)
            3'd0, 3'd1: srow = 4'b0001;
            3'd2:       srow = 4'b1111;
            3'd3:       srow = 4'b0111;
            3'd4, 3'd5: srow = 4'b0011;
            3'd6:       srow = 4'b0110;
            default:    srow = 4'b0100;
        endcase
    end
    wire [1:0] scm = sc[2] ? ~sc[1:0] : sc[1:0];
    wire star = (st12 | st3) & srow[~scm];

    wire gold  = sun | star | ray_s | ray_d;

    wire red   = in & (gold | in_tri | fy[5]);                    // gold = R+G, white = all, red field
    wire green = in & (gold | in_tri);
    wire blue  = in & (~gold & (in_tri | ~fy[5]));                // white or blue field

    // ---------------------------------------------------------------- outputs (registered)
    reg r_r, g_r, b_r, hs_r, vs_r;
    always @(posedge clk) begin
        r_r  <= red;
        g_r  <= green;
        b_r  <= blue;
        hs_r <= ~((hx >= 10'd464) & (hx <= 10'd559));
        vs_r <= ~(vy[9:1] == 9'd161);                      // vy = 322, 323
    end

    assign uo_out = {hs_r, b_r, g_r, r_r, vs_r, b_r, g_r, r_r};

    wire _unused = &{ui_in[7:1], 1'b0};

endmodule
