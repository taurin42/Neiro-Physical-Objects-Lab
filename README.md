[README.md](https://github.com/user-attachments/files/35746001/README.md)
# Neiro Physical Objects Lab

[Читать по-русски](docs/README.ru.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md)

An experimental BeamNG.drive project for exploring when static roadside objects should gain physics. Fork it, try a different selection or collision-update strategy, and compare what happens on the same road. The tree and guardrail packages are runnable examples of the same approach.

The current implementation checks a short path along the car’s velocity. When a supported object is likely to be hit, the project swaps in a physics prop. Intact props can be reused after the car passes. Damaged props have separate cleanup rules.

## Build and try it

1. From the repository root, run `pwsh -NoProfile -File ./build.ps1` with PowerShell 7 or later. No game installation is needed for packaging.
2. Copy one or both ZIPs from `dist/` to the `mods` folder in your BeamNG.drive user folder. Keep the ZIPs packed and replace earlier copies with the same names.
3. Start Freeroam. Both packages register panels under **Options → Gameplay → Физические объекты**. The settings labels are in Russian.

The current target is BeamNG.drive **0.40.6.0**. Coverage depends on the map’s model names, object types and scales. The current strategy still uses an engine-wide static collision rebuild, which can cause a visible frame-time spike on large maps.

## Where to start

| If you want to change… | Start here |
| --- | --- |
| Which trees or shrubs are eligible | [`neiroPines.lua`](mods/neiro_breakable_pine/lua/ge/extensions/neiroPines.lua) |
| Which rail shapes can be replaced | [`ngRoadGuardrails.lua`](mods/neiro_guardrail/lua/ge/extensions/ngRoadGuardrails.lua) |
| When an object is likely to be hit | [`impactPath.lua`](mods/neiro_breakable_pine/lua/common/neiro/impactPath.lua) |
| How swaps and static collision rebuilds are scheduled | [`objectStreaming.lua`](mods/neiro_breakable_pine/lua/common/neiro/objectStreaming.lua) |
| How props bend or break | [Model generators](tools/README.md) and `.jbeam` files under each package’s `vehicles/` |

Both packages ship copies of the shared Lua files so either package can run alone. Edit both copies together. The build checks that they match.

## License

Original project material is available under the [MIT License](LICENSE). See [third-party notices](THIRD_PARTY_NOTICES.md) for game assets and runtime dependencies.
