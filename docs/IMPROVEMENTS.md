# Ranked gameplay and map improvements

Legend: **[code: done]** is in this branch. **[code: next]** is code-only work that hasn't been written yet.
**[Studio]** needs geometry or asset work in Place1.

1. **Fair automatic targeting.** [code: done]
   Targeting is weighted and random over surviving sections. It adds runner pressure,
   route balance, a mild damaged-section bias, a recent-target penalty, no two shells on one section,
   and a penalty for stacking near shells already in flight.
   Segment01-02 and the last main segment are never auto-targeted, so the spawn and the landing are always reachable.
   Smoke hides runners from the pressure weighting and doubles scatter.
2. **Attack telegraphs.** [code: done] Every shell shows an amber landing ring for its whole flight (at least 1.4 s).
   The runner HUD shows "INCOMING - MOVE! 1.2s" when you stand inside one.
   [Studio] Add a muzzle smoke puff and a short fuse-hiss Sound on each `Barrel`, and point each barrel at its AimPosition.
3. **Meaningful cover.** [code: done] Runner damage casts a ray from the blast to the runner.
   Solid, non-decorative geometry (for example the RuinedTollhouse walls) cuts damage to 35%.
   Studs and see-through parts are ignored, so a raised stud is never "cover".
   [Studio] Give the tollhouse 2-3 clearly solid half-walls facing each cannon. Mark them with a `Cover=true` attribute for future tuning.
4. **Three-route balance.** [code: done] Route balance weighting spreads shots between Main, Lower and Shortcut.
   [Studio] Keep the shortcut the fastest route but with the least repair coverage. Give the lower walkway 2 exits up to the main deck.
   Make sure each route takes about 25-40 s at WalkSpeed 16.
5. **Map readability.** [Studio] Colour-code the route signs to match the UI (green main, cyan lower, amber shortcut).
   Add torch pairs at route forks, and a single brighter lantern at the finish gate. Keep the studded style and use lighting, not new geometry.
6. **Difficulty progression.** [code: done] Scatter tightens from 7 to 3 studs across the battle.
   `FireIntervalLate` can speed fire up late in the round. The default stays at 3 s, as requested.
   [code: next] A per-server streak multiplier: rounds that end AllEscaped tighten scatter on the next round.
7. **Performance with many raised studs.** Keep the detail and reduce what the engine touches:
   * Studs stay welded to their host, with `CanCollide=false`. Also set **`CanQuery=false` and `CanTouch=false`** on every `DecorativeStud` part [Studio, one-time command-bar pass].
     This removes them from raycasts and touch events. The server's cover raycast already skips studs.
   * Keep each bridge section as one assembly (welds to one root) so physics sees 62 sections, not thousands of parts.
     The tested assembly cap of 180 for debris stays.
   * Enable **StreamingEnabled** with Model `ModelStreamingMode=Atomic` for each bridge section and `Persistent` for cannons.
     Make the gallery and fortress decoration `Default` streamable.
   * Distant detail: use `RenderFidelity=Performance` on far canyon-wall MeshParts, and set `LevelOfDetail=StreamingMesh` on large decoration Models.
     Keep full detail on the bridge and the camps.
   * Runtime parts the server creates (shells, rings, smoke) are anchored and have collide, query and touch all off.
     One Heartbeat steps every shell, and no thread is spawned per shell.
8. **Replayability.** [code: next] Daily route modifiers (for example "lower walkway flooded", "shortcut planks doubled"),
   with modifier flags read by Targeting and World. Add personal-best crossing time on the results card.
   [Studio] Add 2 alternative cannon positions and swap them each round.
9. **Spectator engagement.** [code: done] Spectators can cycle between runners and are kept off the bridge.
   [code: next] Gallery "cheer" emotes that give a visible lantern flare.
