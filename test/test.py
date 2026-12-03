# SPDX-FileCopyrightText: © 2026 Alexander Co Abad
# SPDX-License-Identifier: Apache-2.0
"""Philippine flag waving (micro tile): VGA timing and the whole flag picture, RTL and gate level.

Everything is derived from the output pins. After reset the counters start at 0, so the first
vsync pulse is at a known clock, and the flag lines follow it: `flag_pixel` below is the picture
specified in docs/info.md (64x32 blocks of 8x8 pixels, wave of amplitude 2 blocks tapering to the hoist).
"""

import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

H_TOTAL, V_TOTAL = 800, 525
HS_LOW = (592, 687)        # hx range where hsync is low (hx = 0 is the left edge of the flag)
VS_LOW = (394, 395)        # vy range where vsync is low
FLAG_LINES = 300           # vy = 0 .. 299 contain the flag (wave included)

# colour levels per channel 0..3 (= 0, 85, 170, 255): (r, g, b), lit and dark (shaded) versions
BLACK = (0, 0, 0)
BLUE, BLUE_D = (0, 1, 3), (0, 0, 2)
RED, RED_D = (3, 0, 0), (2, 0, 0)
WHITE, WHITE_D = (3, 3, 3), (2, 2, 2)
GOLD, GOLD_D = (3, 3, 0), (2, 2, 0)
SHADE = {BLUE: BLUE_D, RED: RED_D, WHITE: WHITE_D, GOLD: GOLD_D}

# five-point star, 8 x 8 cells of 4 pixels (bit 7 = left)
STAR = [0b00011000, 0b00011000, 0b11111111, 0b01111110, 0b00111100, 0b00111100, 0b01100110, 0b01000010]


def wave(hx_prev, frame):
    """(displacement in blocks 0..4 with 2 = none, dark) for the column seen one clock earlier"""
    t = ((-frame) & 63) >> 1
    ph = ((hx_prev >> 4) & 31) + t & 31
    k = (~ph & 7) if (ph >> 3) & 1 else ph & 7
    mag = 2 if k >= 4 else (1 if k >= 1 else 0)
    q = (hx_prev >> 5) & 15                       # taper: flat below 224 pixels, half amplitude below 288, then full
    magt = 0 if q < 7 else ((mag >> 1) if q < 9 else mag)
    disp = 2 - magt if (ph >> 4) & 1 else 2 + magt
    dark = bool(((ph >> 3) ^ (ph >> 4)) & 1) and ((ph >> 2) & 1) == ((ph >> 3) & 1) and q >= 7 and hx_prev != 799
    return disp, dark


def flag_pixel(hx, vy, frame):
    """colour levels (r, g, b) at counter position hx, vy of the given frame"""
    if hx >= 512:
        return BLACK
    disp, dark = wave((hx - 1) % H_TOTAL, frame)
    u = ((vy >> 3) - disp) & 127
    if (u >> 5) != 0:
        return BLACK
    fx, fy = hx >> 3, u & 31
    a = (~fy & 15) if fy >> 4 else fy & 15
    tri = (fx >> 1) < a
    sun = False
    if (fx >> 2) in (3, 4) and ((fy >> 2) in (3, 4)):
        lx = (fx + 4) & 7                                   # local column 0..7 of the sun block fx 12..19
        ax = (lx & 3) if (lx >> 2) & 1 else (~lx & 3)
        ay = (~fy & 3) if (fy >> 2) & 1 else (fy & 3)
        sun = ax + ay <= 4
    h2, sub = hx >> 2, (vy >> 2) & 1
    ray_v = h2 in (31, 32) and (9 <= fy <= 10 or 21 <= fy <= 22)
    ray_h = fx in (9, 10, 21, 22) and ((fy == 15 and sub) or (fy == 16 and not sub))
    ray_d = fy in (11, 20) and fx in (11, 20)
    star = False
    if (fx >> 2) == 1 and (fy >> 2) in (1, 6):
        star = STAR[((fy & 3) << 1) | sub] >> (7 - (((fx & 3) << 1) | ((hx >> 2) & 1))) & 1
    elif (fx >> 2) == 6 and (fy >> 1) in (7, 8):
        star = STAR[(((fy >> 1) & 1 ^ 1) << 2 | (fy & 1) << 1 | sub)] >> (7 - (((fx & 3) << 1) | ((hx >> 2) & 1))) & 1
    if sun or star or ray_v or ray_h or ray_d:
        c = GOLD
    elif tri:
        c = WHITE
    else:
        c = RED if fy >> 4 else BLUE
    return SHADE[c] if dark else c


def pins(v):
    """(hsync, vsync, (r, g, b) levels) from a uo_out value = {hsync, B0, G0, R0, vsync, B1, G1, R1}"""
    return (v >> 7) & 1, (v >> 3) & 1, (2 * (v & 1) + ((v >> 4) & 1), 2 * ((v >> 1) & 1) + ((v >> 5) & 1), 2 * ((v >> 2) & 1) + ((v >> 6) & 1))


async def reset(dut):
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())       # 25 MHz
    dut.ui_in.value = 0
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

    # ---- picture: the flag lines of frame F start (131 + j) lines after the vsync fall of frame F - 1
    results = {}
    for frame in (1, 3):                              # the wave moves every second frame
        base = falls[frame - 1] + 131 * H_TOTAL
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
                if hx < 512:
                    row.append(rgb)
            rows.append(row)
        assert bad == 0, f"{bad} pixels differ from the specified picture in frame {frame}"
        results[frame] = rows
    assert results[1] != results[3], "the flag must wave from frame to frame"

    # everything outside the flag lines is black
    for frame in (1, 3):
        base = falls[frame - 1] + 131 * H_TOTAL
        end = base + V_TOTAL * H_TOTAL
        stray = [i for i in range(base + FLAG_LINES * H_TOTAL, min(end, n)) if P[i][2] != BLACK]
        assert not stray, f"colour outside the flag at clock {stray[:3]}"

    try:
        from PIL import Image
        im = Image.new("RGB", (512, FLAG_LINES))
        for y, row in enumerate(results[3]):
            for x, (r, g, b) in enumerate(row):
                im.putpixel((x, y), (85 * r, 85 * g, 85 * b))
        im.save("flag_frame3.png")
    except ImportError:
        pass
