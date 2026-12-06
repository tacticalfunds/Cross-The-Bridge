--!strict
-- Collects everything the HUD needs from the backend contract into one
-- snapshot each frame. Read-only: the only writes are BridgeAction requests.
--   Map (Workspace.StudBridgeMap) attrs: Phase, TimeLeft, Round, Waiting,
--     LastEndReason, LastEscaped, LastRunners
--   Bridge attr: HealthPercent (0..100, set by BridgePhysics)
--   Player attrs: Role, Cannon, Repairs, Sprints, Smokes, Escaped, Eliminated, SprintUntil
--   Cannon attrs: Ammo, MaxAmmo, ReloadUntil, NextShotAt, ShotsFired, AutoTarget, Occupant

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudState = {}
HudState.__index = HudState

function HudState.new()
	local self = setmetatable({}, HudState)
	self.player = Players.LocalPlayer
	self.map = nil :: Instance?
	self.bridge = nil :: Instance?
	self.remote = nil :: RemoteEvent?
	self.mounted = nil :: number?
	self.resultsDismissed = false
	self.lastRound = -1
	self.cooldownUntil = 0
	task.spawn(function()
		self.map = Workspace:WaitForChild("StudBridgeMap", 60)
		self.bridge = self.map and self.map:WaitForChild("Bridge", 30)
	end)
	task.spawn(function()
		self.remote = ReplicatedStorage:WaitForChild("BridgeAction", 60) :: RemoteEvent
	end)
	return self
end

function HudState:send(action: string, payload: any?)
	if self.remote then
		self.remote:FireServer(action, payload)
	end
end

function HudState:cannonModel(index: number?): Instance?
	if not index or not self.map then
		return nil
	end
	local cannons = self.map:FindFirstChild("Cannons")
	return cannons and cannons:FindFirstChild("Cannon" .. index)
end

function HudState:snapshot(): any
	local map, p = self.map, self.player
	local phase = map and map:GetAttribute("Phase")
	local round = (map and map:GetAttribute("Round")) or 0
	if round ~= self.lastRound then
		self.lastRound = round
		self.resultsDismissed = false
	end
	local cannonIndex = p:GetAttribute("Cannon")
	if type(cannonIndex) ~= "number" then
		cannonIndex = self.mounted
	end
	local cannon = self:cannonModel(cannonIndex)
	local stats = p:FindFirstChild("leaderstats")
	local crossings = stats and stats:FindFirstChild("Crossings")
	return {
		now = Workspace:GetServerTimeNow(),
		phase = phase,
		timeLeft = map and map:GetAttribute("TimeLeft"),
		round = round,
		waiting = map and map:GetAttribute("Waiting") == true or false,
		lastEndReason = map and map:GetAttribute("LastEndReason"),
		lastEscaped = map and map:GetAttribute("LastEscaped") or 0,
		lastRunners = map and map:GetAttribute("LastRunners") or 0,
		integrity = self.bridge and self.bridge:GetAttribute("HealthPercent"),
		role = p:GetAttribute("Role"),
		cannon = if p:GetAttribute("Role") == "Attacker" then cannonIndex else nil,
		repairs = p:GetAttribute("Repairs") or 0,
		sprints = p:GetAttribute("Sprints") or 0,
		smokes = p:GetAttribute("Smokes") or 0,
		escaped = p:GetAttribute("Escaped") == true,
		eliminated = p:GetAttribute("Eliminated") == true,
		sprintUntil = p:GetAttribute("SprintUntil"),
		concussedUntil = p:GetAttribute("ConcussedUntil"),
		cooldownUntil = self.cooldownUntil,
		resultsDismissed = self.resultsDismissed,
		crossings = if crossings and crossings:IsA("IntValue") then crossings.Value else 0,
		playerCount = #Players:GetPlayers(),
		cannonModel = cannon,
		ammo = cannon and cannon:GetAttribute("Ammo"),
		maxAmmo = cannon and cannon:GetAttribute("MaxAmmo") or 16,
		reloadUntil = cannon and cannon:GetAttribute("ReloadUntil"),
		nextShotAt = cannon and cannon:GetAttribute("NextShotAt"),
		autoTarget = cannon and cannon:GetAttribute("AutoTarget"),
		shotsFired = cannon and cannon:GetAttribute("ShotsFired") or 0,
		fireInterval = cannon and cannon:GetAttribute("FireInterval") or 3,
		restockTime = cannon and cannon:GetAttribute("RestockTime") or 8,
	}
end

return HudState
