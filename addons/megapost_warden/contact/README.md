# Live Warden contact kernels

Two stateless CPU reductions: the rear panel's per-bone peak and the attack envelope's per-bone outward vector. Inputs are the original exported probes and **this tick's** bone transforms/limb spheres; data packets are generated from the GDScript constants at setup. The reference scripts still own animation, IK, inertia, contact response, reset and release. No FPS assumption or motion cache. The GDScript reference path is used if the optional kernel is unavailable.

The included DLL is for Windows x86-64, single precision. Build out of tree with the public `core/extension/gdextension_interface.h` from Godot `4.3-stable` (SHA-256 `4c3ee9086958ea41f0874bdb4326fc30a7064e15b9e75614a19cc618fa88284e`). From this directory, with Zig 0.14.1:

```
zig cc -std=c11 -target x86_64-windows-gnu -mcpu=baseline -O2 -ffp-contract=off -fno-fast-math -fno-strict-aliasing -Wall -Werror -fvisibility=hidden -shared -s -I<godot-header-dir> warden_coat.c -o <build-dir>/warden_coat.win64.dll
```

Copy just the DLL back next to the manifest. No project import or custom engine build is required for loose-project execution. Do not reorder probe accumulations or enable reassociation: the shell uses discrete polar cells and strict max-vector ties. Compare actual skinned geometry and transition frames against the reference when changing kernels.
