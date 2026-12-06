# Bridge Siege UI design

The previews in `docs/ui/previews/*.png` are **concept mockups** made from
`docs/ui/previews.html` in a headless browser. They approximate the Luau UI over a
placeholder backdrop. **They are not Roblox Studio captures.** No Studio screenshots exist yet.

## Visual system (`src/shared/BridgeUI/Theme.luau`, `Components.luau`)
* **Panel**: a timber frame (wood gradient from light to grain to dark), iron L-brackets with bolts on all four corners,
  a dark inner panel at 92% opacity, an optional 3 px accent strip, and a short row of **raised studs**
  (disc, dark rim, top highlight, drop shadow) on the top edge. Ornament stays on the frame edges.
  Content areas stay plain.
* **Colour**: green `#4CC46A` = runner, amber `#F2A33A` = attacker, cyan `#59D3E0` = highlights, steering and info.
  Red `#F05C60` = danger, yellow `#F0C440` = warnings.
  Every text/background pair is at least 4.5:1 (checked in `tests/specs/UIFormat.spec.luau`).
  Danger was brightened from #E5484D (4.42:1) to pass.
* **Type**: Fredoka One for headings and numbers, Builder Sans Medium/Bold for body text, Roboto Mono for key caps and percentages.
  Minimum 14 px. A thin dark outline keeps text readable over sky and water.
* **Responsive**: one `UIScale` from `Format.uiScale` (reference 1280x720, 0.7-1.35; touch at least 0.8, so 72 px buttons stay at least 56 px).
  `ScreenInsets = CoreUISafeInsets` keeps clear of notches and the Roblox top bar.
  Touch hides key caps. Ability buttons sit bottom-right, above the jump-button zone.
* **Gameplay view**: nothing is drawn in the middle third during play except the transient INCOMING strip and short toasts.

## Screen 1: Runner HUD (`src/client/Screens/RunnerHUD.luau`), preview `runner.png`
* Top centre: **TopBar** shows the phase label, the M:SS timer (red in the last 10 s), and the bridge-integrity meter
  in 10 plank segments, coloured green, then yellow (60% or less), then red (25% or less), with a percentage.
* Top left: **Objective card** with a green accent and studs, the role badge (RUNNER / PRACTICE RUN) and a one-line objective
  that changes for Preparation, Practice and escaped.
* Under the bar: a **warning strip**, either `INCOMING - MOVE! 1.2s` (you are inside a shell's landing ring)
  or `BRIDGE CRITICAL - REPAIR OR RUN`.
* Bottom right: **Repair / Sprint / Smoke** buttons (keys R / F / G, gamepad X / Y / D-pad up).
  States: *ready* (green ring, stud pip per use), *active* (cyan ring with a drain overlay for the 4 s sprint),
  *used*, *locked* ("At battle" during Preparation), *cooldown* (0.75 s client debounce that mirrors the server),
  *hidden* (not a runner).
* Centre: a **YOU CROSSED!** card, shown only in the escaped state.

## Screen 2: Cannon operator HUD (`CannonHUD.luau`), previews `cannon.png` and `cannon-restock.png`
* An amber plaque reading **CANNON n - AUTO-FIRING** with a pulsing lamp (amber while firing, cyan while restocking,
  grey while holding fire outside Battle). It has a 16-shell ammo rack, a bar showing time to the next shot or the restock,
  and a live label (`11 / 16 shells - next shot 1.1s`, `Restocking 5.2s`).
* Aim line: "Steering - shells follow your cursor" (cyan) or "Auto-targeting - point at / tap the bridge to steer" (dim).
* A cursor reticle (desktop) and a **client-only cyan landing ring** on the bridge under the cursor or last touch.
* **LEAVE CANNON** button bottom-right (also Backspace or gamepad B).
* **There is no fire control.** Aim is sent at most every 0.15 s and kept alive every 0.6 s.

## Screen 3: Lobby / Intermission (`Lobby.luau`), preview `lobby.png`
* A noticeboard at top centre: the title, a big countdown, "Round N starts soon",
  three route tiles (Main span / Lower walk / Shortcut, in their route colours), a role explanation and your Crossings.
* Empty state: **Waiting for players** (the timer shows `--:--`). In solo the board explains the practice crossing.

## Screen 4a: Round results (`Results.luau`), preview `results.png`
* Round number, a headline from `LastEndReason`, `X of Y runners crossed` (green if anyone crossed, amber otherwise),
  your personal outcome, the next-round countdown with your crossings, and **CONTINUE**, which shows the lobby.

## Screen 4b: Spectator controls (`Spectator.luau`), preview `spectator.png`
* A status tag: SPECTATING, KNOCKED OUT (red, when eliminated) or NEXT ROUND SOON.
* A bottom bar: `<` / `>` to cycle between active runners (camera subject only, client-side), WATCHING: Name, and MY VIEW.
  It has a **PRACTICE RUN** button on solo servers.
* Empty state: "No runners on the bridge", with the arrows disabled.

## Loading state
Before the map's `Phase` attribute exists, a small "Reaching the bridge..." plaque is shown.
