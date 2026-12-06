--!strict
-- SCREEN 2 - Cannon operator HUD (mounted Attacker).
-- The cannon ALWAYS fires on its own; the operator only steers. There is no
-- fire button. Layout:
--   top-centre : shared TopBar
--   top-left   : amber "CANNON n - AUTO-FIRING" plaque with pulsing lamp,
--                16-shell ammo rack, next-shot / restock bar, aim mode line
--   bottom-right: LEAVE CANNON (also Backspace / gamepad B)
--   world      : client-only cyan landing ring under the cursor/touch point
-- Aim input: mouse cursor over the bridge (desktop), last touch/drag point
-- (touch, ignoring touches on GUI), right thumbstick nudges (gamepad).
-- Aim is sent through BridgeAction "Aim" at most every 0.15 s and kept alive
-- every 0.6 s while held still. Not aiming at the bridge = auto-targeting.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local CannonHUD = {}

local SEND_INTERVAL = 0.15
local KEEP_ALIVE = 0.6
local MIN_MOVE = 1

function CannonHUD.new(parent: Instance, ctx: any)
	local root = Components.make("Frame", { Name = "CannonHUD", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = parent })

	local plaque = Components.panel({
		Name = "CannonPlaque",
		Parent = root,
		Position = UDim2.fromOffset(S.Margin, S.Margin),
		Size = UDim2.fromOffset(300, 150),
		Accent = C.Attacker,
		Studs = 4,
	})
	Components.list(plaque.body, Enum.FillDirection.Vertical, 6)
	local header = Components.make("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, LayoutOrder = 1, Parent = plaque.body })
	local lamp = Components.make("Frame", {
		Name = "AutoLamp",
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		BackgroundColor3 = C.Attacker,
		Parent = header,
	}, { Components.corner(7), Components.stroke(C.AttackerDark, 2) })
	local title = Components.label({
		Text = "CANNON",
		Font = Theme.Font.Heading,
		TextSize = S.TextLarge,
		Color = C.Attacker,
		Position = UDim2.fromOffset(22, 0),
		Size = UDim2.new(1, -22, 1, 0),
		Parent = header,
	})
	local rack = Components.ammoRack({ Max = 16, LayoutOrder = 2, Parent = plaque.body })
	local bar = Components.progress({ Name = "ShotTimer", LayoutOrder = 3, Color = C.Attacker, Parent = plaque.body })
	local status = Components.label({ Text = "", TextSize = S.TextSmall, Color = C.TextDim, LayoutOrder = 4, Parent = plaque.body })
	local aimLine = Components.label({ Text = "", TextSize = S.TextSmall, Color = C.Cyan, Wrapped = true, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 5, Parent = plaque.body })

	local leave = Components.button({
		Name = "Leave",
		Text = "LEAVE CANNON",
		Accent = C.Attacker,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -S.Margin, 1, -S.Margin),
		Size = UDim2.fromOffset(190, S.TouchMin),
		Parent = root,
	})
	leave.button.Activated:Connect(function()
		ctx.send("Leave")
	end)

	-- Screen reticle (desktop) that follows the cursor; hidden on touch.
	local reticle = Components.make("Frame", {
		Name = "Reticle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	}, { Components.corner(14), Components.stroke(C.Cyan, 2) })

	-- Client-only world landing marker (never replicated).
	local marker = Instance.new("Part")
	marker.Name = "LocalAimMarker"
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = Vector3.new(0.2, 8, 8)
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Material = Enum.Material.Neon
	marker.Color = C.Cyan
	marker.Transparency = 0.4

	local pulse = TweenService:Create(lamp, Theme.Motion.Pulse, { BackgroundTransparency = 0.7 })
	local active = false
	local lastSentAt, lastSentPos = -math.huge, nil :: Vector3?
	local touchPoint: Vector2? = nil
	local aimPoint: Vector3? = nil
	local isTouch = false

	UserInputService.TouchStarted:Connect(function(input, processed)
		if active and not processed then
			touchPoint = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.TouchMoved:Connect(function(input, processed)
		if active and not processed then
			touchPoint = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	local function raycastBridge(screen: Vector2): Vector3?
		local camera = Workspace.CurrentCamera
		local bridge = ctx.state.bridge
		if not camera or not bridge then
			return nil
		end
		local ray = camera:ViewportPointToRay(screen.X, screen.Y)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { bridge }
		local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1500, params)
		return hit and hit.Position
	end

	local api = {}
	api.root = root
	function api.setTouch(t: boolean)
		isTouch = t
	end
	function api.setActive(on: boolean)
		if on == active then
			return
		end
		active = on
		root.Visible = on
		if on then
			pulse:Play()
			marker.Parent = Workspace.CurrentCamera
		else
			pulse:Cancel()
			marker.Parent = nil
			reticle.Visible = false
			touchPoint = nil
			aimPoint = nil
			UserInputService.MouseIconEnabled = true
		end
	end

	function api.update(s: any)
		title.Text = ("CANNON %d - AUTO-FIRING"):format(s.cannon or 0)
		local view = Format.ammoView(s.ammo, s.maxAmmo, s.reloadUntil, s.nextShotAt, s.fireInterval, s.phase, s.now, s.restockTime)
		rack.set(s.ammo or 0, view.status == "reloading")
		bar.set(view.fraction, if view.status == "reloading" then C.Cyan else C.Attacker)
		status.Text = view.label
		lamp.BackgroundColor3 = if view.status == "firing" then C.Attacker elseif view.status == "reloading" then C.Cyan else C.Disabled

		-- Aim
		local screen: Vector2? = nil
		if isTouch then
			screen = touchPoint
		else
			screen = UserInputService:GetMouseLocation()
		end
		aimPoint = if screen then raycastBridge(screen) else nil
		if not isTouch and screen then
			reticle.Visible = true
			local inset = GuiService:GetGuiInset() -- GetMouseLocation includes the top inset
			reticle.Position = UDim2.fromOffset(screen.X - inset.X, screen.Y - inset.Y)
		else
			reticle.Visible = false
		end
		if aimPoint then
			marker.CFrame = CFrame.new(aimPoint + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
			marker.Transparency = 0.4
			aimLine.Text = if isTouch then "Steering - tap or drag on the bridge" else "Steering - shells follow your cursor"
			aimLine.TextColor3 = C.Cyan
			if s.phase == "Battle" and Format.shouldSendAim(lastSentAt, s.now, SEND_INTERVAL, KEEP_ALIVE, lastSentPos, aimPoint, MIN_MOVE) then
				lastSentAt, lastSentPos = s.now, aimPoint
				ctx.send("Aim", aimPoint)
			end
		else
			marker.Transparency = 1
			aimLine.Text = if isTouch
				then "Auto-targeting - tap the bridge to steer"
				else "Auto-targeting - point at the bridge to steer"
			aimLine.TextColor3 = C.TextDim
		end
	end

	return api
end

return CannonHUD
