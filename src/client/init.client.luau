--!strict
-- BridgeUIClient: Bridge Siege HUD controller (StarterPlayerScripts).
-- Replaces StarterGui.BridgeHUD.BridgeClient - disable that LocalScript.
-- Builds one ScreenGui, picks the screen with Format.screenFor every frame
-- (cheap: attribute reads only), and forwards input to BridgeAction.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Workspace = game:GetService("Workspace")

local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))
local HudState = require(script:WaitForChild("HudState"))
local ImpactFX = require(script:WaitForChild("ImpactFX"))
local Screens = script:WaitForChild("Screens")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "BridgeSiegeUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- keeps clear of notches/topbar
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local scale = Instance.new("UIScale")
scale.Parent = gui

local state = HudState.new()
local ABILITY_COOLDOWN = 0.75

local ctx = {}
ctx.state = state
function ctx.send(action: string, payload: any?)
	state:send(action, payload)
end
function ctx.useAbility(action: string)
	local now = Workspace:GetServerTimeNow()
	if now < state.cooldownUntil then
		return
	end
	state.cooldownUntil = now + ABILITY_COOLDOWN
	state:send(action)
end
function ctx.dismissResults()
	state.resultsDismissed = true
end

local TopBar = require(Screens:WaitForChild("TopBar")).new(gui)
local Runner = require(Screens:WaitForChild("RunnerHUD")).new(gui, ctx)
local Cannon = require(Screens:WaitForChild("CannonHUD")).new(gui, ctx)
local Lobby = require(Screens:WaitForChild("Lobby")).new(gui, ctx)
local Results = require(Screens:WaitForChild("Results")).new(gui, ctx)
local Spectator = require(Screens:WaitForChild("Spectator")).new(gui, ctx)
local toasts = Components.toasts(gui)

-- Loading state
local loading = Components.panel({
	Name = "Loading",
	Parent = gui,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 16),
	Size = UDim2.fromOffset(320, 64),
	Studs = 4,
})
Components.label({
	Text = "Reaching the bridge...",
	Font = Theme.Font.Heading,
	TextSize = Theme.Size.TextLarge,
	XAlign = Enum.TextXAlignment.Center,
	Size = UDim2.fromScale(1, 1),
	Parent = loading.body,
})

-- Input device -> responsive scale + key hints
local function refreshDevice()
	local camera = Workspace.CurrentCamera
	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	if camera then
		local v = camera.ViewportSize
		scale.Scale = Format.uiScale(v.X, v.Y, isTouch)
	end
	Runner.setTouch(isTouch)
	Cannon.setTouch(isTouch)
end
refreshDevice()
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshDevice)
end
UserInputService.LastInputTypeChanged:Connect(refreshDevice)

-- Keyboard / gamepad bindings (no on-screen CAS buttons: we draw our own)
local function bind(name: string, fn: () -> (), ...: any)
	ContextActionService:BindAction(name, function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			fn()
		end
		return Enum.ContextActionResult.Pass
	end, false, ...)
end
bind("BridgeRepair", function()
	ctx.useAbility("Repair")
end, Enum.KeyCode.R, Enum.KeyCode.ButtonX)
bind("BridgeSprint", function()
	ctx.useAbility("Sprint")
end, Enum.KeyCode.F, Enum.KeyCode.ButtonY)
bind("BridgeSmoke", function()
	ctx.useAbility("Smoke")
end, Enum.KeyCode.G, Enum.KeyCode.DPadUp)
bind("BridgeLeaveCannon", function()
	if state.mounted then
		ctx.send("Leave")
	end
end, Enum.KeyCode.Backspace, Enum.KeyCode.ButtonB)

-- Server -> client events
task.spawn(function()
	while not state.remote do
		task.wait(0.2)
	end
	local remote = state.remote :: RemoteEvent
	local fx = ImpactFX.new(remote)
	remote.OnClientEvent:Connect(function(event, value, ...)
		if event == "Notice" and type(value) == "string" then
			local lower = string.lower(value)
			local kind = if string.find(lower, "knocked") or string.find(lower, "swept") or string.find(lower, "river")
				then "danger"
				elseif string.find(lower, "crossed") or string.find(lower, "repaired") then "good"
				else nil
			toasts.push(value, kind)
		elseif event == "Impact" then
			fx:play(value, select(1, ...))
		elseif event == "Knockback" and typeof(value) == "Vector3" and value.Magnitude < 200 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.AssemblyLinearVelocity += value
			end
		elseif event == "Mounted" then
			state.mounted = if type(value) == "number" then value else nil
		end
	end)
end)

-- Personal outcome for the results card, remembered through the round.
local lastOutcome: string? = nil
local lastPhase: string? = nil
local function trackOutcome(s: any)
	if s.phase == "Battle" then
		if s.escaped then
			lastOutcome = "You crossed the bridge!"
		elseif s.eliminated then
			lastOutcome = "You were knocked out this round."
		elseif s.role == "Attacker" then
			lastOutcome = ("You manned cannon %d."):format(s.cannon or 0)
		elseif s.role == "Runner" or s.role == "Practice" then
			lastOutcome = "You were still on the bridge."
		elseif lastOutcome == nil then
			lastOutcome = "You watched from the gallery."
		end
	elseif s.phase == "Preparation" and lastPhase == "Intermission" then
		lastOutcome = nil
	end
	lastPhase = s.phase
end

local accum = 0
RunService.RenderStepped:Connect(function(dt)
	accum += dt
	if accum < 1 / 20 then -- 20 Hz is plenty for HUD text
		return
	end
	accum = 0
	local s = state:snapshot()
	trackOutcome(s)
	local screen = Format.screenFor(s)

	loading.root.Visible = screen == "Loading"
	TopBar.root.Visible = screen == "Runner" or screen == "Cannon" or screen == "Spectator"
	Runner.root.Visible = screen == "Runner"
	Lobby.root.Visible = screen == "Lobby"
	Results.root.Visible = screen == "Results"
	Cannon.setActive(screen == "Cannon")
	Spectator.setActive(screen == "Spectator")

	if TopBar.root.Visible then
		TopBar.update(s)
	end
	if screen == "Runner" then
		Runner.update(s)
	elseif screen == "Cannon" then
		Cannon.update(s)
	elseif screen == "Spectator" then
		Spectator.update(s)
	elseif screen == "Lobby" then
		Lobby.update(s)
	elseif screen == "Results" then
		Results.update(s, lastOutcome)
	end
end)
