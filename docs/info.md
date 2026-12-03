<!---
This file is used to generate your project datasheet.
-->

## How it works

A Philippine flag that waves, on a standard VGA monitor (640x480 at 60 Hz, 25.175 MHz pixel clock).

This is the **micro-tile version** of the earlier 1x2 "Philippine flag waving" design. A micro tile is only about 9 % of
a 1x2 tile and has just `clk`, `rst_n`, `ui_in` and `uo_out`, so the 128x64 bitmap ROM, the sine table and the bouncing
logic are gone. The flag is drawn by a few comparators, **small and finely detailed**:

- the flag is **128 x 64 cells of 2 x 2 pixels** (256 x 128 pixels, centred on the screen: x = 192..447, y about 176..303);
- blue upper half, red lower half and a white triangle at the hoist (apex 124 pixels from the hoist);
- a **gold sun at the centroid of the white triangle** (centre 40 pixels from the hoist, on the middle line): a round disc (12 cells across)
  with **eight thin rays** attached to it (four straight, 2 cells wide, four diagonal 2 x 2 blocks) and **three five-point stars** (16 x 16 pixels, 8 x 8 cells): two in the
  corners of the hoist side and one near the apex;
- a **wave**: columns of 2 pixels move up and down by up to 8 pixels in **single-pixel steps** (neighbouring columns differ by at most one pixel
  away from the taper), following a sine with one period across the flag that travels to the right by 4 pixels per frame (a period in 64 frames).
  The cloth is flat for the first 96 pixels (so the sun, rays and stars are never distorted), then the amplitude grows in quarter steps
  (1/4, 1/2, 3/4) and is full from 144 pixels on;
- the flag is placed with single-pixel precision (the 2 x 2 pixel cells move one pixel at a time) and the **white triangle's edge is exact to the pixel**.

The timing generator counts `hx` = 0..799 and `vy` = 0..524. `hx` = 0 is the left edge of the flag (screen x = 192) and
`vy` = 0 is screen line 168, so no offset logic is needed; hsync is low for `hx` = 464..559 and vsync for `vy` = 322..323.
The picture is computed directly from `hx` and `vy` and registered once at the outputs, so colour and sync are delayed by the same one clock.

## How to test

Connect a VGA monitor through a Tiny VGA PMOD (uo[0..2] = R1 G1 B1, uo[3] = VSync, uo[4..6] = R0 G0 B0, uo[7] = HSync) and
supply a 25.175 MHz clock. After reset the flag appears and waves. Set `ui[0]` = 1 to freeze the wave.

`cd test && make -B` captures about four frames of the outputs and checks, pixel by pixel, the sync timing and the
picture against a Python model of this description (about one minute).

![Flag](flag_preview.png)

## External hardware

Tiny VGA PMOD (or another resistor-ladder VGA DAC) and a VGA monitor.
