--!strict
-- Shared contracts. Pure, no Roblox globals.

export type Phase = "Intermission" | "Preparation" | "Battle"
export type Role = "Runner" | "Attacker" | "Spectator" | "Practice"
export type Route = "Main" | "Lower" | "Shortcut"
export type Vec = { X: number, Y: number, Z: number } -- Vector3 satisfies this

export type RepairResult = {
	success: boolean,
	reason: string?,
	segmentName: string?,
	healthPercent: number?,
}

-- Contract of ServerScriptService.BridgePhysics (ModuleScript). Preserve it.
export type BridgePhysics = {
	Init: (bridge: any) -> (),
	Blast: (position: any, radius: number, strength: number?) -> (),
	Reset: () -> (),
	GetStatus: () -> any,
	RepairNearest: (position: any, maxDistance: number) -> RepairResult,
}

export type Candidate = {
	name: string,
	aim: Vec,
	route: Route,
	index: number,
	healthPct: number, -- 0..1
	destroyed: boolean,
	pending: boolean,
	safe: boolean,
}

local Types = {
	Phases = { "Intermission", "Preparation", "Battle" },
	Roles = { "Runner", "Attacker", "Spectator", "Practice" },
	-- Client -> server: BridgeAction:FireServer(action, payload)
	Actions = {
		Aim = "Aim", -- payload Vector3
		Fire = "Fire", -- legacy, payload Vector3; treated as Aim
		Leave = "Leave",
		Repair = "Repair",
		Sprint = "Sprint",
		Smoke = "Smoke",
		PracticeRunner = "PracticeRunner",
	},
	-- Server -> client: BridgeAction:FireClient(player, event, value)
	ClientEvents = {
		Notice = "Notice", -- string
		Mounted = "Mounted", -- cannon index, or nil when dismounted
		Impact = "Impact", -- (position: Vector3, radius: number) cosmetic blast effect
		Knockback = "Knockback", -- Vector3 velocity the owning client adds to its root part
	},
}

return Types
