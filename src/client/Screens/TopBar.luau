--!strict
-- Shared top-centre strip: phase + timer plaque and bridge integrity meter.
-- Small and high on screen so the bridge stays visible.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local TopBar = {}

function TopBar.new(parent: Instance)
	local panel = Components.panel({
		Name = "TopBar",
		Parent = parent,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(300, 82),
		Studs = 4,
		Padding = 6,
	})
	Components.list(panel.body, Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center)
	local row = Components.make("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = 1, Parent = panel.body })
	local phase = Components.label({ Text = "", TextSize = S.Text, Color = C.TextDim, Size = UDim2.new(0.55, 0, 1, 0), Parent = row })
	local clock = Components.label({
		Text = "--:--",
		Font = Theme.Font.Heading,
		TextSize = 28,
		XAlign = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.45, 0, 1, 0),
		Parent = row,
	})
	local meterRow = Components.make("Frame", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, LayoutOrder = 2, Parent = panel.body })
	local meter = Components.meter({ Size = UDim2.new(1, -54, 1, 0), Parent = meterRow })
	local pct = Components.label({
		Text = "--",
		Font = Theme.Font.Mono,
		TextSize = S.TextSmall,
		XAlign = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 48, 1, 0),
		Parent = meterRow,
	})
	return {
		root = panel.root,
		update = function(s: any)
			phase.Text = string.upper(Format.phaseLabel(s.phase, s.waiting))
			phase.TextColor3 = if s.phase == "Battle" then C.Attacker else C.TextDim
			clock.Text = if s.waiting then "--:--" else Format.clock(s.timeLeft)
			clock.TextColor3 = if s.phase == "Battle" and (s.timeLeft or 99) <= 10 then C.Danger else C.Text
			local level = Format.integrityLevel(s.integrity)
			meter.set(s.integrity, level)
			pct.Text = if type(s.integrity) == "number" then ("%d%%"):format(math.floor(s.integrity + 0.5)) else "--"
		end,
	}
end

return TopBar
