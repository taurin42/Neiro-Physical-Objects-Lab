# Changelog

## 0.1.0-beta.2

- Select breakable objects in a short sweep that follows the car's actual motion. Parked cars leave nearby objects static.
- Query nearby objects through BeamNG's spatial indices and keep physics props active briefly after a near miss to avoid repeated swaps.
- Share the frame budget and batch collision updates between trees and guardrails. Distant restorations can join the next rebuild.
- The adaptive setting controls the active-object limit when frame time rises. The new selection runs with either setting.

## 0.1.0-beta.1

- First packaged beta of Breakable Trees and Deformable Guardrails.
- Shared in-game settings page for both mods under Gameplay.
- Includes the changes that reduce work when nearby objects gain physics or return to their static forms while driving. Frame-time improvements have yet to be verified in a controlled in-game comparison.
