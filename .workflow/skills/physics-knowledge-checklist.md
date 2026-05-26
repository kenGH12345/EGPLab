name: physics-knowledge-checklist
version: 1.0.0
type: skill
domains: [physics, buoyancy, optics, lever, circuit]
dependencies: []
load_level: project
max_tokens: 2500
triggers:
  keywords: [buoyancy, lever, optics, circuit, fluid, density, force, pressure, physics experiment, physical constant, formula, law, principle]
  roles: [analyst, architect, developer]
description: "Domain-specific knowledge checklist for physics experiments in EGPLab with formulas, constants, bounds, and common-sense gates"
auto_discovered: false
---

# Skill: Physics Experiment Knowledge Checklist

## Overview

This skill is the concrete instantiation of `domain-knowledge-template` for the EGPLab physics domains: **Buoyancy, Optical Reflection, Lever Law, and Basic Circuit**.

Before any physics experiment is designed or coded, the Agent MUST verify all items in the matching domain section below.

---

## Domain 1: Buoyancy (Fluids and Floating Bodies)

### Core Formulas (Mandatory Verification)

| # | Formula Name | Expression | Notes |
|---|-------------|------------|-------|
| 1 | Archimedes Principle | Fb = rho_fluid * g * V_displaced | Fb is buoyant force. MUST use rho_fluid, NOT rho_object. |
| 2 | Weight of object | W = rho_object * V_object * g | Object weight. Sign determines sink/float. |
| 3 | Submersion fraction (floating) | f = rho_object / rho_fluid | Fraction of volume submerged when floating. |
| 4 | Apparent weight (immersed) | W_apparent = W - Fb | Scale reading when object is in fluid. |

| # | Symbol | Meaning | Unit | Canonical Value / Range |
|---|--------|---------|------|-------------------------|
| 1 | rho_fluid | Fluid density | kg/m3 | Water = 1000 (range 900-1050) |
| 2 | rho_object | Object density | kg/m3 | 1 - 25000 (varies by material) |
| 3 | g | Gravitational acceleration | m/s2 | 9.8 (range 9.78-9.83) |
| 4 | V_displaced | Volume of displaced fluid | m3 | Computed, not tunable directly |
| 5 | V_object | Total volume of object | m3 | Must be > 0 |

### Common-Sense Gates

| # | Check | Rule |
|---|-------|------|
| CS-B1 | Density positive | rho_fluid > 0 AND rho_object > 0 |
| CS-B2 | Float/sink consistency | If rho_object < rho_fluid THEN object floats (partial submersion). If rho_object > rho_fluid THEN object sinks (full submersion). If equal, neutral buoyancy. |
| CS-B3 | Fraction bound | 0 <= f <= 1 for floating state. f > 1 means sink. |
| CS-B4 | Force direction | Fb points upward. Weight points downward. Net force direction matches expected behavior. |
| CS-B5 | Scale reading range | Apparent weight must be non-negative. If fully submerged, W_apparent = W - rho_fluid*g*V_object. Zero or negative means object is lighter than displaced fluid (would float/jet). |

### Verified Sources (Cross-check Required)

- Source A: Wikipedia - Archimedes' principle (https://en.wikipedia.org/wiki/Archimedes%27_principle)
- Source B: Wikipedia - Density of water (https://en.wikipedia.org/wiki/Properties_of_water)
- Source C: Engineering Toolbox - Densities of materials (https://www.engineeringtoolbox.com/density-solids-d_1265.html)

### Anti-Patterns (Known Failures in Past Implementations)

- Anti-B1: Using rho_object in buoyancy formula instead of rho_fluid. THIS WAS THE MAIN BUG.
- Anti-B2: Forgetting to distinguish full submersion vs partial submersion visual representation.
- Anti-B3: Allowing negative density values.
- Anti-B4: Using inconsistent units (mixing kg and g without conversion).

---

## Domain 2: Optical Reflection (Plane Mirror / Specular Reflection)

### Core Formulas

| # | Formula Name | Expression | Notes |
|---|-------------|------------|-------|
| 1 | Law of Reflection | theta_reflection = theta_incidence | Angles measured from normal. |
| 2 | Total path (with mirror at x=0) | Path = d1 + d2 | Path length from source to mirror to observer remains constant for same horizontal displacement. |

### Constants and Parameters

| # | Symbol | Meaning | Unit | Canonical Value / Range |
|---|--------|---------|------|-------------------------|
| 1 | theta_incidence | Angle of incidence | degrees | 0 - 90 |
| 2 | theta_reflection | Angle of reflection | degrees | Equals theta_incidence |
| 3 | n_medium | Refractive index | unitless | 1.0 for vacuum/air |
| 4 | wavelength | Light wavelength | nm | 380 - 750 (visible spectrum) |

### Common-Sense Gates

| # | Check | Rule |
|---|-------|------|
| CS-O1 | Angle equality | Reflection angle MUST exactly equal incidence angle. |
| CS-O2 | Angle bounds | Incidence reflection angles must be between 0 and 90 degrees (mirror surface is a hard boundary at 90). |
| CS-O3 | Real image location | For plane mirror, image is virtual and located symmetrically behind the mirror surface. |
| CS-O4 | Path straightness | Light rays travel in straight lines in uniform medium. No bending without refraction. |

### Verified Sources

- Source A: Wikipedia - Specular reflection (https://en.wikipedia.org/wiki/Specular_reflection)
- Source B: HyperPhysics - Law of Reflection (http://hyperphysics.phy-astr.gsu.edu/hbase/phyopt/fresnel.html)

---

## Domain 3: Lever Law (Moments and Torque)

### Core Formulas

| # | Name | Expression | Notes |
|---|------|------------|-------|
| 1 | Torque / Moment | M = F * L | Force times perpendicular distance from fulcrum. |
| 2 | Lever equilibrium | F1 * L1 = F2 * L2 | Clockwise moment equals counter-clockwise moment. |
| 3 | Mechanical advantage | MA = L_effort / L_load | Ratio of effort arm to load arm. |

### Parameters

| # | Symbol | Meaning | Unit | Range |
|---|--------|---------|------|-------|
| 1 | F | Force applied | N | Any real number (negative allowed for direction, but magnitude should be non-negative) |
| 2 | L | Lever arm length | m | > 0 |
| 3 | M | Moment / Torque | Nm | Computed |

### Common-Sense Gates

| # | Check | Rule |
|---|-------|------|
| CS-L1 | Length positive | L1 > 0 and L2 > 0 |
| CS-L2 | Equilibrium consistency | Sum of clockwise moments = sum of counter-clockwise moments at equilibrium |
| CS-L3 | Force direction | Force vector must have a direction consistent with the side of the fulcrum it acts on |
| CS-L4 | Moment sign consistency | Same-side forces produce same-direction moments |

### Verified Sources

- Source A: Wikipedia - Lever (https://en.wikipedia.org/wiki/Lever)
- Source B: Khan Academy - Torque (https://www.khanacademy.org/science/physics/torque-and-angular-momentum)

---

## Domain 4: Basic Circuit (Series)

### Core Formulas

| # | Name | Expression | Notes |
|---|------|------------|-------|
| 1 | Ohm's Law | V = I * R | Voltage = current * resistance |
| 2 | Series resistance | R_total = R1 + R2 + ... | Total resistance sums linearly |
| 3 | Power dissipation | P = I^2 * R = V * I | Heat dissipated in resistor |
| 4 | Kirchhoff's Voltage Law | Sum(V) = 0 | Around any closed loop |

### Parameters

| # | Symbol | Meaning | Unit | Range |
|---|--------|---------|------|-------|
| 1 | V | Voltage / Potential difference | V (volt) | Any real (typically -infinity to infinity but practically bounded by component ratings) |
| 2 | I | Electric current | A (ampere) | -infinity to infinity (negative means opposite direction) |
| 3 | R | Resistance | Ohm (Ω) | >= 0 for passive resistors. Superconductors = 0. |
| 4 | P | Power | W (watt) | I^2 * R, must be non-negative for passive resistors |

### Common-Sense Gates

| # | Check | Rule |
|---|-------|------|
| CS-C1 | Resistance non-negative | R >= 0 for all passive components |
| CS-C2 | Current direction | Current flows from higher potential to lower potential |
| CS-C3 | Power non-negative | P = I^2 * R >= 0 for passive resistors |
| CS-C4 | Series consistency | Current is the same through all series components |
| CS-C5 | Realism check | Voltages and currents should not exceed typical component limits (e.g., 1 kV is unusual for a basic circuit simulator) |

### Verified Sources

- Source A: Wikipedia - Ohm's law (https://en.wikipedia.org/wiki/Ohm%27s_law)
- Source B: Wikipedia - Series and parallel circuits (https://en.wikipedia.org/wiki/Series_and_parallel_circuits)

---

## Cross-Domain Common Rules

These rules apply to ALL physics experiments:

| # | Rule | Description |
|---|------|-------------|
| C1 | Unit consistency | All calculations use SI units. Mixed units must be converted. |
| C2 | Range validation | Every tunable parameter has a documented min/max. The UI enforces it. |
| C3 | Formula verification | Before coding, perform one manual numerical case using the formula to verify it produces the expected result. |
| C4 | Common-sense preview | Before coding, describe verbally what should happen when parameters are at extremes (e.g., zero density, infinite resistance). |
| C5 | Error propagation | If a calculation depends on a previous result, document how errors in the input affect the output. |

## How This Skill Is Used in Workflow

1. At the start of ANALYSE, check if the new experiment matches any domain above.
2. If matching, copy the relevant formulas + parameters into `output/analysis.md`.
3. Execute `web_search` for the sources listed (add verification timestamp).
4. Build a custom `Common-Sense Gate` table for this specific experiment.
5. Only after ALL gates pass, proceed to ARCHITECT.
6. The gates are pasted into `output/architecture.md` as design constraints.

## Update Protocol

When a new physics domain is added (e.g., thermodynamics, electromagnetism induction, wave optics):
1. Create a new ## Domain N: heading in this file.
2. Follow the same structure: Formulas -> Parameters -> Gates -> Sources -> Anti-Patterns.
3. Run web_search to verify all formulas before filing the PR.
4. Update the `triggers.keywords` in the YAML frontmatter to include new domain keywords.