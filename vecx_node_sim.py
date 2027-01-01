# vecx_node_sim.py
# Auditable first-principles sizing & launch-cost sensitivity model
# for one modular VecX 10 kW IT orbital compute node (550-650 km dawn-dusk SSO).

SIGMA = 5.670374419e-8  # W / (m^2 * K^4)

# --- 1. Mission & Power Inputs (vecx-node-sim v1.0 baseline) ---
P_IT_W       = 10_000.0
ETA_PMAD     = 0.92
P_EOL_W      = P_IT_W / ETA_PMAD          # 10,869.6 W incl. PMAD losses
MISSION_YR   = 5.0
MISSION_HR   = MISSION_YR * 365.0 * 24.0  # 43,800 hr (dawn-dusk SSO)
RAD_TAX_FRAC = 0.0494                     # nominal baseline availability derate -> 9,506 W eff
P_EFF_W      = P_IT_W * (1.0 - RAD_TAX_FRAC)
ENERGY_KWH   = (P_EFF_W / 1000.0) * MISSION_HR

# --- 2. Two-Sided Passive IR Radiator Model ---
EPS_RAD   = 0.90
T_SINK_K  = 188.0  # edge-on dawn-dusk SSO effective sink (deep space + minor Earth IR view factor)
T_RAD_C   = 69.0   # 1x-JEDEC-refresh optimal point (DRAM = 84 C with 15 C delta-T)
T_RAD_K   = T_RAD_C + 273.15
T_LOW_C   = 20.0   # conventional cold-loop reference
T_LOW_K   = T_LOW_C + 273.15

q_net_69 = 2.0 * EPS_RAD * SIGMA * (T_RAD_K**4 - T_SINK_K**4)
q_net_20 = 2.0 * EPS_RAD * SIGMA * (T_LOW_K**4 - T_SINK_K**4)

a_rad_bare_it = P_IT_W  / q_net_69
a_rad_eol     = P_EOL_W / q_net_69

# --- 3. Dry Mass Budget (kg) ---
MASS_BUDGET_KG = {
    "Solar + PMAD (33.61 m^2, 160.4 W/kg)": 67.8,
    "Commodity Compute (10 kW IT)":         65.0,
    "Radiator + Loop (8.54 m^2 @ 69 C)":    41.3,
    "Structure & Avionics":                 33.1,
    "LEO Shielding":                        10.0,
}
TOTAL_DRY_KG     = sum(MASS_BUDGET_KG.values())
RAD_MASS_20C_KG  = 81.8
RAD_SAVING_KG    = RAD_MASS_20C_KG - MASS_BUDGET_KG["Radiator + Loop (8.54 m^2 @ 69 C)"]
KG_PER_EFF_KW    = TOTAL_DRY_KG / (P_EFF_W / 1000.0)

# --- 4. Print Auditable Summary ---
print("=== VecX 10 kW Modular Orbital Node (vecx-node-sim v1.0) ===")
print(f"IT load / EOL load (eta={ETA_PMAD:.2f}) : {P_IT_W:,.1f} W / {P_EOL_W:,.1f} W")
print(f"Effective power / 5-yr energy  : {P_EFF_W:,.0f} W / {ENERGY_KWH:,.0f} kWh")
print()
print(f"--- Two-Sided IR Radiator Check (eps={EPS_RAD:.2f}, T_sink={T_SINK_K:.0f} K) ---")
print(f"q_net @ 20 C (ref)             : {q_net_20:,.1f} W/m^2")
print(f"q_net @ 69 C (DRAM=84 C)       : {q_net_69:,.1f} W/m^2")
print(f"Area (bare 10 kW IT load)      : {a_rad_bare_it:.2f} m^2")
print(f"Area (full EOL incl. PMAD)     : {a_rad_eol:.2f} m^2")
print(f"Thermal mass saving vs. 20 C   : {RAD_SAVING_KG:.1f} kg ({RAD_MASS_20C_KG:.1f} -> 41.3 kg)")
print()
print("--- Dry Mass Budget ---")
for name, kg in MASS_BUDGET_KG.items():
    print(f"  {name:<38}: {kg:5.1f} kg ({100.0 * kg / TOTAL_DRY_KG:4.1f}%)")
print(f"  {'TOTAL DRY MASS':<38}: {TOTAL_DRY_KG:5.1f} kg ({KG_PER_EFF_KW:.2f} kg/eff-kW)")
print()
print("--- Launch-Cost Sensitivity (Marginal Launch Only, 5 yr Dawn-Dusk SSO) ---")
print(f"{'$/kg':>8} | {'Launch/Node':>12} | {'$/eff-kWh':>10} | {'69 C Rad Saving':>15}")
print("-" * 54)
for rate in (50, 100, 500, 1000, 5000):
    node_cost = TOTAL_DRY_KG * rate
    per_kwh   = node_cost / ENERGY_KWH
    rad_save  = RAD_SAVING_KG * rate
    print(f"${rate:>7,} | ${node_cost:>11,.0f} | ${per_kwh:>9.3f} | ${rad_save:>14,.0f}")

print()
print("--- Baseline Orbit & Resilience Reference ---")
print("5-yr Hall propellant : 400 km = 49.98 kg | 550 km = 3.97 kg | 650 km = 0.85 kg")
print("Resilience tax       : 1/wk = 1.44% | 1/day = 2.52% | 1/12h = 3.26% | 1/hr = 10.21%")
print("TCO break-even $/kg  : $42 ($0.08/kWh) | $335 ($0.18/kWh) | $697 ($0.30/kWh)")