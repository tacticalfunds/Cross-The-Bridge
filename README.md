# Cross-The-Bridge / Bridge Siege

Roblox round game: runners cross a destructible, studded wooden bridge over a
river canyon while three cannons bombard it automatically.

* `src/shared/BridgeCore`: pure, testable game logic (rounds, roster, cannons, targeting, validation, rate limiting, scheduler).
* `src/server`: BridgeServer bootstrap and services (Remote, Rounds, PlayerRoster, Cannons, Projectiles, Abilities),
  World adapter and BridgePhysics adapter.
* `src/shared/BridgeUI` and `src/client`: themed HUD (runner, cannon, lobby, results, spectator).
* `tests`: specs plus Studio and CLI runners.
* `docs/INTEGRATION.md`: how to install into Place1. `docs/IMPROVEMENTS.md`: ranked roadmap. `docs/ui/`: UI design and concept previews.
* `CODEX_HANDOFF.md`: status for the next agent.
