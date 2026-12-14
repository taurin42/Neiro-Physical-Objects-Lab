# Neiro Physical Objects Lab

[Русский](README.ru.md) · [GitHub Releases](../../releases)

An experimental BeamNG.drive mod by **Neiro**. Supported trees can break on impact. Supported guardrails bend during glancing impacts. A hard hit into the face of supported W-beam and Italy rail sections can tear the rail and open a gap. The supports stay attached. One mod ZIP contains both features.

## Install

1. Download `neiro_lab_0.2.0.6.zip` from [Releases](../../releases).
2. Disable older Neiro Lab releases, separate tree and guardrail mods, and the West Coast prototypes in Mod Manager.
3. Open the user folder from the BeamNG.drive launcher. Place the ZIP in its `mods` folder and leave it packed.
4. Enable the mod and load a map in Freeroam.
5. To adjust it, open **Options → Gameplay → Физические объекты** (Physical Objects). Save your settings and reload the map. The settings panel uses Russian labels.

## What the mod does

- Scans the map for supported trees and guardrails. Recognized East Coast tree clusters can activate individual trunks.
- Prepares reusable physics objects at map load, with extra guardrail models in dense areas, and activates them near likely impacts.
- Provides separate strength and weight sliders for trees and guardrails. Strength ranges from 25% to 200% and weight from 75% to 200%. All four sliders default to 100%.
- Shows the active physics objects, long frames, and collision rebuilds in its diagnostics panel.

## Beta limitations

Designed for Freeroam. Coverage depends on the map assets. Unsupported tree groups, distant scenery, and some custom objects keep their original behavior. Separate guardrail panels do not connect to one another. Dense traffic, teleporting, and low frame rates can lead to missed activations. Avoid saving a map in World Editor while the mod is enabled.

For bug reports, include the BeamNG.drive version, map, exact location, and the diagnostics panel if available.

## Build from source

From the repository root, run PowerShell 7 or later.

```powershell
pwsh -NoProfile -File ./build.ps1
```

The installable archive is written to `dist/neiro_lab_0.2.0.6.zip`. Run `node verify.cjs` from the repository root to check physics configurations and slider wiring.

## Credits and license

Mod by **Neiro**. See [LICENSE](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md). Some materials use textures from the installed game.
