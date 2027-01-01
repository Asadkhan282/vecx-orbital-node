# VecX — Modular Commodity-Hardware Orbital Data Center

First-principles systems model (**`vecx-node-sim` v1.0**) and signed-off 6-module SystemVerilog resilience suite (**`vecx-rtl` v1.1**, RTL-to-bitstream) for **VecX's 10 kW modular orbital compute node** in **550–650 km dawn-dusk sun-synchronous orbit (SSO)**.

Live site: https://asadkhan282.github.io/vecx-space/

## 1. Systems, Thermal & Economics (`vecx-node-sim` v1.0)

- **Thermal ceiling pinned by DRAM (`T_rad = 69 °C`, `DRAM = 84 °C` nominal):** Two-sided passive IR radiator (`1,272.7 W/m²` net flux) cuts thermal mass in half vs. 20 °C (**81.8 kg → 41.3 kg**) to hit **22.84 kg / eff-kW** at `1.0x` JEDEC refresh. Nominal `84 °C` runs unthrottled (`ST_FULL`, 100%); brief `>85 °C` excursions enter `2.0x` refresh, with `thermal_throttle_ctrl.sv` capping power at `75%` (`88 °C` on / `84 °C` off) and `40%` (`93 °C` on / `89 °C` off) before the `95 °C` ceiling. *(Raw mass/eff-kW min sits at `79 °C` / `22.71 kg/eff-kW`, accepting `2.0x` refresh.)*
- **Dry mass budget (`217.1 kg`, `9,506 W` effective):** Solar + PMAD (`33.61 m²`, `160.4 W/kg`) **67.8 kg (31.2%)** · Commodity Compute **65.0 kg (29.9%)** · Radiator + Loop (`8.54 m²`) **41.3 kg (19.0%)** · Structure & Avionics **33.1 kg (15.3%)** · LEO Shielding **10.0 kg (4.6%)**.
  - **Radiator area basis:** Bare IT load `10,000 W / 1,272.7 W/m² = 7.86 m²`; total EOL thermal load incl. PMAD losses (`10,869.6 W`, `η = 0.92`) = **`8.54 m²`** (`~1,171 W/m²` relative to bare IT load).
- **Split two-loop trade (`4.5 kg` plumbing penalty):** Loses at `T_hot = 75 °C` (`+2.4 kg`), crosses over near `82 °C`, saves **5.6 kg** at `95 °C` (`211.6 kg`, `22.26 kg/eff-kW`, `6.63 m²`).
- **Launch `$/kg` break-even (5-yr TCO, `$15k/kW` std node):** **$42/kg** vs. `$0.08/kWh` (`PUE 1.35`) · **$335/kg** vs. `$0.18/kWh` (`PUE 1.45`) · **$697/kg** vs. `$0.30/kWh` (`PUE 1.50`).
- **Starship-class launch (`100 t / 800 m³`):** `1.21 m³` stowed/node · **MASS-limited at 460 nodes (`4.37 eff-MW/launch`)** · `1 MW` IT cluster = **21.7 t** (`121.2 m³`).
- **5-yr LEO drag propellant (Hall thruster):** `400 km` = `49.98 kg` · **`550 km` = 3.97 kg** · **`650 km` = 0.85 kg**.
- **Radiation resilience tax (ECC + Young/Daly checkpointing + SEL watchdog):** `1/wk` = **1.44%** · `1/day` = **2.52%** · `1/12h (SAA)` = **3.26%** · `1/hr (storm)` = **10.21%**.

### Trade Study & Validation Plots

<p><img src="vecx_node_analysis.png" alt="VecX 10 kW Node Trade Study" width="100%"></p>
<p><img src="vecx_mission_readiness_top.png" alt="VecX Mission Readiness Top" width="100%"></p>
<p><img src="vecx_mission_readiness_bottom.png" alt="VecX Mission Readiness Bottom" width="100%"></p>

## 2. Hardware / VLSI Resilience Suite (`vecx-rtl` v1.1 — baseline `commit 97674f3`)

The complete node-level resilience and thermal-guard controller (`vecx_node_top.sv` + 38-pin `vecx_node_fpga_top.sv` wrapper) is verified end-to-end with open-source EDA tools (Icarus Verilog, Yosys 0.33, `nextpnr-ice40`, and `icepack`).

Run all **6/6** self-checking testbenches in one click on Windows with **`run_all.bat`**:

| Module | Testbench | Result |
| :--- | :--- | :--- |
| `sel_watchdog.sv` | `tb_sel_watchdog.sv` | **5/5 PASS** (auto-sized 4-bit `timer_cnt`, deglitch, SEL power cut, inrush blanking, lockout, host clear) |
| `secded_13_8.sv` | `tb_secded_13_8.sv` | **PASS** (13/13 SEUs healed silently, 78/78 MBUs detected) |
| `vecx_slice_top.sv` | `tb_vecx_slice_top.sv` | **4/4 PASS** (end-to-end SEU, MBU rollback IRQ, SEL, counter clear) |
| `dram_scrubber.sv` | `tb_dram_scrubber_check.sv` | **PASS** (16/16 single-port SRAM addresses aligned, 3 SEUs healed in place, 1 MBU flagged, 0 neighbor corruption) |
| `thermal_throttle_ctrl.sv` | `tb_thermal_throttle_ctrl.sv` | **Updated thresholds (`88/84 °C` 75%, `93/89 °C` 40%)** — re-run sim after updating testbench (`84 °C` nominal unthrottled) |
| `vecx_node_top.sv` | `tb_vecx_node_top.sv` | **5/5 PASS** (full-chip integration: thermal, active SEU, background scrub, unified MBU IRQ, SEL scrub gating) |

### Scope & System Boundary (FPGA Supervisor vs. GPU HBM)

- **What `vecx-rtl` directly scrubs:** `dram_scrubber.sv` and `secded_13_8.sv` protect **exposed external/supervisor SRAM** (metadata, checkpoints, and telemetry buffers).
- **What it does *not* directly scrub:** An external FPGA **cannot** directly scrub internal HBM inside a commercial NVIDIA GPU (which manages its own internal HBM controller and ECC).
- **Out-of-band GPU supervision model:** On a commercial GPU node, `vecx-rtl` serves as the deterministic external authority—handling latchup power-cuts/reset (`sel_watchdog.sv`), adaptive thermal power-cap signaling (`thermal_throttle_ctrl.sv`), fault telemetry, and rollback/recovery triggers—paired with software/runtime-level error detection and checkpointing on the GPU host.

### SEL Watchdog Waveform (`sel_watchdog.sv`)

<p><img src="gtkwave.png" alt="VecX SEL Watchdog GTKWave Waveform" width="100%"></p>

### Formal Equivalence, FPGA Place & Route, and Bitstream *(baseline `97674f3` — re-run after thermal threshold update)*

| Stage | Tool / Target | Verified Result |
| :--- | :--- | :--- |
| **Formal LEC (SAT Miter)** | Yosys 0.33 (`lec_miter.ys`, post-reset cycles `2–16`) | **`SAT proof finished - no model found: SUCCESS!`** (`236,595` vars, `639,172` clauses, `15.94 s` CPU, `251.69 MB` RAM, log hash `d33d721c22`) |
| **Core FPGA Benchmark** | `nextpnr-ice40` (`iCE40HX8K ct256`, `vecx_node_top`, `169` pins) | **`332 / 7,680` LCs (4%)**, **`103.40 MHz`** post-route `Fmax` (up from `84.05 MHz` baseline; `106.88 MHz` pre-registered scrubber) |
| **Pin-Efficient FPGA P&R** | `nextpnr-ice40` (`iCE40UP5K sg48`, `vecx_node_fpga_top`, **`38` pins**) | **`29.91 MHz`** post-route `Fmax` (PASS at `12.00 MHz`, `2.5x` headroom), `<async> -> <async>` `14.51 ns`, `clk -> <async>` `24.98 ns`, **`0` errors** |
| **Flashable Bitstream** | `icepack` (`vecx_node_up5k.bin`) | **`102K`** · SHA-256 `eed9e30c1920a10b827475a8a6147497bce22a7b6b1fdf7016444f1d69db98b9` |

### Key Engineering Improvements (`97674f3`)

- **Single-port SRAM write-back safety (`dram_scrubber.sv`):** Registered `scrub_we`, `scrub_wr_code`, and `scrub_mbu_irq` with a 1-bit `wb_pending` hold state so `scrub_addr` stays aligned during in-place SEU repair (eliminates address-skew corruption and combinational glitch propagation).
- **Critical-path & area reduction (`sel_watchdog.sv`):** Auto-sized `timer_cnt` with `$clog2` (**16 FFs → 4 FFs**) and replaced wide `>=` carry-chain comparators with single-LUT equality checks (`OFF_LAST` / `BLANK_LAST`), lifting `iCE40HX8K` `Fmax` from `84.05 MHz` to `106.88 MHz` (+27.2%) before scrubber registering and shrinking SAT variables from `271,548` to `236,595`.
- **77.5% I/O reduction (`vecx_node_fpga_top.sv`):** Wrapped `vecx_node_top` with a compact 8-bit load/registered-telemetry interface (`169` → **`38` pins**), cutting `iCE40UP5K` output mux delay from `45.25 ns` to `24.98 ns` and closing `<async> -> <async>` at `14.51 ns` (down from `29.76 ns`).

### Reproducing the EDA Flow

```bash
# 1. Synthesize vecx_node_top -> vecx_node_top_netlist.v
yosys -s synth_final.ys

# 2. Run formal SAT equivalence check (post-reset cycles 2..16)
yosys -s lec_miter.ys

# 3. Map, place-and-route, and pack 38-pin iCE40UP5K bitstream
yosys -s map_up5k.ys
nextpnr-ice40 --up5k --package sg48 --json vecx_node_up5k.json --asc vecx_node_up5k.asc --freq 12
icepack vecx_node_up5k.asc vecx_node_up5k.bin
