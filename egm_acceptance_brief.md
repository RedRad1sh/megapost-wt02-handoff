# MegaPost Full-Task Acceptance Brief

## TargetFile

`C:/Users/nkucherenko/.qoder/projects/C--Users-nkucherenko-agent-coding-megapost-godot4-starter/memory/map-generation-original-task.md`

## Review mode

EGM `egm-review` uninterrupted flow adapted from design review to implementation acceptance. Reviewers are read-only. They must inspect the current tree and distinguish code evidence, runtime evidence, visual evidence, and not-proven claims. Do not modify production code or tests.

## Original acceptance contract

1. Revisit the entire procedural map generation system, not one visual defect.
2. Postal districts must have meaningful, district-specific objects, infrastructure, and workflows rather than misplaced decorative props.
3. Floors, walls, props, platforms, building volumes, and generated transitions must have real collision behavior.
4. Ladders, elevators, openings, landings, and floors around them must work for a normal PlayerCourier with collisions enabled.
5. The player must be able to reach and inspect the finite lower and upper limits. Current agreed vertical contract is backbone tiers `-150..75`.
6. District/biome boundaries and transitions must be readable through architecture, materials, light, infrastructure, and postal function.
7. The world must contain varied height profiles, density, bridges, shafts, voids, technical and residential sections, and plausible structural supports; it must not be a field of identical towers.
8. Building-to-building transitions must be tied to actual building floors/volumes with landings and supports, not a regular grid of floating square platforms.
9. Hive and Cleft must remain detailed, geometrically and visually dominant megastructures, visible from distant physical observation points; the city must not be removed or hidden to fake the view.
10. Ordinary gameplay traversal must be real. Spectator mode, free flight, collision disabling, or FOV changes are not acceptance substitutes.
11. The later regressions are part of the same acceptance: eliminate the floor duplicate/z-fighting source, show loading progress during non-empty streaming queues, enlarge streaming range without removing progressive budget guards, and keep the HOME start safe zone free of an overhead ceiling/rib structure.
12. Tests and captures must reflect the current tree. A report generated before the latest fixture/code change is stale evidence.

## Evidence rules

- `PASS`: a current runtime marker/exit code or directly inspected current artifact proves the exact claim.
- `FAIL`: a current reproducible failure or direct contradiction.
- `NOT PROVEN`: static presence, an indirect test, stale artifacts, or a test that does not exercise the claimed behavior.
- The full postal suite is a regression signal, not by itself proof of the visual and player-facing contract.
- A test name or marker is not accepted without checking that the asserted condition is actually reached and that no runtime error truncated the test.

## Current tree and evidence paths

Project: `C:/Users/nkucherenko/agent-coding/megapost_godot4_starter`
Godot: `C:/Users/nkucherenko/agent-coding/godot-tools/Godot_v4.7.2-stable_win64_console.exe`

Primary sources:
- `world/gen/WorldGrid.gd`
- `world/gen/CellBuilder.gd`
- `world/WorldStreamer.gd`
- `world/gen/UniqueHorizonLOD.gd`
- `ui/HUD.gd`
- `ui/HUD.tscn`
- `core/WorldBatch.gd`
- `MainGame.tscn`
- `GameManager.gd`
- `player/PlayerCourier.gd`

Relevant acceptance harnesses:
- `tools/test_postal_generation_suite.gd`
- `tools/test_world_runtime_contract.gd`
- `tools/test_local_volume_clearance.gd`
- `tools/test_ladder_placement.gd`
- `tools/test_vertical_traversal.gd`
- `tools/test_observation_points.gd`
- `tools/test_macro_connectors.gd`
- `tools/test_station_floor_overlap.gd`
- `tools/test_station_lane_overlap.gd`
- `tools/test_station_roof.gd`
- `tools/test_stream_budget.gd`
- `tools/test_postal_fixtures.gd`
- `tools/capture_loading_progress.gd`
- `tools/capture_observation_points.gd`

Known current runtime evidence to verify independently, not trust blindly:
- `POSTAL GENERATION SUITE PASS tests=20 failures=0 runtime_error_tests=0`
- focused checks reported 16/16 PASS after the local ladder fixture sample was corrected
- earlier PNG paths under `user://acceptance_loading_progress.png` and `user://observation_captures/`

## Mandatory rendered-frame gate

A full acceptance is not complete without opening current windowed runtime frames through a vision-capable reviewer. Do not treat PNG existence, file timestamps, capture exit codes, or textual markers as visual inspection. The visual gate must inspect, at minimum:

- the loading-progress frame while the queue is non-empty;
- a ground/player frame for city presence, floor artifacts, and floating-platform-grid evidence;
- an upper observation/overview frame for height variety and transition readability;
- a machine/sorting observation frame for HOME ceiling clearance and district-specific postal identity;
- a Hive frame and a Cleft frame for distant readability, detail, and dominant scale.

For each frame, record the exact source path and timestamp, what is visibly observed, and `PASS`, `FAIL`, or `NOT PROVEN`. A still cannot prove dynamic flicker or collision; combine it with a live/runtime marker and keep the limitations explicit. If a vision-capable reviewer cannot open a frame, mark that frame `NOT RUN`, never infer success from metadata.

## Required report format

For every item 1-12 and every mandatory frame, report: verdict (`PASS`, `FAIL`, or `NOT PROVEN`), exact evidence with file:line, frame path/timestamp, or command/marker, and the remaining limitation. Separate static evidence from live/player-visible evidence. Include first blocking findings before positive results. Do not propose or apply fixes during this acceptance review.
