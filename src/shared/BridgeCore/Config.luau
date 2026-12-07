--!strict
-- Cross-The-Bridge / Bridge Siege tunables.
-- Pure data: no Roblox globals, so the CLI test runner can load it.
-- Any top-level number/boolean/string key can be overridden at runtime by an
-- attribute of the same name on ServerScriptService.BridgeSettings
-- (see server/ConfigLoader.luau). Nested tables are overridden with
-- "Table_Key" attribute names, e.g. "Abilities_Repairs".

local Config = {
	-- World names (Workspace.StudBridgeMap layout already in Place1)
	MapName = "StudBridgeMap",
	PhysicsModuleName = "BridgePhysics", -- ServerScriptService ModuleScript
	SettingsName = "BridgeSettings", -- ServerScriptService Configuration
	RemoteName = "BridgeAction", -- ReplicatedStorage RemoteEvent

	-- Round timing (seconds)
	IntermissionTime = 8,
	PreparationTime = 12,
	BattleTime = 120,

	-- Roles
	PlayersPerAttacker = 3, -- 2 players -> 1 attacker, 6 -> 2, 9+ -> 3
	MaxAttackers = 3,
	PracticeRespawnOnFall = true, -- solo practice: falls respawn you at the camp

	-- Runner inventory, reset every round
	Abilities = {
		Repairs = 1,
		Sprints = 1,
		Smokes = 1,
	},
	RepairRange = 24,
	RunnerWalkSpeed = 16,
	SprintWalkSpeed = 25,
	SprintDuration = 4,
	SmokeDuration = 8,
	SmokeRadius = 14,
	AbilityCooldown = 0.75, -- min gap between any two ability requests

	-- Cannons (automatic by default, also in solo practice)
	AutoFire = true,
	FireInterval = 3,
	FireIntervalLate = 3, -- set lower (e.g. 2.4) to ramp pace over the battle
	FirstShotDelay = 1.5, -- after Battle starts
	CannonStagger = 1.0, -- extra first-shot delay per cannon index
	Shells = 16,
	RestockTime = 8,
	MaxCannonRange = 420,
	AimHoldTime = 1.25, -- a mounted attacker's aim stays authoritative this long
	AimBoundsPadding = 30, -- aim must be within bridge bounds + this
	LegacyFireCountsAsAim = true, -- "Fire" never adds extra shots

	-- Shells
	ShellSpeed = 110, -- studs/s used for flight time
	MinFlightTime = 1.4, -- doubles as the landing telegraph duration
	MaxFlightTime = 2.6,
	ArcHeight = 38,
	ScatterStart = 7, -- auto-aim scatter radius at battle start
	ScatterEnd = 3, -- ... and at battle end (difficulty progression)
	MountedScatter = 2.5,
	SmokeScatterMultiplier = 2,

	-- Bridge damage handed to BridgePhysics.Blast. Strength nil = physics default (75).
	BlastRadius = 16,
	BlastStrength = nil :: number?,

	-- Runner damage (server-authoritative distance + cover check)
	RunnerDamageRadius = 12,
	RunnerMaxDamage = 55,
	RunnerMinDamage = 10,
	CoverDamageMultiplier = 0.35,
	KnockbackSpeed = 55, -- concussive push (client-applied)
	KnockbackLift = 0.5, -- upward share of the push
	ConcussionRadius = 14, -- runners this close are dazed
	ConcussedWalkSpeed = 9,
	ConcussionDuration = 0.9,
	-- Visible per-hit damage layered on BridgePhysics (dents + blast holes)
	DentRadius = 9,
	DentDepth = 1.2,
	DentMaxTilt = 14,
	DentMaxTotal = 2.5,
	HoleRadius = 6,
	HolesPerHit = 2,
	MaxHolesPerSection = 4,
	HoleHealthFraction = 0.65, -- same threshold as physics rail snaps
	HoleDebrisCap = 30, -- max knocked-out planks flying at once
	HoleDebrisLifetime = 8,
	HoleDebrisSpeed = 45,
	-- Impact boom for the client effect. Built-in placeholder; paste a FREE
	-- Creator Store explosion sound id here (or as a BridgeSettings attribute).
	ImpactSoundId = "rbxasset://sounds/collide.wav",
	TinnitusSoundId = "", -- optional FREE high ear-ringing tone; empty = no ringing

	-- Targeting weights
	Targeting = {
		RunnerPressure = 3.0, -- favour sections near (unsmoked) runners
		PressureRadius = 40,
		RouteBalance = 1.5, -- spread shots across Main/Lower/Shortcut
		DamagedBias = 0.6, -- mild preference for already damaged sections
		RecentPenalty = 2.5, -- avoid re-hitting a section hit recently
		RecentWindow = 9,
		ClaimRadius = 14, -- avoid stacking two in-flight shells
		ClaimPenalty = 2.0,
		SafeStartSections = 2, -- Segment01..02 never auto-targeted
		SafeEndSections = 1, -- last main section stays as a landing
		MinWeight = 0.05,
	},

	-- Elimination / finish
	RiverMargin = 2, -- below river top + margin = eliminated
	KillY = -200,
	FinishPadding = 2,

	-- Network validation
	MaxCoordinate = 100000,
	MaxActionNameLength = 24,
	RateLimits = {
		Aim = { capacity = 10, perSecond = 8 },
		Fire = { capacity = 4, perSecond = 2 },
		Default = { capacity = 3, perSecond = 1 },
	},

	MonitorInterval = 0.1,
	SpectatorBridgePadding = 6, -- spectators entering bridge bounds are returned
}

return Config
