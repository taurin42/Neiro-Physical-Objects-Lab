# Model generators

These Node.js scripts generate the project meshes (`.dae`) and physics definitions (`.jbeam`). A JBeam file describes the model’s physical points, their connections and collision surfaces.

Run from the repository root with Node.js 22 or later.

```sh
node tools/generate-trees.cjs
node tools/generate-road-guardrails.cjs
node tools/generate-driveable-guardrail.cjs
```

Output goes to `generated/vehicles/`, outside the packaged source. Compare it with the matching `mods/<package>/vehicles/` directory, then copy over the files you want to test. The driveable guardrail is a separate placeable prop.

Packaging reads the checked-in assets, so Node.js is optional for building the two ZIPs.
