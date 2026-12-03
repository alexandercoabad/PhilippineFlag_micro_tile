# SPDX-FileCopyrightText: © 2026 Alexander Co Abad
# SPDX-License-Identifier: Apache-2.0
"""Philippine flag waving (micro tile, 256 x 128 flag): VGA timing and the whole flag picture, RTL and gate level.

Everything is derived from the output pins. After reset the counters start at 0, so the first
vsync pulse is at a known clock, and the flag lines follow it: `flag_pixel` below is the picture
specified in docs/info.md (128x64 cells of 2x2 pixels placed to the pixel, wave of amplitude 8 pixels in 1-pixel steps tapering to the hoist).
"""

import math
import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

H_TOTAL, V_TOTAL = 800, 525
HS_LOW = (464, 559)        # hx range where hsync is low (hx = 0 is the left edge of the flag, screen x = 192)
VS_LOW = (322, 323)        # vy range where vsync is low (vy = 0 is screen line 168)
FLAG_LINES = 312           # vy = 0 .. 311 are the visible lines below the top of the picture (the flag is in vy = 0 .. 143)
TO_FRAME = V_TOTAL - VS_LOW[0]    # lines from the vsync fall to vy = 0 of the next frame

BLACK, BLUE, RED, WHITE, GOLD = (0, 0, 0), (0, 0, 1), (1, 0, 0), (1, 1, 1), (1, 1, 0)

MAG = [int(8 * math.sin((k + 0.5) * math.pi / 64) + 0.5) for k in range(32)]     # quarter-wave table, 32 columns of 2 pixels

# five-point star, 8 x 8 cells of 2 pixels (bit 7 = left)
STAR = [0b00011000, 0b00011000, 0b11111111, 0b01111110, 0b00111100, 0b00111100, 0b01100110, 0b01000010]


def wave(hx, frame):
    """displacement in pixels, 0..16 with 8 = none, of the 2-pixel column that contains hx"""
    t = (-2 * frame) & 127
    ph = ((hx >> 1) + t) & 127
    k = (~ph & 31) if (ph >> 5) & 1 else ph & 31
    mag = MAG[k]
    z = hx >> 4                                                     # taper: flat below 96 pixels, 1/4, 1/2, 3/4, then full from 144
    magt = 0 if z < 6 else (mag >> 2) if z == 6 else (mag >> 1) if z == 7 else ((mag >> 2) + (mag >> 1)) if z == 8 else mag
    return 8 - magt if (ph >> 6) & 1 else 8 + magt


def flag_pixel(hx, vy, frame):
    """colour (r, g, b) at counter position hx, vy of the given frame"""
    if hx >= 256 or vy >= 256:
        return BLACK
    r = vy - wave(hx, frame)                         # flag row in pixels
    if r < 0 or r >= 128:
        return BLACK
    fx, fy = hx >> 1, r >> 1                         # cells of 2 x 2 pixels
    ap = (~r & 63) if (r >> 6) & 1 else r & 63
    tri = hx < 2 * ap                                # the triangle's edge is exact to the pixel
    gold = False
    if 1 <= (fx >> 2) <= 8 and (((fy >> 5) ^ (fy >> 4)) & 1):
        wx, wy = fx - 4, fy - 16
        dx = wx - 16 if wx >= 16 else 15 - wx
        dy = wy - 16 if wy >= 16 else 15 - wy
        sun = dx < 6 and dy < 6 and dx + dy <= 7
        ray = (dx == 0 and dy >= 6) or (dy == 0 and dx >= 6)
        diag = dx >> 1 == dy >> 1 and 2 <= dx >> 1 <= 5
        gold = sun or ray or diag
    if ((fx >> 3) == 0 and (fy >> 2) in (1, 2, 13, 14)) or ((fx >> 3) == 5 and (fy >> 2) in (7, 8)):
        row = ((((fy >> 2) & 1) ^ 1) << 2) | (fy & 3)
        gold = gold or bool(STAR[row] >> (7 - (fx & 7)) & 1)
    if gold:
        return GOLD
    if tri:
        return WHITE
    return RED if fy >> 5 else BLUE


def pins(v):
    """(hsync, vsync, (r, g, b)) from a uo_out value = {hsync, B0, G0, R0, vsync, B1, G1, R1}"""
    assert ((v >> 4) & 7) == (v & 7), "both bits of each colour must be equal"
    return (v >> 7) & 1, (v >> 3) & 1, (v & 1, (v >> 1) & 1, (v >> 2) & 1)


async def reset(dut, ui=0):
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())       # 25 MHz
    dut.ui_in.value = ui
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    await FallingEdge(dut.clk)
    dut.rst_n.value = 1


async def sample(dut, n):
    """read uo_out on n consecutive falling clock edges"""
    out = []
    for _ in range(n):
        await FallingEdge(dut.clk)
        out.append(int(dut.uo_out.value))
    return out


@cocotb.test()
async def test_vga_timing_and_flag(dut):
    await reset(dut)
    n = int(3.8 * H_TOTAL * V_TOTAL)
    log = await sample(dut, n)                      # every clock: uo_out
    P = [pins(v) for v in log]
    hs = [p[0] for p in P]
    vs = [p[1] for p in P]

    # ---- vsync: low for exactly two lines, once per 525 lines
    falls = [i for i in range(1, n) if vs[i - 1] == 1 and vs[i] == 0]
    assert len(falls) >= 3, falls
    t0 = falls[0]
    dut._log.info(f"first vsync fall at clock {t0}, then {falls[1:3]}")
    assert falls[1] - falls[0] == H_TOTAL * V_TOTAL and falls[2] - falls[1] == H_TOTAL * V_TOTAL
    for f in falls[:3]:
        assert all(v == 0 for v in vs[f:f + 2 * H_TOTAL]) and vs[f + 2 * H_TOTAL] == 1, "vsync must be low for exactly 2 lines"

    # ---- hsync: low for 96 clocks every 800 clocks, at a fixed offset from the vsync fall
    hfalls = [i for i in range(1, n) if hs[i - 1] == 1 and hs[i] == 0]
    d = [b - a for a, b in zip(hfalls, hfalls[1:])]
    assert set(d) == {H_TOTAL}, f"hsync period {set(d)}"
    off = hfalls[0] % H_TOTAL
    for f in hfalls:
        assert all(v == 0 for v in hs[f:f + 96]) and hs[f + 96] == 1, "hsync must be low for exactly 96 clocks"
    dut._log.info(f"hsync falls {(hfalls[0] - t0) % H_TOTAL} clocks after the vsync fall (spec {HS_LOW[0]})")
    assert (hfalls[0] - t0) % H_TOTAL == HS_LOW[0], "hsync position relative to the line start"

    # ---- picture: the flag lines of frame F start TO_FRAME lines + j after the vsync fall of frame F - 1
    results = {}
    for frame in (1, 3):                              # the wave moves every second frame
        base = falls[frame - 1] + TO_FRAME * H_TOTAL
        rows, bad = [], 0
        for j in range(FLAG_LINES):
            L = base + j * H_TOTAL
            row = []
            for hx in range(H_TOTAL):
                rgb = P[L + hx][2]
                exp = flag_pixel(hx, j, frame)
                if rgb != exp:
                    bad += 1
                    if bad < 6:
                        dut._log.error(f"frame {frame} line {j} hx {hx}: got {rgb}, expected {exp}")
                if hx < 256:
                    row.append(rgb)
            rows.append(row)
        assert bad == 0, f"{bad} pixels differ from the specified picture in frame {frame}"
        results[frame] = rows
    assert results[1] != results[3], "the flag must wave from frame to frame"

    # everything outside the flag lines is black
    for frame in (1, 3):
        base = falls[frame - 1] + TO_FRAME * H_TOTAL
        end = base + V_TOTAL * H_TOTAL
        stray = [i for i in range(base + FLAG_LINES * H_TOTAL, min(end, n)) if P[i][2] != BLACK]
        assert not stray, f"colour outside the flag at clock {stray[:3]}"

    try:
        from PIL import Image
        im = Image.new("RGB", (640, 480))
        for y, row in enumerate(results[3]):
            for x, (r, g, b) in enumerate(row):
                if y + 168 < 480:
                    im.putpixel((x + 192, y + 168), (255 * r, 255 * g, 255 * b))
        im.save("flag_frame3.png")
    except ImportError:
        pass


@cocotb.test()
async def test_freeze(dut):
    """ui_in[0] = 1 stops the wave: every frame shows the phase of frame 0"""
    await reset(dut, ui=1)
    n = int(4.0 * H_TOTAL * V_TOTAL)
    P = [pins(v) for v in await sample(dut, n)]
    falls = [i for i in range(1, n) if P[i - 1][1] == 1 and P[i][1] == 0]
    assert len(falls) >= 3, falls
    for frame in (1, 3):
        base = falls[frame - 1] + TO_FRAME * H_TOTAL
        bad = 0
        for j in range(0, FLAG_LINES, 3):
            L = base + j * H_TOTAL
            for hx in range(0, 256):
                if P[L + hx][2] != flag_pixel(hx, j, 0):
                    bad += 1
        assert bad == 0, f"{bad} pixels differ from the frozen (frame 0) picture in frame {frame}"
