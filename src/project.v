/*
 * Copyright (c) 2026 Alexander Co Abad
 * SPDX-License-Identifier: Apache-2.0
 *
 * Philippine flag waving, VGA 640x480 @ 60 Hz, for the Tiny Tapeout micro tile (GF180MCU).
 * A micro tile has clk, rst_n, ui_in[7:0], uo_out[7:0] only (no uio, no ena) and is about 9 % of a 1x2 tile,
 * so the 128x64 bitmap ROM of the original design is replaced by a flag built from a few comparators.
 * The flag is 128 x 64 cells of 2 x 2 pixels (256 x 128 pixels, a quarter of the old 512 x 256 flag, centred on the screen):
 * blue / red field, white triangle, gold sun with eight rays and three five-point stars. Columns of 4 pixels move up and
 * down (up to 4 cells = 8 pixels, one cell steps) with a travelling wave that is flat near the hoist.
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
    wire [9:0] hn = hmax ? 10'd0 : hx + 10'd1;                           // next hx: the wave is computed one clock ahead so that its
                                                                          // column edges line up with the pixels (no 1-pixel sliver)

    // wave phase: 128 columns of 2 pixels per period (256 pixels, the width of the flag); the phase advances two columns
    // (4 pixels) per frame, so a period takes 64 frames
    reg [5:0] ft;
    wire frame_end = hmax & vmax & ~ui_in[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            hx <= 10'd0;
            vy <= 10'd0;
            ft <= 6'd0;
        end else begin
            hx <= hn;
            vy <= (hmax & vmax) ? 10'd0 : vy + {9'd0, hmax};
            ft <= ft - {5'd0, frame_end};
        end
    end

    // ---------------------------------------------------------------- wave (stage 1)
    wire [6:0] ph = hn[7:1] + {ft, 1'b0};
    wire [4:0] k  = ph[5] ? ~ph[4:0] : ph[4:0];

    // Coarse quarter-wave magnitude (0, 2, 5, 8) with minimal comparators
    wire [3:0] mag = (k == 5'd0)       ? 4'd0 :
                     (k[4:3] == 2'd0)  ? 4'd2 :
                     (k[4:2] <= 3'd3)  ? 4'd5 : 4'd8;

    // Taper in quarters: 0 (hn < 96), 1/4 (96..143), 1/2 (144..191), 3/4 (192..223), 1 (>= 224)
    wire [3:0] q_mag  = {2'b00, mag[3:2]};
    wire [3:0] h_mag  = {1'b0,  mag[3:1]};
    wire [3:0] tq_mag = h_mag + q_mag;

    wire [3:0] magt = (hn < 10'd96)  ? 4'd0   :
                      (hn < 10'd144) ? q_mag  :
                      (hn < 10'd192) ? h_mag  :
                      (hn < 10'd224) ? tq_mag : mag;

    wire [4:0] dsp = ph[6] ? (5'd8 - {1'b0, magt}) : (5'd8 + {1'b0, magt});

    reg [4:0] dsp_r;
    always @(posedge clk) dsp_r <= dsp;

    // ---------------------------------------------------------------- flag (stage 2)
    wire [8:0] vp = {1'b0, vy[7:0]} - {4'd0, dsp_r};   // displaced line in pixels (bit 8 set = above the flag)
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
    reg [2:0] rmax;                                    // round disc of radius 7 cells: largest dx still inside for each dy (0..6)
    always @(*) begin
        case (dy[2:0])
            3'd0, 3'd1, 3'd2: rmax = 3'd6;
            3'd3:             rmax = 3'd5;
            3'd4:             rmax = 3'd4;
            3'd5:             rmax = 3'd3;
            default:          rmax = 3'd2;
        endcase
    end
    wire       sun = win & ~dx[3] & ~dy[3] & ~(&dy[2:0]) & (dx[2:0] <= rmax);                  // circle, 14 cells across
    wire       ray_s = win & (((dx[3:1] == 3'd0) & (dy >= 4'd7) & (dy <= 4'd10)) |            // vertical rays, 2 wide, 4 long, from the disc edge
                              ((dy[3:1] == 3'd0) & (dx >= 4'd7) & (dx <= 4'd10)));            // horizontal rays
    wire [3:0] dd    = dx - dy + 4'd1;                                                         // 0..2 when |dx - dy| <= 1
    wire       ray_d = win & (dd <= 4'd2) & ((dx >= 4'd5) | (dy >= 4'd5)) & (dx <= 4'd9) & (dy <= 4'd9);                       // four diagonal rays touching the disc

    // three five-point stars, 8 x 8 cells. Every window starts on a row = 4 mod 8, so the row cell is {~fy[2], fy[1:0]}:
    // hoist stars at fx 0..7 with fy 4..11 and 52..59 (in the corners), apex star at fx 40..47 with fy 28..35 (middle line)
    wire st12 = (fx[6:3] == 4'd0) & ((fy[5:2] == 4'd1) | (fy[5:2] == 4'd2) | (fy[5:2] == 4'd13) | (fy[5:2] == 4'd14));
    wire st3  = (fx[6:3] == 4'd5) & ((fy[5:2] == 4'd7) | (fy[5:2] == 4'd8));
    wire [2:0] sr = {~fy[2], fy[1:0]};
    wire [2:0] sc = fx[2:0];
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
