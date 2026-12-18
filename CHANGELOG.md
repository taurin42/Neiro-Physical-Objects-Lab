# Changelog

## 0.2.0.10 Beta

- Project renamed Physical Objects Lab.
- Added separate density-based reserves for Italy rail families and terminal sections to reduce emergency collision rebuilds. Shorter activation lookahead and earlier release of unused Italy rail sections.
- Includes the 0.2.0.7–0.2.0.9 work on road poles, guardrail joints, wider trunks, and additional Italy tree and pole models.
- Local model and scheduling checks passed. In-game performance and impacts remain to be tested.

## 0.2.0.6 Beta

- Supported W-beam and Italy rail sections can tear and open a gap after a hard impact into the face of the rail. The mounts stay attached. Terminal sections deform.
- On supported Italy rail sections the car contacts the rail surface, reducing snags at the posts during glancing hits.
- The mod reserves more reusable guardrail models in dense areas and can restore nearby stock collisions if it runs short.

## 0.2.1 beta

- Reinforced supported guardrails so they bend while their beams stay connected. Spring supports help distribute the load and reduced friction helps vehicles slide along the railing.
- Expanded tree coverage, including individual trunks in recognized East Coast fir, beech, oak, and aspen groups.
- Improved activation priority for imminent hits and added reserve models for tree clusters.

## 0.2 beta

- Combined breakable trees and deformable guardrails into a single experimental mod.
- Added map-wide discovery of supported objects and prepared reusable physics models at map load.
- Added separate strength and weight controls for trees and guardrails and exposed runtime diagnostics.

## 0.1.0-beta.1

- First packaged beta of Breakable Trees and Deformable Guardrails.
- Shared in-game settings page for both mods under Gameplay.
- Reduced the work done as nearby objects gained physics or returned to their static forms.
