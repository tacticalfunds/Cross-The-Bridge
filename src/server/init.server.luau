--!strict
-- BridgeServer bootstrap (replaces the old ServerScriptService.BridgeGame script).
-- Disable BridgeGame before enabling this - see docs/INTEGRATION.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Core = ReplicatedStorage:WaitForChild("BridgeCore")
local RoundMachine = require(Core:WaitForChild("RoundMachine"))
local Session = require(Core:WaitForChild("Session"))
local Scheduler = require(Core:WaitForChild("Scheduler"))

local ConfigLoader = require(script:WaitForChild("ConfigLoader"))
local World = require(script:WaitForChild("World"))
local PhysicsAdapter = require(script:WaitForChild("PhysicsAdapter"))
local Services = script:WaitForChild("Services")

local legacy = script.Parent:FindFirstChild("BridgeGame")
if legacy and legacy:IsA("Script") and legacy.Enabled then
	warn("[BridgeServer] ServerScriptService.BridgeGame is still enabled - both would run rounds. BridgeServer will not start.")
	return
end

local config = ConfigLoader.load()
local world = World.load(config)

local ctx: any = {
	config = config,
	world = world,
	now = function()
		return Workspace:GetServerTimeNow()
	end,
	machine = RoundMachine.new(config),
	session = Session.new(config),
	scheduler = Scheduler.new(),
	services = {},
}
ctx.physics = PhysicsAdapter.new(config, world.bridge)
ctx.remote = require(Services:WaitForChild("Remote")).new(ctx)

-- Order matters only for construction-time lookups.
ctx.services.Projectiles = require(Services:WaitForChild("Projectiles")).new(ctx)
ctx.services.Abilities = require(Services:WaitForChild("Abilities")).new(ctx)
ctx.services.BridgeDamage = require(Services:WaitForChild("BridgeDamage")).new(ctx)
ctx.services.PlayerRoster = require(Services:WaitForChild("PlayerRoster")).new(ctx)
ctx.services.Players = ctx.services.PlayerRoster -- alias used by Cannons/Abilities
ctx.services.Cannons = require(Services:WaitForChild("Cannons")).new(ctx)
ctx.services.Rounds = require(Services:WaitForChild("Rounds")).new(ctx)

local s = ctx.services
local remote = ctx.remote
remote:on("Aim", function(p, target)
	s.Cannons:handleAim(p, target)
end)
remote:on("Fire", function(p, target)
	-- Legacy: cannons fire automatically, so Fire only steers.
	if config.LegacyFireCountsAsAim then
		s.Cannons:handleAim(p, target)
	end
end)
remote:on("Leave", function(p)
	s.PlayerRoster:leaveCannon(p)
end)
remote:on("Repair", function(p)
	s.Abilities:repair(p)
end)
remote:on("Sprint", function(p)
	s.Abilities:sprint(p)
end)
remote:on("Smoke", function(p)
	s.Abilities:smoke(p)
end)
remote:on("PracticeRunner", function(p)
	s.PlayerRoster:practiceRunner(p)
end)

s.Rounds:hookResetButton()
s.PlayerRoster:start()
s.Rounds:_publish(true)

local function guarded(name: string, fn: (...any) -> (), ...: any)
	local ok, err = pcall(fn, ...)
	if not ok then
		warn(("[BridgeServer] %s step failed: %s"):format(name, tostring(err)))
	end
end

RunService.Heartbeat:Connect(function(dt)
	local now = ctx.now()
	guarded("Rounds", s.Rounds.step, s.Rounds, dt, now)
	guarded("Cannons", s.Cannons.step, s.Cannons, now)
	guarded("Projectiles", s.Projectiles.step, s.Projectiles, now)
	guarded("Abilities", s.Abilities.step, s.Abilities, now)
	guarded("PlayerRoster", s.PlayerRoster.step, s.PlayerRoster, now)
end)

print(("[BridgeServer] ready: %d segments, %d cannons, physics %s"):format(
	#world.segments,
	#world.cannons,
	if ctx.physics.degraded then "DEGRADED" else "BridgePhysics"
))
