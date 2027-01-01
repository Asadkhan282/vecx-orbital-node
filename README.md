# VecX — Modular Commodity-Hardware Orbital Data Center

First-principles systems model (**`vecx-node-sim` v1.0**) and signed-off 6-module SystemVerilog resilience suite (**`vecx-rtl` v1.1**, RTL-to-bitstream) for **VecX's 10 kW modular orbital compute node** in **550–650 km dawn-dusk sun-synchronous orbit (SSO)**.

Live site: https://asadkhan282.github.io/vecx-space/

## 1. Systems, Thermal & Economics (`vecx-node-sim` v1.0)

Reproduce locally with:
```bash
python vecx_node_sim.py
```

- **Thermal ceiling pinned by DRAM (`T_rad = 69 °C`, `DRAM = 84 °C` nominal):** Two-sided passive IR radiator (`1,272.7 W/m²` baseline / `1,271.3 W/m²` in `vecx_node_sim.py` at `ε = 0.90`, `T_sink = 188 K` edge-on dawn-dusk SSO) cuts thermal mass in half vs. 20 °C (**81.8 kg → 41.3 kg**) to hit **22.84 kg / eff-kW** at `1.0x` JEDEC refresh. Nominal `84 °C` runs unthrottled (`ST_FULL`, 100%); brief `>85 °C` excursions enter `2.0x` refresh, with `thermal_throttle_ctrl.sv` capping power at `75%` (`88 °C` on / `84 °C` off) and `40%` (`93 °C` on / `89 °C` off) before the `95 °C` ceiling. *(Raw mass/eff-kW min sits at `79 °C` / `22.71 kg/eff-kW`, accepting `2.0x` refresh.)*
- **Dry mass budget (`217.1 kg` unrounded / `217.2 kg` summed, `9,506 W` effective):** Solar + PMAD (`33.61 m²`, `160.4 W/kg`) **67.8 kg (31.2%)** · Commodity Compute **65.0 kg (29.9%)** · Radiator + Loop (`8.54 m²`) **41.3 kg (19.0%)** · Structure & Avionics **33.1 kg (15.2%)** · LEO Shielding **10.0 kg (4.6%)**.
  - **Radiator area basis:** Bare IT load `10,000 W / 1,272.7 W/m² = 7.86 m²` (`7.87 m²` in script); total EOL thermal load incl. PMAD losses (`10,869.6 W`, `η = 0.92`) = **`8.54 m²`** (`8.55 m²` in script, `~1,171 W/m²` relative to bare IT load).
- **Split two-loop trade (`4.5 kg` plumbing penalty):** Loses at `T_hot = 75 °C` (`+2.4 kg`), crosses over near `82 °C`, saves **5.6 kg** at `95 °C` (`211.6 kg`, `22.26 kg/eff-kW`, `6.63 m²`).
- **Launch `$/kg` break-even (5-yr TCO, `$15k/kW` std node):** **$42/kg** vs. `$0.08/kWh` (`PUE 1.35`) · **$335/kg** vs. `$0.18/kWh` (`PUE 1.45`) · **$697/kg** vs. `$0.30/kWh` (`PUE 1.50`).
- **Starship-class launch (`100 t / 800 m³`):** `1.21 m³` stowed/node · **MASS-limited at 460 nodes (`4.37 eff-MW/launch`)** · `1 MW` IT cluster = **21.7 t** (`121.2 m³`).
- **5-yr LEO drag propellant (Hall thruster):** `400 km` = `49.98 kg` · **`550 km` = 3.97 kg** · **`650 km` = 0.85 kg**.
- **Radiation resilience tax (ECC + Young/Daly checkpointing + SEL watchdog):** `1/wk` = **1.44%** · `1/day` = **2.52%** · `1/12h (SAA)` = **3.26%** · `1/hr (storm)` = **10.21%**.

### Launch-Cost Sensitivity (`217.2 kg` summed dry · `416,363 kWh` over 5 yr in dawn-dusk SSO)

| Launch Price (`$/kg`) | Launch Cost / Node | Marginal Launch Cost / eff-kWh | 69 °C Radiator Saving (`40.5 kg`) |
| ---: | ---: | ---: | ---: |
| **$50/kg** *(long-term Starship)* | $10,860 | $0.026/kWh | $2,025 |
| **$100/kg** *(mature reusable)* | $21,720 | $0.052/kWh | $4,050 |
| **$500/kg** *(early heavy-lift)* | $108,600 | $0.261/kWh | $20,250 |
| **$1,000/kg** *(rideshare target)* | $217,200 | $0.522/kWh | $40,500 |
| **$5,000/kg** *(current F9-class)* | $1,086,000 | $2.608/kWh | $202,500 |

*(Marginal launch cost only; excludes node hardware CapEx, anchored separately above against terrestrial power.)*

### Trade Study & Validation Plots

<p><img src="vecx_node_analysis.png" alt="VecX 10 kW Node Trade Study" width="100%"></p>
<p><img src="vecx_mission_readiness_top.png" alt="VecX Mission Readiness Top" width="100%"></p>
<p><img src="vecx_mission_readiness_bottom.png" alt="VecX Mission Readiness Bottom" width="100%"></p>

## 2. Hardware / VLSI Resilience Suite (`vecx-rtl` v1.1 — 6/6 Verified, 0 Warnings)

The complete node-level resilience and thermal-guard controller (`vecx_node_top.sv` + 38-pin `vecx_node_fpga_top.sv` wrapper) is verified end-to-end with open-source EDA tools (Icarus Verilog, Yosys 0.33, `nextpnr-ice40`, and `icepack`).

Run all **6/6** self-checking testbenches in one click on Windows with **`run_all.bat`**:

| Module | Testbench | Result |
| :--- | :--- | :--- |
| `sel_watchdog.sv` | `tb_sel_watchdog.sv` | **5/5 PASS** (auto-sized 4-bit `timer_cnt`, deglitch, SEL power cut, inrush blanking, lockout, host clear) |
| `secded_13_8.sv` | `tb_secded_13_8.sv` | **PASS** (13/13 SEUs healed silently, 78/78 MBUs detected; warning-free continuous-`assign` codec) |
| `vecx_slice_top.sv` | `tb_vecx_slice_top.sv` | **4/4 PASS** (end-to-end SEU, MBU rollback IRQ, SEL, counter clear) |
| `dram_scrubber.sv` | `tb_dram_scrubber_check.sv` | **PASS** (16/16 single-port SRAM addresses aligned, 3 SEUs healed in place, 1 MBU flagged, 0 neighbor corruption) |
| `thermal_throttle_ctrl.sv` | `tb_thermal_throttle_ctrl.sv` | **7/7 PASS** (`84 °C` nominal unthrottled; `88/84 °C` 75% & `93/89 °C` 40% hysteresis DVFS guard) |
| `vecx_node_top.sv` | `tb_vecx_node_top.sv` | **5/5 PASS** (full-chip integration: `84 → 88 → 93 °C` thermal guard, active SEU, background scrub, unified MBU IRQ, SEL scrub gating) |

### Live RTL → Checkpointed NumPy Matmul Demo (`tb_vecx_demo_trace.sv` + `run_demo.py`)

Drives a real `64×64` `float32` iterative matrix-multiply job (`state = tanh(state @ W)`) directly off cycle-accurate `vecx_node_top.sv` RTL outputs (`vecx_demo_trace.csv`) across a 100-cycle fault storm (`84 → 88 → 93 °C`, latent background SRAM SEU & MBU, active SEU & MBU, and SEL latchup):

<p><img src="vecx_live_demo.png" alt="VecX Live RTL Supervisor Steering Checkpointed NumPy Matmul" width="100%"></p>

```text
  [cycle 20] MBU ROLLBACK   | restored ckpt (-35 matmul steps)
  [cycle 61] SEU HEALED     | 0 corruption, 0 rollback (cnt=1)
  [cycle 66] MBU ROLLBACK   | restored ckpt (-24 matmul steps)
  [cycle 74] SEL PWR CUT    | paused @ step=172 (retry=1)
  [cycle 90] SEL RECOVERED  | resumed @ 100% cap
--------------------------------------------------------------------
Counters           : SEU=1  MBU=1  SCRUB_HEAL=1  SCRUB_MBU=1  RETRIES=1
MBU rollbacks      : 2 (59 matmul steps restored)
SEL off cycles     : 16
Verified matmuls   : 212 / 400 ideal (53.0% effective)
Golden max|diff|   : 0.00e+00 (EXACT MATCH)
```

Reproduce locally:
```bash
iverilog -g2012 -o demo_trace.vvp secded_13_8.sv sel_watchdog.sv vecx_slice_top.sv dram_scrubber.sv thermal_throttle_ctrl.sv vecx_node_top.sv tb_vecx_demo_trace.sv && vvp demo_trace.vvp
python run_demo.py
```

### Scope & System Boundary (FPGA Supervisor vs. GPU HBM)

- **What `vecx-rtl` directly scrubs:** `dram_scrubber.sv` and `secded_13_8.sv` protect **exposed external/supervisor SRAM** (metadata, checkpoints, and telemetry buffers).
- **What it does *not* directly scrub:** An external FPGA **cannot** directly scrub internal HBM inside a commercial NVIDIA GPU (which manages its own internal HBM controller and ECC).
- **Out-of-band GPU supervision model:** On a commercial GPU node, `vecx-rtl` serves as the deterministic external authority—handling latchup power-cuts/reset (`sel_watchdog.sv`), adaptive thermal power-cap signaling (`thermal_throttle_ctrl.sv`), fault telemetry, and rollback/recovery triggers—paired with software/runtime-level error detection and checkpointing on the GPU host.

### SEL Watchdog Waveform (`sel_watchdog.sv`)

<p><img src="gtkwave.png" alt="VecX SEL Watchdog GTKWave Waveform" width="100%"></p>

### Formal Equivalence, FPGA Place & Route, and Bitstream (Signed off on `62fc30b`)

| Stage | Tool / Target | Verified Result |
| :--- | :--- | :--- |
| **Formal LEC (SAT Miter)** | Yosys 0.33 (`lec_miter.ys`, post-reset cycles `2–16`) | **`SAT proof finished - no model found: SUCCESS!`** (**`168,131` vars**, **`451,924` clauses** — down `-28.6%` / `-29.0%` from `c4ce4c9`) |
| **Pin-Efficient FPGA P&R** | `nextpnr-ice40` (`iCE40UP5K sg48`, `vecx_node_fpga_top`, **`38` pins**) | **`430 / 5,280` LCs (`8%`)**, **`35.74 MHz`** post-route `Fmax` (PASS at `12.00 MHz`, `3.0x` headroom), `<async> -> clk` `24.22 ns`, `clk -> <async>` `13.18 ns`, **`1 warning, 0 errors`** |
| **Flashable Bitstream** | `icepack` (`vecx_node_up5k.bin`) | **`102K`** · SHA-256 `209fd10c98c3e1cb31635e3fc9e0b109cad859e6372fdc9c9ba38c32f44b057b` |
| **Core FPGA Benchmark *(prior `97674f3` baseline)*** | `nextpnr-ice40` (`iCE40HX8K ct256`, `vecx_node_top`, `169` pins) | **`332 / 7,680` LCs (4%)**, **`103.40 MHz`** post-route `Fmax` *(up from `84.05 MHz` baseline; not yet re-run on `62fc30b`)* |

### Key Engineering Improvements (`97674f3` → `1339a3c`)

- **Warning-free SECDED codec & SAT/Fmax win (`secded_13_8.sv`, `62fc30b`):** Replaced `always_comb` constant bit-selects with pure continuous `assign` statements and a 12-bit XOR `fix_mask`, eliminating all Icarus Verilog warnings, shrinking SAT complexity (**`235,523 → 168,131` vars**), reducing `iCE40UP5K` area (**`475 → 430` LCs**), and lifting post-route `Fmax` (**`29.86 → 35.74 MHz`, `+19.7%`**).
- **Live RTL-to-workload demo (`tb_vecx_demo_trace.sv` + `run_demo.py`, `1339a3c`):** Connected cycle-accurate `vecx_node_top.sv` outputs to a real `64×64` `float32` checkpointed NumPy matrix-multiply job exercising **all 5 hardware counters live** (`SEU=1, MBU=1, SCRUB_HEAL=1, SCRUB_MBU=1, RETRIES=1`) with **`0.00e+00`** golden exact match.
- **Auditable sizing script (`vecx_node_sim.py`, `1339a3c`):** Checked in the first-principles radiator, mass, and `$50–$5,000/kg` launch-cost sensitivity script so every core equation is reproducible locally (`ε = 0.90`, `T_sink = 188 K` edge-on dawn-dusk SSO).
- **Nominal thermal headroom alignment (`c4ce4c9`):** Updated `thermal_throttle_ctrl.sv` hysteresis thresholds to **`88/84 °C` (75%)** and **`93/89 °C` (40%)** so the `84 °C` nominal DRAM steady state remains unthrottled in `ST_FULL (100%)`.
- **Single-port SRAM write-back safety (`dram_scrubber.sv`):** Registered `scrub_we`, `scrub_wr_code`, and `scrub_mbu_irq` with a 1-bit `wb_pending` hold state so `scrub_addr` stays aligned during in-place SEU repair (eliminates address-skew corruption and combinational glitch propagation).
- **Critical-path & area reduction (`sel_watchdog.sv`):** Auto-sized `timer_cnt` with `$clog2` (**16 FFs → 4 FFs**) and replaced wide `>=` carry-chain comparators with single-LUT equality checks (`OFF_LAST` / `BLANK_LAST`), lifting `iCE40HX8K` `Fmax` from `84.05 MHz` to `106.88 MHz` (+27.2%) before scrubber registering.
- **77.5% I/O reduction (`vecx_node_fpga_top.sv`):** Wrapped `vecx_node_top` with a compact 8-bit load/registered-telemetry interface (`169` → **`38` pins**), closing `iCE40UP5K` post-route timing at **`35.74 MHz`** (`12.00 MHz` target).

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
```
