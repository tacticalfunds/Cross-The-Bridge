--!strict
-- SCREEN 1 - Runner HUD (Runner and solo Practice).
-- Layout (gameplay view kept clear; nothing in the middle third):
--   top-centre : shared TopBar (phase, timer, bridge integrity)
--   top-left   : role badge + objective card
--   under bar  : warning strip (INCOMING shell / bridge critical / not started)
--   bottom-right (thumb zone): Repair / Sprint / Smoke buttons; keys R / F / G
--   centre card: only for terminal states (Crossed!).
-- States: locked (Preparation), ready, active (sprint drain), used, cooldown,
--         escaped (crossed card), loading handled by the controller.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local RunnerHUD = {}

local ABILITIES = {
	{ key = "Repairs", action = "Repair", title = "Repair", keycap = "R", hint = "Fix the nearest plank (24 studs)" },
	{ key = "Sprints", action = "Sprint", title = "Sprint", keycap = "F", hint = "4s burst of speed" },
	{ key = "Smokes", action = "Smoke", title = "Smoke", keycap = "G", hint = "8s cover from auto-aim" },
}
RunnerHUD.Abilities = ABILITIES

function RunnerHUD.new(parent: Instance, ctx: any)
	local root = Components.make("Frame", { Name = "RunnerHUD", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = parent })

	-- Objective card (top-left)
	local card = Components.panel({
		Name = "Objective",
		Parent = root,
		Position = UDim2.fromOffset(S.Margin, S.Margin),
		Size = UDim2.fromOffset(270, 112),
		Accent = C.Runner,
		Studs = 3,
	})
	Components.list(card.body, Enum.FillDirection.Vertical, 4)
	local badge = Components.roleBadge({ Parent = card.body, LayoutOrder = 1 })
	local objective = Components.label({
		Text = "Cross to the fortress",
		Font = Theme.Font.BodyBold,
		TextSize = S.Text,
		Wrapped = true,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 2,
		Parent = card.body,
	})

	local warning = Components.warning(root)

	-- Ability tray (bottom-right, above the jump button area on touch)
	local tray = Components.make("Frame", {
		Name = "Abilities",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -S.Margin, 1, -S.Margin),
		Size = UDim2.fromOffset(3 * (S.AbilityButton + 24) + 2 * 10, S.AbilityButton + 22),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Components.list(tray, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right)
	local buttons = {}
	for i, a in ipairs(ABILITIES) do
		local b = Components.abilityButton({ Name = a.action, Title = a.title, Key = a.keycap, Accent = C.Runner, LayoutOrder = i, Parent = tray })
		b.button.Activated:Connect(function()
			ctx.useAbility(a.action)
		end)
		buttons[a.key] = b
	end

	-- Crossed! card (centre, only for the escaped state)
	local crossed = Components.panel({
		Name = "Crossed",
		Parent = root,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.36),
		Size = UDim2.fromOffset(340, 110),
		Accent = C.Runner,
		Studs = 5,
	})
	crossed.root.Visible = false
	Components.list(crossed.body, Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center)
	Components.label({ Text = "YOU CROSSED!", Font = Theme.Font.Heading, TextSize = 30, Color = C.Runner, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 1, Parent = crossed.body })
	local crossedSub = Components.label({ Text = "", TextSize = S.Text, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 2, Parent = crossed.body })

	local function nearestIncoming(): number?
		local char = Players.LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local folder = Workspace:FindFirstChild("BridgeRuntime")
		if not hrp or not folder then
			return nil
		end
		local best: number? = nil
		local now = Workspace:GetServerTimeNow()
		for _, m in ipairs(folder:GetChildren()) do
			if m.Name == "ShellTelegraph" and m:IsA("BasePart") then
				local radius = m.Size.Y / 2 + 4
				local d = Vector3.new(m.Position.X - hrp.Position.X, 0, m.Position.Z - hrp.Position.Z).Magnitude
				if d <= radius then
					local landsAt = m:GetAttribute("LandsAt")
					local left = if type(landsAt) == "number" then math.max(0, landsAt - now) else 0
					best = if best then math.min(best, left) else left
				end
			end
		end
		return best
	end

	return {
		root = root,
		setTouch = function(isTouch: boolean)
			for _, b in pairs(buttons) do
				b.setTouch(isTouch)
			end
		end,
		update = function(s: any)
			badge.set(s.role)
			if s.escaped then
				objective.Text = "Safe in the fortress. Cheer the others on!"
			elseif s.phase == "Preparation" then
				objective.Text = "Get ready - pick a route: main, lower walkway or the shortcut."
			elseif s.role == "Practice" then
				objective.Text = "Practice: cross while all three cannons fire."
			else
				objective.Text = "Cross the bridge to the fortress."
			end

			for _, a in ipairs(ABILITIES) do
				local count = s[string.lower(a.key)] or 0
				local activeUntil = if a.key == "Sprints" then s.sprintUntil else nil
				local state = Format.abilityState(count, s.phase, s.role, s.escaped, s.eliminated, activeUntil, s.cooldownUntil, s.now)
				local progress = nil
				if state == "active" and activeUntil then
					progress = (activeUntil - s.now) / 4
				end
				buttons[a.key].setState(state, count, progress)
			end

			crossed.root.Visible = s.escaped
			crossedSub.Text = ("Crossings: %d"):format(s.crossings)

			local incoming = if s.phase == "Battle" and not s.escaped then nearestIncoming() else nil
			if incoming then
				warning.show(("INCOMING - MOVE!  %.1fs"):format(incoming), "danger")
			elseif type(s.concussedUntil) == "number" and s.now < s.concussedUntil then
				warning.show("DAZED - KEEP MOVING", "warn")
			elseif s.phase == "Battle" and Format.integrityLevel(s.integrity) == "critical" and not s.escaped then
				warning.show("BRIDGE CRITICAL - REPAIR OR RUN", "warn")
			else
				warning.hide()
			end
		end,
	}
end

return RunnerHUD
