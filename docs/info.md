<!---
This file is used to generate your project datasheet.
-->

## How it works

A Philippine flag that waves, on a standard VGA monitor (640x480 at 60 Hz, 25.175 MHz pixel clock).

This is the **micro-tile version** of the earlier 1x2 "Philippine flag waving" design. A micro tile is only about 9 % of
a 1x2 tile and has just `clk`, `rst_n`, `ui_in` and `uo_out`, so the 128x64 bitmap ROM, the sine table and the bouncing
logic are gone. The flag is drawn by a few comparators:

- a stylised flag of **64 x 32 blocks**, each block 8 x 8 pixels (512 x 256 pixels, centred on the screen);
- blue upper half, red lower half and a white triangle at the hoist;
- a **gold sun at the centroid of the white triangle** (octagon, centre 80 pixels from the hoist and on the middle line; the
  triangle's corners are (0,0), (0,256) and (240,128)) with **eight rays** (four straight, four diagonal), and **three
  five-point stars** (32 x 32 pixels, 8 x 8 cells of 4 pixels): two in the corners of the hoist side (centres 16 pixels from the hoist, 32 pixels from the top and bottom edges) and one near the apex (centre 176 pixels from the hoist);
- a **wave**: each 16-pixel column moves up or down by up to 2 blocks (16 pixels) following a sine that travels to the
  right by one step every two frames. The cloth is flat for the first 192 pixels (so the sun, rays and stars are never distorted),
  waves with half amplitude for the next 64 pixels and with full amplitude after that. The wave is computed one clock ahead
  of the pixel, so the column edges have no one-pixel sliver;
- **shading**: the outputs have 2 bits per colour (levels 0, 85, 170, 255). Lit cloth is full brightness; one 128-pixel
  fold per wave period (around the zero crossing that slopes away from the light) is drawn at level 170. The blue field is
  (0, 85, 255) lit and (0, 0, 170) in the fold.

The timing generator counts `hx` = 0..799 and `vy` = 0..524. `hx` = 0 is the left edge of the flag, so no horizontal
offset logic is needed; hsync is low for `hx` = 592..687 and vsync for `vy` = 394..395. The colour outputs are registered,
so everything is delayed by the same one clock.

## How to test

Connect a VGA monitor through a Tiny VGA PMOD (uo[0..2] = R1 G1 B1, uo[3] = VSync, uo[4..6] = R0 G0 B0, uo[7] = HSync) and
supply a 25.175 MHz clock. After reset the flag appears and waves. Set `ui[0]` = 1 to freeze the wave.

`cd test && make -B` captures about four frames of the outputs and checks, pixel by pixel, the sync timing and the
picture against a Python model of this description (about one minute).

![Flag](flag_preview.png)

## External hardware

Tiny VGA PMOD (or another resistor-ladder VGA DAC) and a VGA monitor.
