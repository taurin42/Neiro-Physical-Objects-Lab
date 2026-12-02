# Contributing

Fork the repository and keep each change focused on one experiment. A pull request should describe the behavior you changed, the BeamNG.drive version and map you tried, and the result.

## Check a change

1. Run `pwsh -NoProfile -File ./build.ps1`. If you change a helper in `lua/common/neiro/`, make the same edit in both packages.
2. Try trees alone, guardrails alone and both together if your change affects shared code.
3. Drive directly into a supported object, pass one without contact, turn back toward an object, and stand still nearby. Check for late swaps, invisible collisions and objects that fail to return.
4. For performance experiments, compare the same route, car, camera and game settings. Report the longest frame times and the number of visible hitches alongside average FPS.

For a classification change, include the map and original mesh filename. For a physics change, mention whether you edited a JBeam file directly or changed its generator. If you add external material, include its origin and redistribution terms.
