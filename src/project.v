/*
 * Copyright (c) 2026 Alexander Co Abad
 * SPDX-License-Identifier: Apache-2.0
 *
 * Philippine flag waving, VGA 640x480 @ 60 Hz, for the Tiny Tapeout micro tile (GF180MCU).
 * A micro tile has clk, rst_n, ui_in[7:0], uo_out[7:0] only (no uio, no ena) and is about 9 % of a 1x2 tile,
 * so the 128x64 bitmap ROM of the original design is replaced by a flag built from a few comparators.
 * The flag is 128 x 64 cells of 2 x 2 pixels (256 x 128 pixels, a quarter of the old 512 x 256 flag, centred on the screen):
 * blue / red field, white triangle, gold sun with eight rays and three five-point stars. Columns of 2 pixels move up and
 * down (up to 8 pixels, single-pixel steps) with a travelling wave that is tapering to the hoist (flat for the first 96 pixels).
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

    // Wave phase: the phase of the 2-pixel column that hx is in is held in wc. wc counts up once per 2-pixel column (128 per line,
    // so it is back where it started at the next line), and on one line below the flag it counts 126 extra columns: +126 = -2 per
    // frame, so the wave travels to the right by two columns (4 pixels) per frame, a period (256 pixels) in 64 frames.
    // No frame counter and no adder: the frame counter is folded into the column counter.
    reg [6:0] wc;
    wire extra   = (vy == 10'd256) & ~ui_in[0];
    wire col_inc = hx[0] & ((~hx[9] & ~hx[8]) | (extra & ~hx[9] & ~(&hx[8:2])));   // hx < 256, or < 508 on the extra line

    always @(posedge clk) begin                                           // synchronous reset: rst_n must be low for a few clocks
        hx <= hn;
        vy <= (clr & (vmax | ~rst_n)) ? 10'd0 : vy + {9'd0, hmax};
        wc <= rst_n ? wc + {6'd0, col_inc} : 7'd0;
    end

    // ---------------------------------------------------------------- wave (stage 1)
    // phase: 128 columns of 2 pixels = one period across the flag; sine of amplitude 8 pixels as sign + magnitude (quarter-wave table),
    // so the cloth moves in single-pixel steps and neighbouring columns never differ by more than one pixel
    wire [6:0] ph = wc;
    wire [4:0] k  = ph[5] ? ~ph[4:0] : ph[4:0];           // 0..31 distance from the zero crossing side of the sine

    reg [3:0] mag;                                        // round(8 * sin((k + 0.5) * pi / 64))
    always @(*) begin
        case (k)
            5'd0: mag = 4'd0;
            5'd1: mag = 4'd1;
            5'd2: mag = 4'd1;
            5'd3: mag = 4'd1;
            5'd4: mag = 4'd2;
            5'd5: mag = 4'd2;
            5'd6: mag = 4'd3;
            5'd7: mag = 4'd3;
            5'd8: mag = 4'd3;
            5'd9: mag = 4'd4;
            5'd10: mag = 4'd4;
            5'd11: mag = 4'd4;
            5'd12: mag = 4'd5;
            5'd13: mag = 4'd5;
            5'd14: mag = 4'd5;
            5'd15: mag = 4'd6;
            5'd16: mag = 4'd6;
            5'd17: mag = 4'd6;
            5'd18: mag = 4'd6;
            5'd19: mag = 4'd7;
            5'd20: mag = 4'd7;
            5'd21: mag = 4'd7;
            5'd22: mag = 4'd7;
            5'd23: mag = 4'd7;
            5'd24: mag = 4'd7;
            5'd25: mag = 4'd8;
            5'd26: mag = 4'd8;
            5'd27: mag = 4'd8;
            5'd28: mag = 4'd8;
            5'd29: mag = 4'd8;
            5'd30: mag = 4'd8;
            5'd31: mag = 4'd8;
        endcase
    end

    // taper (hx / 16 = 0..5: flat, so the sun, rays and stars stay undistorted; then 1/4, 1/2, 3/4 of the amplitude, full from
    // hx = 144), in steps small enough that neighbouring columns never differ by more than two pixels
    wire [3:0] zn = hx[7:4];
    reg  [3:0] magt;
    always @(*) begin
        case (zn)
            4'd0, 4'd1, 4'd2, 4'd3, 4'd4, 4'd5: magt = 4'd0;
            4'd6:  magt = {2'b00, mag[3:2]};                              // 1/4
            4'd7:  magt = {1'b0, mag[3:1]};                               // 1/2
            4'd8:  magt = {2'b00, mag[3:2]} + {1'b0, mag[3:1]};           // 3/4
            default: magt = mag;
        endcase
    end
    wire [4:0] dsp  = ph[6] ? (5'd8 - {1'b0, magt}) : (5'd8 + {1'b0, magt});   // 0..16, 8 = no displacement

    // ---------------------------------------------------------------- flag (stage 2)
    // r = flag row in pixels (0..127 when inside; vy >= 256 is blanked). The cloth is drawn in cells of 2 x 2 pixels, but it is
    // placed with single-pixel precision, and the white triangle's edge is exact to the pixel.
    wire [8:0] r  = {1'b0, vy[7:0]} - {4'd0, dsp};
    wire       in = ~hx[9] & ~hx[8] & ~vy[9] & ~vy[8] & ~r[8] & ~r[7];
    wire [6:0] fx = hx[7:1];                           // 0..127 (cells)
    wire [5:0] fy = r[6:1];                            // 0..63  (cells)

    // white triangle: hx < 2 * min(r, 127 - r)
    wire [5:0] ap     = r[6] ? ~r[5:0] : r[5:0];
    wire       in_tri = (hx[7:0] < {ap, 1'b0});

    // sun and rays share one 32 x 32 cell window at fx 4..35, fy 16..47 (centre 40 pixels from the hoist, on the middle line: the
    // centroid of the white triangle). dx, dy = distance of the cell from the centre of the window in cells,
    // 0 (the two middle cells) .. 15 (the edge).
    wire       win = ((fx[6:2] >= 5'd1) & (fx[6:2] <= 5'd8)) & (fy[5] ^ fy[4]);
    wire [2:0] wxh = fx[4:2] - 3'd1;                   // wx = fx - 4 (0..31) = {wxh, fx[1:0]}
    wire [3:0] dx  = wxh[2] ? {wxh[1:0], fx[1:0]} : ~{wxh[1:0], fx[1:0]};
    wire [3:0] dy  = fy[4] ? ~fy[3:0] : fy[3:0];       // wy = fy - 16 = {~fy[4], fy[3:0]}
    wire       sun = win & ~dx[3] & ~dy[3] & ~(dx[2] & dx[1]) & ~(dy[2] & dy[1]) & (({1'b0, dx[2:0]} + {1'b0, dy[2:0]}) <= 4'd7);   // round disc, 12 cells across
    wire       ray_s = win & (((dx[3:0] == 4'd0) & (dy[3] | (dy[2] & dy[1]))) |                                     // straight rays, 2 cells wide, from the disc edge to the window edge
                              ((dy[3:0] == 4'd0) & (dx[3] | (dx[2] & dx[1]))));
    wire       ray_d = win & (dx[3:1] == dy[3:1]) & (dx[3:1] >= 3'd2) & (dx[3:1] <= 3'd5);

    // three five-point stars, 8 x 8 cells. Every window starts on a row = 4 mod 8, so the row cell is {~fy[2], fy[1:0]}:
    // hoist stars at fx 0..7 with fy 4..11 and 52..59 (in the corners), apex star at fx 40..47 with fy 28..35 (middle line)
    wire st12 = (fx[6:3] == 4'd0) & ((fy[5:2] == 4'd1) | (fy[5:2] == 4'd2) | (fy[5:2] == 4'd13) | (fy[5:2] == 4'd14));
    wire st3  = (fx[6:3] == 4'd5) & ((fy[5:2] == 4'd7) | (fy[5:2] == 4'd8));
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
