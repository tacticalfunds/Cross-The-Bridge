# Codex handoff: Bridge Siege backend and UI

Status: **CODEX_BACKEND_READY** and **CODEX_UI_READY** (implementation complete in the repository; see the test caveats below).
Branch: `claude/optimistic-wright-f8q6va` (not merged to main; nothing published or deployed).
Nothing here has been installed in Place1. No Studio playtest of this code has been run.

## What exists
### Backend
| File | Role |
|---|---|
| `default.project.json` | Rojo 7 mapping (see docs/INTEGRATION.md) |
| `src/shared/BridgeCore/Config.luau` | All tunables (rounds 8/12/120 s, 16 shells, fire every 3 s, restock 8 s, abilities, targeting weights, rate limits) |
| `src/shared/BridgeCore/Types.luau` | Phase/Role/Route types, the BridgePhysics contract, remote action and event names |
| `src/shared/BridgeCore/RoundMachine.luau` | Intermission→Preparation→Battle state machine, end reasons, generation counter |
| `src/shared/BridgeCore/Session.luau` | Roster, role assignment and fair attacker rotation, one-use kits, escape and elimination, late join, leave |
| `src/shared/BridgeCore/CannonState.luau` | Per-cannon ammo, interval, restock, staggered start, mounted-aim freshness |
| `src/shared/BridgeCore/Targeting.luau` | Weighted fair auto-targeting and Place1 route/safe-zone naming rules |
| `src/shared/BridgeCore/Ballistics.luau` | Flight time, arc, scatter, damage falloff, difficulty curves |
| `src/shared/BridgeCore/Validation.luau` | Vector/NaN/huge/range/bounds validation and action-name checks |
| `src/shared/BridgeCore/RateLimiter.luau` | Token bucket per player and action, plus Cooldown |
| `src/shared/BridgeCore/Scheduler.luau` | Generation-guarded delayed jobs |
| `src/server/init.server.luau` | BridgeServer bootstrap; refuses to run while the legacy BridgeGame is enabled |
| `src/server/ConfigLoader.luau` | Config plus BridgeSettings attribute overrides (live) |
| `src/server/World.luau` | Read-only adapter over Workspace.StudBridgeMap |
| `src/server/PhysicsAdapter.luau` | pcall-isolated adapter to the tested BridgePhysics module (same contract; degraded mode if missing) |
| `src/server/Services/Remote.luau` | BridgeAction gateway: name check, rate limit, pcall dispatch, Notice/Mounted |
| `src/server/Services/Rounds.luau` | Drives the machine; round start/end cleanup; solo ResetButton |
| `src/server/Services/PlayerRoster.luau` | Join/leave/respawn placement, HUD attributes, finish/river monitor, crossings, spectator isolation |
| `src/server/Services/Cannons.luau` | Automatic fire, mount/leave, validated steering, cannon attributes |
| `src/server/Services/Projectiles.luau` | Server shells on one Heartbeat, telegraph rings, generation cancel, Blast, runner damage with cover raycast |
| `src/server/Services/BridgeDamage.luau` | Visible per-hit damage on top of BridgePhysics: deck planks dent and tilt (welds kept, studs follow). At 65% section health or less, hits blow 1-2 planks out as server-owned debris with their studs attached, leaving real gaps. Undone after a successful Repair and after the physics Reset at round start |
| `src/shared/BridgeCore/DentMath.luau` | Pure dent and hole rules (tested in `DentMath.spec`) |
| `src/server/Services/Abilities.luau` | Repair (consumed only on success), Sprint (guarded restore), Smoke (targeting concealment) |

### UI
| File | Role |
|---|---|
| `src/shared/BridgeUI/Theme.luau` | Palette, fonts, sizes, motion |
| `src/shared/BridgeUI/Format.luau` | Pure UI logic: screen selection, clock, ability/ammo states, contrast, UI scale, aim throttle |
| `src/shared/BridgeUI/Components.luau` | Studs, iron brackets, timber panel, labels, buttons, plank meter, ammo rack, progress, role badge, ability button, toasts, warning strip |
| `src/client/init.client.luau` | BridgeUIClient controller: ScreenGui, UIScale, input bindings, remote events, screen switching (20 Hz) |
| `src/client/ImpactFX.luau` | Client-only **concussive** impact: flash and fireball, pressure-wave ring and bubble, ground dust ring of studded cubes, wood chips, two-layer boom, heavy shake. Shell shock within 34 studs: white-out, blur, FOV punch, optional ringing. Respects Reduced Motion and scales with graphics quality |
| `src/shared/BridgeCore/FXMath.luau` | Pure maths for the impact effect (tested in `FXMath.spec`) |
| `src/client/HudState.luau` | Snapshot of map, player and cannon attributes |
| `src/client/Screens/TopBar.luau` | Phase, timer and integrity strip |
| `src/client/Screens/RunnerHUD.luau` | Screen 1 |
| `src/client/Screens/CannonHUD.luau` | Screen 2 (auto-fire status, steering, leave; no fire button) |
| `src/client/Screens/Lobby.luau` | Screen 3 |
| `src/client/Screens/Results.luau` | Screen 4a |
| `src/client/Screens/Spectator.luau` | Screen 4b |
| `docs/ui/UI_DESIGN.md` | Screen-by-screen design |
| `docs/ui/previews.html`, `docs/ui/previews/*.png` | **Concept** mockups (HTML, headless Chromium). **Not Studio captures** |

### Studio automation
`tools/StudioSetup.luau` is a one-paste command-bar script that does most of the Studio checklist (see docs/INTEGRATION.md 4b).

### Concussion gameplay (server)
Runners within `ConcussionRadius` (14) are dazed: WalkSpeed is 9 for 0.9 s (attribute `ConcussedUntil`),
and the HUD shows "DAZED - KEEP MOVING". The daze restores sprint speed if a sprint is still running.
Knockback is now 55, with lift 0.5 and distance falloff. All of this is tunable in Config or BridgeSettings.
Concept sequence: `docs/ui/previews/impact-sequence.png` (HTML concept, not a Studio capture).

### Tests and docs
`tests/TestKit.luau`, `tests/run.luau` (CLI), `tests/StudioRunner.luau`, and `tests/specs/*.spec.luau`
(RoundMachine, Session, CannonState, Targeting, Ballistics, Validation, RateLimiter, Scheduler, UIFormat).
`docs/INTEGRATION.md` and `docs/IMPROVEMENTS.md` (ranked).

## Test results (actual)
* **The Luau specs were NOT executed.** No Luau runtime exists in this cloud container, and installing one
  (luau release download, apt `lua5.4`, pip `lupa`) was refused by the session's permission policy.
  To run them, use `require(game.ServerStorage.BridgeTests.StudioRunner)()` in Studio, or `luau tests/run.luau`.
* What did run:
  * A Python block and bracket balance check over all 50 `.luau` files. It reported two false positives
    (inline `if` expressions at line start) and no real imbalance.
  * A Python check of the WCAG contrast for the theme's colours. It found Danger #E5484D at 4.42:1,
    which was fixed to #F05C60 (5.27:1).
  * Headless Chromium rendering of the six concept previews. They were reviewed visually; the cannon title wrapping
    and the clipped runner objective text were fixed in both the Luau and the mock.
* No Studio playtest of this code. The earlier solo results (auto-fire, restock, physics, abilities) apply to the **old** BridgeGame scripts, not to this code.

## Studio integration
See `docs/INTEGRATION.md`. In short: back up the place, make BridgePhysics a ModuleScript that returns the contract,
sync with Rojo (`rojo serve default.project.json`), and disable `BridgeGame` and `StarterGui.BridgeHUD.BridgeClient`.
Then run StudioRunner and follow the playtest checklist.

## Remaining blockers and limitations
0. **Nobody has done the Studio work yet.** The user's computer is linked but shares no folder with cloud sessions,
   and Studio can only be driven on that machine. Someone with Studio open must run the integration steps.
1. The Luau specs have not been run, and the code has not been type-checked by Luau or Studio. Expect small fixes on first run.
2. It is unknown whether the live `BridgePhysics` is a ModuleScript. The adapter needs one (step 1 of the integration).
3. The meaning of the `strength` argument of `Blast` is assumed to be the damage passed through (default nil means the physics default).
4. Fixed: knockback is now sent to the owning client (`Knockback` event), which applies it to its own character.
5. Multi-client role, balance and rotation validation is still pending (Test → Clients and Servers).
6. Studio-only improvements in docs/IMPROVEMENTS.md (cover walls, stud `CanQuery`/`CanTouch` pass, streaming, route signage, barrel facing) are not done.
7. The impact boom uses a built-in placeholder sound (`rbxasset://sounds/collide.wav`, pitched down). Pick a free Creator Store explosion sound and set `ImpactSoundId`. `TinnitusSoundId` (ear ringing) is empty by default.
8. BridgeDamage assumes deck planks carry `BridgeDeck=true` and that studs are welded straight to their plank. If `BridgePhysics.Reset` rebuilds sections by cloning, dents are simply dropped, which is harmless. If it restores world CFrames, restoring relative to the plank's welded neighbour keeps the two consistent. Verify in Studio.
9. The old StarterGui BridgeHUD should be disabled. The new UI ignores it but would draw on top of it.
