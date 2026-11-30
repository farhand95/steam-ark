# Material & Thermodynamics Physics Specification

> **Source of Truth:** `PartRegistry.MATERIAL_PROPS` ([part_registry.gd](file:///f:/Github/Game/steam-ark/prototype_thermo/data/part_registry.gd)) & `BlockThermalSolver` ([block_thermal_solver.gd](file:///f:/Github/Game/steam-ark/prototype_thermo/sim/block_thermal_solver.gd))

## 1. Material Properties Table (SI / ONI-Aligned)

| Material | ID / State | Specific Heat $c$ (J/g·°C) | Thermal Conductivity $k$ (W/m·K) | Density $\rho$ (kg/m³) | Volume per Mass (cm³/g) | Tile / Packet Mass $m$ | Thermal Mass $C = m \cdot c$ |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Water** | `water` / `WATER` | `4.184` | `0.609` | `1000.0` | `1.0` | `1,000 g` (packet) / up to `1,000 cm³` (pool) | `4.184 kJ/°C` per kg |
| **Steam** | `steam` / `STEAM` | `2.01` | `0.025` | `0.598` | `2.0` (packet) | `500 g` (packet) | `1.005 kJ/°C` per packet |
| **Ice** | `ice` / `ICE` | `2.09` | `2.18` | `917.0` | `1.09` | `1,000 g` | `2.09 kJ/°C` per kg |
| **Metal Block (Copper)** | `metal_block` | `0.385` | `60.0` | `8960.0` | `0.112` | `100,000 g` (`100 kg`) | `38.5 kJ/°C` per tile |
| **Insulator Block (Ceramic)** | `insulator_block` | `0.84` | `0.0` | `2500.0` | `0.40` | `400,000 g` (`400 kg`) | `336.0 kJ/°C` per tile |

---

## 2. Governing Thermodynamic Rules

### A. Thermal Mass & Energy Retention
Every tile and fluid mass stores thermal energy proportional to its **thermal mass** ($C$):
$$C = m \cdot c \quad [\text{J/°C}]$$
$$\Delta T = \frac{Q}{C}$$
- Higher $C$ (e.g., Water `4.184 J/g·°C` vs. Copper `0.385 J/g·°C`) retains more thermal energy per °C and resists rapid temperature swings.

### B. Energy-Conserving Conduction (Loss on Sender = Gain on Receiver)
When two adjacent `metal_block` tiles ($A$ and $B$, $T_A > T_B$) conduct heat across a shared face:
$$q_{\text{flux}} = 0.5 \cdot C_A \cdot \frac{T_A - T_B}{n_{\text{cooler}}}$$
- **Sender loses energy:** $T_A' = T_A - \frac{q_{\text{flux}}}{C_A}$
- **Receiver gains energy:** $T_B' = T_B + \frac{q_{\text{flux}}}{C_B}$
- **Net energy change:** $\Delta E_A + \Delta E_B = -q_{\text{flux}} + q_{\text{flux}} = 0$
- `insulator_block` has $k = 0.0\text{ W/(m·K)}$ and blocks all conductive transfer across its faces.

### C. Block-to-Water Heat Exchange
Effective thermal conductivity between `metal_block` ($k_1 = 60.0$) and `water` ($k_2 = 0.609$):
$$k_{\text{eff}} = \sqrt{k_1 \cdot k_2} \approx 6.045\text{ W/(m·K)}$$
$$q = \min\big(k_{\text{eff}} \cdot S \cdot (T_{\text{block}} - T_{\text{water}}),\; C_{\text{block}} \cdot (T_{\text{block}} - T_{\text{water}})\big)$$
The block loses the exact Joules $q_{\text{used}}$ absorbed by the water.

### D. Phase Change: Latent Heat of Vaporization
- **Boiling Point:** $T_{\text{boil}} = 100.0^\circ\text{C}$
- **Latent Heat of Vaporization:** $L_v = 2257.0\text{ J/g}$
1. **Sensible Heating:** Incoming thermal energy $Q$ first raises water temperature up to $100.0^\circ\text{C}$:
   $$Q_{\text{sensible}} = \min\big(Q,\; C_{\text{water}} \cdot \max(0,\; 100.0 - T_{\text{water}})\big)$$
2. **Latent Vaporization:** Remaining energy $Q_{\text{latent}} = Q - Q_{\text{sensible}}$ converts liquid mass directly into Steam gas:
   $$\Delta m_{\text{gas}} = \min\left(m_{\text{water}},\; \frac{Q_{\text{latent}}}{2257.0}\right) \quad [\text{g}]$$
   Once accumulated vaporized mass reaches `100 g` (or the pool empties), a rising `STEAM` packet is spawned.

### E. Heat Source: Fire Pit
- Targets **exactly 1 tile above** (`pos + Vector2i(0, -1)`).
- Delivers `1,500 kJ/tick` (`1.5 MW` thermal equivalent), capped at `300.0°C`.
- Blocked completely if the tile above is an `insulator_block`.
