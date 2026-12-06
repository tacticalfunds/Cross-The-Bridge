# Studio integration (Place1)

Nothing in this repository has been installed in Place1. There is no verified
Studio-to-GitHub sync. Follow these steps in a **copy** of the place first.

## 0. Back up
File → Save a copy of Place1 (for example `Place1-backup.rbxl`).

## 1. Make BridgePhysics a ModuleScript (contract unchanged)
`BridgeServer` calls the tested physics only through `src/server/PhysicsAdapter.luau`:
`Init(bridge)`, `Blast(position, radius, strength)`, `Reset()`, `GetStatus()`,
`RepairNearest(position, maxDistance) -> {success, reason?, segmentName?, healthPercent?}`.

* If `ServerScriptService.BridgePhysics` is already a **ModuleScript** that returns
  that table, change nothing.
* If it is a **Script**, create a ModuleScript named `BridgePhysics`, paste the
  body in, and end it with `return { Init = Init, Blast = Blast, Reset = Reset,
  GetStatus = GetStatus, RepairNearest = RepairNearest }`. Remove any
  self-start code (`Init(workspace.StudBridgeMap.Bridge)`), because BridgeServer
  calls `Init` once. Keep the old Script disabled for reference.
* If this step is skipped, BridgeServer logs `DEGRADED` and runs rounds with no
  bridge destruction. It never substitutes native Explosion joint breaking.

`BlastStrength` is passed through unchanged (default `nil`, which uses the
physics default of 75 damage). The radius defaults to 16.

## 2. Sync the code
Option A: use Rojo 7 (recommended).
```bash
rojo serve default.project.json
```
Connect from the Rojo Studio plugin. The project maps only these instances:

| Repository path | Studio instance |
|---|---|
| `src/shared/BridgeCore` | `ReplicatedStorage.BridgeCore` (Folder of ModuleScripts) |
| `src/shared/BridgeUI` | `ReplicatedStorage.BridgeUI` |
| `src/server` | `ServerScriptService.BridgeServer` (Script, with ModuleScript children) |
| `src/client` | `StarterPlayer.StarterPlayerScripts.BridgeUIClient` (LocalScript) |
| `tests` | `ServerStorage.BridgeTests` (not run automatically) |

Rojo does not touch Workspace, `BridgePhysics`, `BridgeSettings`, `BridgeAction`
or StarterGui.

Option B: copy by hand. Create the same instances and paste each file in.
`init.server.luau` / `init.client.luau` become the Script / LocalScript itself.
Every other `.luau` file becomes a ModuleScript named after the file, without
the extension (`*.spec.luau` becomes `X.spec`).

## 3. Disable the old scripts (don't delete them yet)
* `ServerScriptService.BridgeGame` → `Enabled = false`. BridgeServer refuses to start while it is enabled.
* `StarterGui.BridgeHUD.BridgeClient` → `Enabled = false`. You can also disable the whole `BridgeHUD` ScreenGui.
* Keep `ReplicatedStorage.BridgeAction` (it is reused, or created if missing).
* Keep `ServerScriptService.BridgeSettings`. Its attributes override `Config.luau` and apply live.
  Nested keys use `Table_Key`, for example `Abilities_Smokes` or `Targeting_RunnerPressure`.

## 4. Check the map assumptions
* `Workspace.StudBridgeMap.Bridge` children: Models with `BridgeSegment=true`.
  `AimPosition` is optional and falls back to the pivot. You can add an optional `Route` (`Main|Lower|Shortcut`)
  or `SafeFromAuto=true` attribute to override the name-based rules.
* `Cannons.Cannon1..3`, each with a `Barrel` used as the shell origin. Any `ProximityPrompt` inside the cannon mounts it.
  `ReturnPad` dismounts it, with a 2-second grace after mounting.
* `Finish` (Part or Model) is the escape volume, padded by `FinishPadding`.
* `Landscape.River` sets the elimination height (top surface + `RiverMargin`).
* `SpawnLocation`, `ResetButton` (its ProximityPrompt or ClickDetector works on a solo server only),
  and `GalleryPortal1` (used if the map has no `SpectatorPosition` attribute).
* If the spectator gallery sits inside the bridge bounding box, spectators within 25 studs of it are allowed.
  Otherwise any spectator who walks onto the bridge is returned to the gallery.

## 4b. One-paste setup script
Paste the whole of `tools/StudioSetup.luau` into the Studio command bar (Edit mode) and press Enter.
The script:
* disables the legacy scripts;
* checks the BridgePhysics contract;
* applies the stud `CanQuery`/`CanTouch` performance pass;
* tags tollhouse cover;
* reports anything missing.

It is undoable with Ctrl+Z and safe to rerun. Streaming is opt-in through `ENABLE_STREAMING` at the top.

## 5. Run the tests in Studio
In the command bar:
```lua
require(game.ServerStorage.BridgeTests.StudioRunner)()
```
The output should end with `BridgeCore tests: N passed, 0 failed`.
You can also run them from a terminal with the Luau CLI, from the repository root: `luau tests/run.luau`.

## 6. Playtest checklist (needs Studio; not yet performed with this code)
1. Solo: the lobby countdown appears, then Practice role, then the cannons fire every 3 s only in Battle.
   After 16 shells each cannon restocks for 8 s.
2. Repair, sprint and smoke work once each. Repair is not used up when nothing is in range.
3. River fall in solo sends you back to camp. Reaching the finish adds +1 Crossings and ends the round as AllEscaped.
4. Test 2-3 players with Test → Clients and Servers. Check roles (1 attacker per 3 players, at least 1),
   rotation across rounds, mount and Leave, Aim steering, eliminated players moved to the gallery, and spectator cycling.
5. Disconnect the attacker mid-battle: the cannon keeps auto-firing. Disconnect all runners: the round ends (NoRunners).
6. ResetButton on solo: shells vanish mid-air (generation cancel), the bridge resets, and Intermission restarts.

## Contracts added on top of the existing ones (all optional for older clients)
* Map: `Waiting`, `LastEndReason`, `LastEscaped`, `LastRunners`, `RoundEndsAt`
* Player: `Eliminated`, `SprintUntil`
* Cannon: `MaxAmmo`, `NextShotAt`, `FireInterval`, `RestockTime`, `AutoFire`, `Occupant`, `AutoTarget`
* Client event `Impact(position, radius)`: the client draws the cosmetic blast (`src/client/ImpactFX.luau`). No server Explosion is created.
  `BridgeAction` attribute `ImpactSoundId` is the boom sound. Set your own free Creator Store sound with a `ImpactSoundId` string attribute on BridgeSettings.
* Player attribute `ConcussedUntil` (server time) is set while the player is dazed. `TinnitusSoundId` is an optional BridgeAction attribute for ear ringing.
* Client event `Knockback(Vector3)`: the owning client adds this velocity to its own root part.
* Workspace.BridgeRuntime: runtime shells, `ShellTelegraph` parts (attributes `LandsAt`, `Cannon`) and smoke clouds
* `Fire` is accepted but only steers, the same as `Aim`. No request adds a shot.
