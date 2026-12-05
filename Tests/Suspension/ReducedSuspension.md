# Reduced-coordinate suspension V1

> The model limits below describe the earlier V1 checkpoint. Independent vertical
> wheel mass and compliant tire-normal support are implemented in
> [UnsprungMass.md](UnsprungMass.md); read that document for the current model.

## Model

The vehicle chassis remains the only suspension-related rigid body. Control arms,
uprights, struts, tie rods, and rack are massless kinematic members. Their poses
are computed from suspension hardpoints and rendered from those poses; they are
not independent rigid bodies and do not exchange iterative joint impulses.

Each corner solves four generalized coordinates: one lower-arm rotation and
three upright orientation parameters. The upright translation is eliminated by
closing the lower ball joint exactly. Four residuals close the strut axis, tie
rod length, and wheel-hub height. Front corners share a scalar rack travel;
requested inner/outer steering angles determine the rack estimate, while the
hardpoint geometry determines the resulting wheel angles. A damped Newton solve
with a finite-difference Jacobian and line search finds the pose.

The rendered arm, upright, hub, strut and tie rod follow the solved hardpoints.
The existing raycast wheel query and tire model still calculate suspension and
tire loads and apply them to the chassis. Wheel spin remains a scalar degree of
freedom. This is a reduced kinematic linkage model, not a complete multibody
force model.

## Physical limits

- Link masses, link inertia, bushing compliance, and individual link reaction
  forces are omitted. Their influence is not represented as separate unsprung
  masses.
- Vertical contact and tire compliance still come from the existing wheel
  raycast/tire model. This work does not replace the tire with deformable
  geometry or add wheel-hop mass.
- Hardpoints are measured from the current imported S1 E2 model, not confirmed
  factory suspension drawings. Geometry precision is therefore limited by that
  source model.
- The pose solver accepts a candidate only when its residual is at most 0.1 mm.
  If requested wheel travel cannot close the links, it retains the last valid
  link pose and records `target_height_error`; it does not stretch the links.
- The solver was exercised over the modelled test range, including inversion,
  but that does not establish valid geometry at every possible suspension
  travel or with failed/removed parts.

## Verification (Godot 4.7.2, headless)

| Test | 60 Hz | 120 Hz |
|---|---:|---:|
| Reduced suspension integration (rest, drive, steer, brake, reverse, recovery/inversion) | Pass | Pass |
| Full vehicle integration (road, cameras, telemetry, wheelhouse, safe exit, recovery) | Pass | Pass |
| Static/link visual closure | Pass | Pass |
| W-only straight launch | Fails strict 0.5 m lateral-offset limit: 0.637 m | Fails strict 0.5 m lateral-offset limit: 0.609 m |
| Flat tire contact, 8 m/s | RMS vertical acceleration 0.148 m/s² | 0.159 m/s² |
| 30 mm bump, 4 m/s | RMS vertical acceleration 0.783 m/s² | 0.735 m/s² |
| 30 mm bump, 8 m/s | RMS vertical acceleration 1.541 m/s² | 1.532 m/s² |

Across the inversion/integration test, maximum hard-link residual was 0.020 mm
at both rates. In the link visual test, maximum solver residual was 0.0196 mm,
tie-rod length error 0.0163 mm, and rendered hub deviation 0.0 mm. The steering
geometry produces about 0.17 degrees of inner/outer difference at a moderate
command; the existing model hardpoints limit the Ackermann effect.

The straight-launch failure is small but real: the car travels 43.1–44.7 m and
ends with 1.15/1.06 degrees of heading error. This is a major improvement over
the earlier massful-link run, but the current imported geometry still does not
meet the existing 0.5 m drift gate. The measured runs do not isolate whether
the remaining drift comes from toe geometry, force asymmetry, or contact solver
error, so this must not be described as fully resolved.

Measured force-callback time averaged about 0.50–0.52 ms at 60/120 Hz in the
reduced-suspension integration test, with a 4.2 ms peak in the 120 Hz full
vehicle test. This is the full vehicle force callback, not an isolated
benchmark of just the kinematic solver.

The tarmac CSV tests and integration CSV were written under `/tmp/longcrest_*`.
Godot's user-data folder was redirected to `/tmp/longcrest_userdata` for
integration telemetry. The usual `user://logs` warning is a sandbox write-path
issue; it did not affect the tests when data output was directed to `/tmp`.

## Re-run

```sh
$HOME/Applications/Godot --headless --path . --fixed-fps 60 --script res://Tests/Suspension/ReducedSuspensionTest.gd -- --60
$HOME/Applications/Godot --headless --path . --fixed-fps 120 --script res://Tests/Suspension/ReducedSuspensionTest.gd
$HOME/Applications/Godot --headless --path . --fixed-fps 60 --script res://Tests/Suspension/TarmacChatterTest.gd -- --60 --output=/tmp/longcrest_tarmac
$HOME/Applications/Godot --headless --path . --fixed-fps 120 --script res://Tests/Suspension/TarmacChatterTest.gd -- --output=/tmp/longcrest_tarmac
```
