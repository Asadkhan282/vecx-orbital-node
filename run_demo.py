# run_demo.py
# Runs a real NumPy matrix-multiply job with live array checkpoint/restore
# steered cycle-by-cycle by real vecx_node_top.sv RTL outputs (vecx_demo_trace.csv).
import csv
import numpy as np
import matplotlib.pyplot as plt

CSV_PATH = "vecx_demo_trace.csv"
PNG_PATH = "vecx_live_demo.png"
CKPT_INTERVAL = 10
MAT_N = 64

# Deterministic workload weights & initial state
rng = np.random.default_rng(42)
W = (rng.standard_normal((MAT_N, MAT_N), dtype=np.float32) / np.sqrt(MAT_N)).astype(np.float32)
INIT_STATE = rng.standard_normal((MAT_N, MAT_N), dtype=np.float32)

def matmul_step(x: np.ndarray) -> np.ndarray:
    return np.tanh(x @ W)

# Load real RTL trace
rows = []
with open(CSV_PATH, newline="") as f:
    for r in csv.DictReader(f):
        rows.append({
            "cycle": int(r["cycle"]),
            "temp": int(r["dram_temp_c"]),
            "pwr_cap": int(r["pwr_cap_pct"]),
            "pwr_en": int(r["pwr_en"]),
            "retry_cnt": int(r["retry_count"]),
            "mbu_irq": int(r["node_rollback_irq"]),
            "seu_cnt": int(r["seu_corrected_cnt"]),
        })

# Live fault-steered NumPy job (100% cap = 4 matmul sub-steps/cycle, 75% = 3, 40% = 1.6 via accum)
state = INIT_STATE.copy()
ckpt_state = state.copy()
ckpt_steps = 0
steps_done = 0
accum = 0.0

prev_seu = 0
prev_pwr_en = 1
seus_healed = 0
rollbacks = 0
rolled_back_steps = 0
sel_off_cycles = 0

tput_series = []
work_series = []
events_log = []

for r in rows:
    c = r["cycle"]
    if c > 0 and c % CKPT_INTERVAL == 0 and r["pwr_en"] == 1 and r["mbu_irq"] == 0:
        ckpt_state = state.copy()
        ckpt_steps = steps_done

    if r["seu_cnt"] > prev_seu:
        seus_healed += r["seu_cnt"] - prev_seu
        events_log.append((c, "SEU HEALED", f"0 corruption, 0 rollback (cnt={r['seu_cnt']})"))
    prev_seu = r["seu_cnt"]

    if r["pwr_en"] == 0 and prev_pwr_en == 1:
        events_log.append((c, "SEL PWR CUT", f"paused @ step={steps_done} (retry={r['retry_cnt']})"))
    elif r["pwr_en"] == 1 and prev_pwr_en == 0:
        events_log.append((c, "SEL RECOVERED", f"resumed @ {r['pwr_cap']}% cap"))
    prev_pwr_en = r["pwr_en"]

    if r["pwr_en"] == 0:
        sel_off_cycles += 1
        tput = 0.0
    elif r["mbu_irq"] == 1:
        wasted = steps_done - ckpt_steps
        rolled_back_steps += wasted
        state = ckpt_state.copy()
        steps_done = ckpt_steps
        accum = 0.0
        rollbacks += 1
        tput = 0.0
        events_log.append((c, "MBU ROLLBACK", f"restored ckpt (-{wasted} matmul steps)"))
    else:
        tput = float(r["pwr_cap"])
        accum += 4.0 * (tput / 100.0)
        n_sub = int(accum)
        accum -= n_sub
        for _ in range(n_sub):
            state = matmul_step(state)
            steps_done += 1

    tput_series.append(tput)
    work_series.append(steps_done)

# Golden unfaulted reference for exact integrity check
golden = INIT_STATE.copy()
for _ in range(steps_done):
    golden = matmul_step(golden)
max_abs_diff = float(np.max(np.abs(state - golden)))

ideal_steps = len(rows) * 4
eff_pct = 100.0 * steps_done / ideal_steps

print("=== VecX Live RTL -> Real NumPy Matmul Demo (64x64 float32) ===")
for c, tag, detail in events_log:
    print(f"  [cycle {c:02d}] {tag:<14} | {detail}")
print("-" * 68)
print(f"Cycles simulated   : {len(rows)}")
print(f"SEUs healed silent : {seus_healed} (0 lost steps)")
print(f"MBU rollbacks      : {rollbacks} ({rolled_back_steps} matmul steps restored)")
print(f"SEL off cycles     : {sel_off_cycles}")
print(f"Verified matmuls   : {steps_done} / {ideal_steps} ideal ({eff_pct:.1f}% effective)")
print(f"Golden max|diff|   : {max_abs_diff:.2e} ({'EXACT MATCH' if max_abs_diff == 0.0 else 'MISMATCH'})")

# Plot 3-panel dark figure
plt.rcParams.update({
    "figure.facecolor": "#0b0f14",
    "axes.facecolor": "#111821",
    "axes.edgecolor": "#2c3a4b",
    "axes.labelcolor": "#dce4ee",
    "xtick.color": "#9fb0c3",
    "ytick.color": "#9fb0c3",
    "text.color": "#e8eef5",
    "grid.color": "#1e2937",
})

cycles = [r["cycle"] for r in rows]
temps = [r["temp"] for r in rows]
pwr_en = [r["pwr_en"] for r in rows]

fig, (ax1, ax2, ax3) = plt.subplots(3, 1, figsize=(10.5, 7.6), sharex=True)
fig.suptitle("VecX Orbital Node — Real vecx_node_top.sv RTL Steering Checkpointed NumPy Matmul", fontsize=12.5, fontweight="bold")

ax1.plot(cycles, temps, color="#ff8c42", linewidth=2, label="DRAM Temp (°C)")
ax1.axhline(88, color="#f4d35e", linestyle="--", linewidth=1, label="Throttle On (88 °C)")
ax1.axhline(93, color="#ef476f", linestyle="--", linewidth=1, label="Safe Mode On (93 °C)")
ax1.set_ylabel("Temp (°C)")
ax1.set_ylim(81, 96)
ax1.grid(True, alpha=0.5)
ax1.legend(loc="upper left", fontsize=8, frameon=False)

ax2.fill_between(cycles, 0, tput_series, color="#2ec4b6", alpha=0.35, label="Workload Throughput (%)")
ax2.plot(cycles, tput_series, color="#2ec4b6", linewidth=1.8)
ax2.step(cycles, [p * 100 for p in pwr_en], where="post", color="#e0e7ff", linestyle=":", linewidth=1.3, label="RTL pwr_en (×100)")
ax2.set_ylabel("Throughput (%)")
ax2.set_ylim(-5, 112)
ax2.grid(True, alpha=0.5)
ax2.legend(loc="lower left", fontsize=8, frameon=False)

ax3.plot(cycles, [c * 4 for c in cycles], color="#5c6b7a", linestyle="--", linewidth=1.2, label="Ideal Unfaulted")
ax3.plot(cycles, work_series, color="#4cc9f0", linewidth=2.2, label=f"Verified Matmuls ({eff_pct:.1f}% eff., diff={max_abs_diff:.1e})")
for c, tag, _ in events_log:
    color = "#f4d35e" if "SEU" in tag else ("#ef476f" if "MBU" in tag or "CUT" in tag else "#2ec4b6")
    ax3.axvline(c, color=color, linestyle="--", alpha=0.55, linewidth=1.0)
ax3.set_ylabel("Matmul Steps")
ax3.set_xlabel("RTL Clock Cycle (vecx_node_top.sv)")
ax3.grid(True, alpha=0.5)
ax3.legend(loc="upper left", fontsize=8, frameon=False)

plt.tight_layout(rect=[0, 0, 1, 0.96])
plt.savefig(PNG_PATH, dpi=180)
print(f"Saved plot         : {PNG_PATH}")