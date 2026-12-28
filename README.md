# VecX — Modular Commodity-Hardware Orbital Data Center

First-principles systems model (**`vecx-node-sim` v1.0**) and verified 5-module SystemVerilog resilience suite (**`vecx-rtl` v1.0**) for **VecX's 10 kW modular orbital compute node** in **550–650 km dawn-dusk sun-synchronous orbit (SSO)**.

Live site: https://asadkhan282.github.io/vecx-space/

## 1. Systems, Thermal & Economics (`vecx-node-sim` v1.0)

- **Thermal ceiling pinned by DRAM (`T_rad = 69 °C`, `DRAM = 84 °C`):** Two-sided passive IR radiator (`1,272.7 W/m²` net flux) cuts thermal mass in half vs. 20 °C (**81.8 kg → 41.3 kg**) to hit **22.84 kg / eff-kW** at `1.0x` JEDEC refresh. Crossing 85 °C doubles refresh (`2.0x`), and 95 °C quadruples it (`4.0x`). *(Raw mass/eff-kW min sits at `79 °C` / `22.71 kg/eff-kW`, accepting `2.0x` refresh.)*
- **Dry mass budget (`217.1 kg`, `9,506 W` effective):** Solar + PMAD (`33.61 m²`, `160.4 W/kg`) **67.8 kg (31.2%)** · Commodity Compute **65.0 kg (29.9%)** · Radiator + Loop (`8.54 m²`) **41.3 kg (19.0%)** · Structure & Avionics **33.1 kg (15.3%)** · LEO Shielding **10.0 kg (4.6%)**.
- **Split two-loop trade (`4.5 kg` plumbing penalty):** Loses at `T_hot = 75 °C` (`+2.4 kg`), crosses over near `82 °C`, saves **5.6 kg** at `95 °C` (`211.6 kg`, `22.26 kg/eff-kW`, `6.63 m²`).
- **Launch `$/kg` break-even (5-yr TCO, `$15k/kW` std node):** **$42/kg** vs. `$0.08/kWh` (`PUE 1.35`) · **$335/kg** vs. `$0.18/kWh` (`PUE 1.45`) · **$697/kg** vs. `$0.30/kWh` (`PUE 1.50`).
- **Starship-class launch (`100 t / 800 m³`):** `1.21 m³` stowed/node · **MASS-limited at 460 nodes (`4.37 eff-MW/launch`)** · `1 MW` IT cluster = **21.7 t** (`121.2 m³`).
- **5-yr LEO drag propellant (Hall thruster):** `400 km` = `49.98 kg` · **`550 km` = 3.97 kg** · **`650 km` = 0.85 kg**.
- **Radiation resilience tax (ECC + Young/Daly checkpointing + SEL watchdog):** `1/wk` = **1.44%** · `1/day` = **2.52%** · `1/12h (SAA)` = **3.26%** · `1/hr (storm)` = **10.21%**.

### Trade Study & Validation Plots

<p><img src="vecx_node_analysis.png" alt="VecX 10 kW Node Trade Study" width="100%"></p>
<p><img src="vecx_mission_readiness_top.png" alt="VecX Mission Readiness Top" width="100%"></p>
<p><img src="vecx_mission_readiness_bottom.png" alt="VecX Mission Readiness Bottom" width="100%"></p>

## 2. Hardware / VLSI Resilience Suite (`vecx-rtl` v1.0)

Run all 5 self-checking testbenches in one click on Windows with **`run_all.bat`**:

| Module | Testbench | Result |
| :--- | :--- | :--- |
| `sel_watchdog.sv` | `tb_sel_watchdog.sv` | **5/5 PASS** (deglitch, SEL power cut, inrush blanking, lockout, host clear) |
| `secded_13_8.sv` | `tb_secded_13_8.sv` | **PASS** (13/13 SEUs healed silently, 78/78 MBUs detected) |
| `vecx_slice_top.sv` | `tb_vecx_slice_top.sv` | **4/4 PASS** (end-to-end SEU, MBU rollback IRQ, SEL, counter clear) |
| `dram_scrubber.sv` | `tb_dram_scrubber.sv` | **4/4 PASS** (autonomous in-place repair + MBU alert + wraparound) |
| `thermal_throttle_ctrl.sv` | `tb_thermal_throttle_ctrl.sv` | **7/7 PASS** (JEDEC `85/95 °C` hysteresis DVFS guard) |

### SEL Watchdog Waveform (`sel_watchdog.sv`)

<p><img src="gtkwave.png" alt="VecX SEL Watchdog GTKWave Waveform" width="100%"></p>