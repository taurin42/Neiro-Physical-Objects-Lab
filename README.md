# Physical Objects Lab

[Русский](README.ru.md) · [GitHub Releases](../../releases)

An experimental BeamNG.drive mod by **Neiro**. Supported trees break on impact, guardrails deform and can tear, and road lamps and utility poles can bend or break.

## Install

1. Download `physical_objects_lab_0.2.0.10.zip` from [Releases](../../releases).
2. Disable previous Neiro Lab releases and the individual tree and guardrail mods in Mod Manager.
3. Open the user folder from the BeamNG.drive launcher. Place the ZIP in its `mods` folder and leave it packed.
4. Enable the mod and load a map in Freeroam.
5. Open **Options → Gameplay → Физические объекты** (Physical Objects) to adjust the settings. Save them and reload the map. The settings panel uses Russian labels.

## Features

- Scans the map for supported trees, guardrails and poles. Known tree meshes use one of seven trunk sizes based on the original collision diameter.
- Prepares reusable physics objects and activates them near likely impacts. Compatible neighboring guardrail sections are connected by breakable joints.
- Allows separate strength and weight settings for trees, guardrails and poles. Strength ranges from 25% to 200% and weight from 75% to 200%.
- Shows active physics objects, slow frames and collision rebuilds in its diagnostic panel.

## Beta limitations

Designed for Freeroam. Coverage depends on map assets. Unsupported or overlapping objects retain stock behavior. Dense traffic, teleporting and low frame rates can lead to missed activations. An exhausted pool can trigger a local stock collision rebuild, causing a pause. Avoid saving a map in World Editor while the mod is enabled.

Version 0.2.0.10 reduces a known cause of stutter on Italy with larger density-based pools and earlier section reuse. Local checks passed, and in-game impact behavior and frame pacing still need validation.

For bug reports, include the BeamNG.drive version, map, exact location, and the diagnostic panel if available.

## Build from source

From the repository root, run PowerShell 7 or later.

```powershell
pwsh -NoProfile -File ./build.ps1
node verify.cjs
```

The installable archive is written to `dist/physical_objects_lab_0.2.0.10.zip`.

## Credits and license

Mod by **Neiro**. See [LICENSE](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md). Some materials use textures from the installed game.
