--[[
Bridge Siege - one-paste Studio setup (run in the Studio COMMAND BAR, Edit mode).
Save a backup copy of the place first. Everything here can be undone with Ctrl+Z (one waypoint).
It is safe to run more than once.

What it does:
  1. Disables the legacy ServerScriptService.BridgeGame and StarterGui.BridgeHUD.BridgeClient
     (it does not delete them).
  2. Reports whether ServerScriptService.BridgePhysics is a ModuleScript that
     returns the contract BridgeServer needs (Init/Blast/Reset/GetStatus/RepairNearest).
  3. Sets CanQuery=false and CanTouch=false on every DecorativeStud part (performance;
     studs stay welded, non-colliding, and look the same).
  4. Marks RuinedTollhouse parts with Cover=true (documentation attribute only).
  5. Optional (ENABLE_STREAMING): turns on StreamingEnabled, keeps the bridge,
     cannons, finish and spawn Persistent, and makes the other big map groups Atomic.
  6. Checks that the code from the repo (Rojo or pasted) is in place.
Output goes to the Output window.
]]

local ENABLE_STREAMING = false -- set true only after a normal playtest passes

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local SSS = game:GetService("ServerScriptService")
local RS = game:GetService("ReplicatedStorage")
local SG = game:GetService("StarterGui")
local SP = game:GetService("StarterPlayer")

local log = {}
local function say(s) table.insert(log, s) print("[BridgeSetup] " .. s) end

local recording = ChangeHistoryService:TryBeginRecording("BridgeSiegeSetup")

-- 1. legacy scripts
local legacy = SSS:FindFirstChild("BridgeGame")
if legacy and legacy:IsA("BaseScript") then
	legacy.Enabled = false
	say("Disabled ServerScriptService.BridgeGame")
else
	say("BridgeGame not found (ok if already removed)")
end
local hud = SG:FindFirstChild("BridgeHUD")
local oldClient = hud and hud:FindFirstChild("BridgeClient")
if oldClient and oldClient:IsA("BaseScript") then
	oldClient.Enabled = false
	say("Disabled StarterGui.BridgeHUD.BridgeClient")
end
if hud and hud:IsA("ScreenGui") then
	hud.Enabled = false
	say("Disabled StarterGui.BridgeHUD ScreenGui (new UI replaces it)")
end

-- 2. physics contract
local phys = SSS:FindFirstChild("BridgePhysics")
if not phys then
	say("!! BridgePhysics NOT FOUND - BridgeServer will run DEGRADED (no destruction)")
elseif not phys:IsA("ModuleScript") then
	say("!! BridgePhysics is a " .. phys.ClassName .. ". Convert it to a ModuleScript that returns "
		.. "{Init=..., Blast=..., Reset=..., GetStatus=..., RepairNearest=...} (docs/INTEGRATION.md step 1)")
else
	local ok, mod = pcall(require, phys)
	if not ok then
		say("!! require(BridgePhysics) errored: " .. tostring(mod))
	else
		local missing = {}
		for _, k in ipairs({ "Init", "Blast", "Reset", "GetStatus", "RepairNearest" }) do
			if type(mod) ~= "table" or type(mod[k]) ~= "function" then
				table.insert(missing, k)
			end
		end
		say(#missing == 0 and "BridgePhysics contract OK" or ("!! BridgePhysics missing: " .. table.concat(missing, ", ")))
	end
end

-- 3. stud performance pass + 4. cover tags
local map = workspace:FindFirstChild("StudBridgeMap")
if not map then
	say("!! Workspace.StudBridgeMap not found")
else
	local studs, cover = 0, 0
	for _, d in ipairs(map:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute("DecorativeStud") == true then
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				studs += 1
			end
			if d:FindFirstAncestor("RuinedTollhouse") and d.CanCollide and d.Transparency < 0.5
				and d:GetAttribute("DecorativeStud") ~= true then
				d:SetAttribute("Cover", true)
				cover += 1
			end
		end
	end
	say(("Stud pass: %d DecorativeStud parts set CanQuery/CanTouch=false"):format(studs))
	say(("Cover: tagged %d RuinedTollhouse parts Cover=true"):format(cover))

	-- 5. streaming (opt-in)
	if ENABLE_STREAMING then
		workspace.StreamingEnabled = true
		for _, name in ipairs({ "Bridge", "Cannons", "Finish", "SpawnLocation" }) do
			local m = map:FindFirstChild(name)
			if m and m:IsA("Model") then
				m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			end
		end
		for _, name in ipairs({ "ForestOutposts", "UpgradeDetails" }) do
			local m = map:FindFirstChild(name)
			if m and m:IsA("Model") then
				m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			end
		end
		say("StreamingEnabled on; Bridge/Cannons/Finish Persistent, outposts/details Atomic")
	else
		say("Streaming left unchanged (set ENABLE_STREAMING=true to apply)")
	end

	-- sanity report
	local bridge = map:FindFirstChild("Bridge")
	local segs = 0
	if bridge then
		for _, c in ipairs(bridge:GetChildren()) do
			if c:IsA("Model") and c:GetAttribute("BridgeSegment") == true then segs += 1 end
		end
	end
	say(("Bridge segments: %d (expected 62)"):format(segs))
	local cannons = map:FindFirstChild("Cannons")
	for i = 1, 3 do
		local c = cannons and cannons:FindFirstChild("Cannon" .. i)
		say(("Cannon%d: %s%s"):format(i, c and "ok" or "MISSING", c and not c:FindFirstChild("Barrel") and " (no Barrel)" or ""))
	end
end

-- 6. repo code present?
local function has(parent, name) return parent:FindFirstChild(name) ~= nil end
say("BridgeCore in ReplicatedStorage: " .. tostring(has(RS, "BridgeCore")))
say("BridgeUI in ReplicatedStorage: " .. tostring(has(RS, "BridgeUI")))
say("BridgeServer in ServerScriptService: " .. tostring(has(SSS, "BridgeServer")))
say("BridgeUIClient in StarterPlayerScripts: " .. tostring(has(SP:WaitForChild("StarterPlayerScripts"), "BridgeUIClient")))

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
print("[BridgeSetup] done - " .. #log .. " checks. Next: Play (solo) and run require(game.ServerStorage.BridgeTests.StudioRunner)()")
