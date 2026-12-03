![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# Philippine flag waving: micro tile

A waving Philippine flag on a VGA monitor, for the **GF180MCU micro tile** (clk, rst_n, 8 inputs, 8 outputs).
This is the micro-tile version of the earlier 1x2 design: the bitmap ROM, sine table and bouncing logic are replaced
by a small (256 x 128 pixel), finely drawn flag (2-pixel cells) with a sun and rays centred in the white triangle, five-point stars and a smooth travelling wave. A second micro project, the PILIPINAS
text, is the other half of the original design. Discord: `alexandercoabad_25756`.

<img width="624" height="390" alt="image" src="https://github.com/user-attachments/assets/437898fc-7fda-4a67-93c7-4ec1224d8ea5" />

- [Datasheet](docs/info.md), `src/project.v` (one file, `tt_um_alexandercoabad_flag_micro`)
- `test/`: `make -B` checks VGA timing and every pixel of two frames against a Python model
- Estimated size: about 1,960 (yosys/sky130 estimate; the version that failed with 115 % utilisation was 2,670 and the first flag micro tile 1,849). Check the utilisation in the GDS summary.

Link to 3D viewer: https://gds-viewer.tinytapeout.com/?model=https://alexandercoabad.github.io/PhilippineFlag_micro_tile/tinytapeout.oas&pdk=gf180mcuD

<img width="1393" height="629" alt="Screenshot 2026-12-03 at 8 30 57 PM" src="https://github.com/user-attachments/assets/4be923fd-8ebd-44c3-92a5-2a777566ce2e" />





## What is Tiny Tapeout?

Tiny Tapeout is an educational project that aims to make it easier and cheaper than ever to get your digital and analog designs manufactured on a real chip.

To learn more and get started, visit https://tinytapeout.com.

## Set up your Verilog project

1. Add your Verilog files to the `src` folder.
2. Edit the [info.yaml](info.yaml) and update information about your project, paying special attention to the `source_files` and `top_module` properties. If you are upgrading an existing Tiny Tapeout project, check out our [online info.yaml migration tool](https://tinytapeout.github.io/tt-yaml-upgrade-tool/).
3. Edit [docs/info.md](docs/info.md) and add a description of your project.
4. Adapt the testbench to your design. See [test/README.md](test/README.md) for more information.

The GitHub action will automatically build the ASIC files using [LibreLane](https://www.zerotoasiccourse.com/terminology/librelane/).

## Enable GitHub actions to build the results page

- [Enabling GitHub Pages](https://tinytapeout.com/faq/#my-github-action-is-failing-on-the-pages-part)

## Resources

- [FAQ](https://tinytapeout.com/faq/)
- [Digital design lessons](https://tinytapeout.com/digital_design/)
- [Learn how semiconductors work](https://tinytapeout.com/siliwiz/)
- [Join the community](https://tinytapeout.com/discord)
- [Build your design locally](https://www.tinytapeout.com/guides/local-hardening/)

## What next?

- [Submit your design to the next shuttle](https://app.tinytapeout.com/).
- Edit [this README](README.md) and explain your design, how it works, and how to test it.
- Share your project on your social network of choice:
  - LinkedIn [#tinytapeout](https://www.linkedin.com/search/results/content/?keywords=%23tinytapeout) [@TinyTapeout](https://www.linkedin.com/company/100708654/)
  - Mastodon [#tinytapeout](https://chaos.social/tags/tinytapeout) [@matthewvenn](https://chaos.social/@matthewvenn)
  - X (formerly Twitter) [#tinytapeout](https://twitter.com/hashtag/tinytapeout) [@tinytapeout](https://twitter.com/tinytapeout)
  - Bluesky [@tinytapeout.com](https://bsky.app/profile/tinytapeout.com)
