--!strict
-- SCREEN 4a - Round results (start of Intermission, dismissable).
-- Headline from LastEndReason, "X of Y runners crossed", your own outcome,
-- crossings total, next-round countdown and a CONTINUE button.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local Results = {}

function Results.new(parent: Instance, ctx: any)
	local card = Components.panel({
		Name = "Results",
		Parent = parent,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(460, 280),
		Studs = 6,
		Accent = C.Cyan,
	})
	card.root.Visible = false
	Components.list(card.body, Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center)
	local roundLabel = Components.label({ Text = "", TextSize = S.TextSmall, Color = C.TextDim, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 1, Parent = card.body })
	local headline = Components.label({ Text = "", Font = Theme.Font.Heading, TextSize = S.Heading + 2, XAlign = Enum.TextXAlignment.Center, Wrapped = true, Size = UDim2.new(1, 0, 0, 60), LayoutOrder = 2, Parent = card.body })
	local tally = Components.label({ Text = "", Font = Theme.Font.BodyBold, TextSize = S.TextLarge, Color = C.Runner, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 3, Parent = card.body })
	local mine = Components.label({ Text = "", TextSize = S.Text, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 4, Parent = card.body })
	local nextLabel = Components.label({ Text = "", TextSize = S.TextSmall, Color = C.TextDim, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 5, Parent = card.body })
	local cont = Components.button({ Text = "CONTINUE", Accent = C.Cyan, Size = UDim2.fromOffset(200, S.TouchMin), LayoutOrder = 6, Parent = card.body })
	cont.button.Activated:Connect(function()
		ctx.dismissResults()
	end)

	return {
		root = card.root,
		update = function(s: any, lastOutcome: string?)
			roundLabel.Text = ("ROUND %d RESULTS"):format(s.round or 0)
			headline.Text = Format.endReasonText(s.lastEndReason)
			tally.Text = ("%d of %d runners crossed"):format(s.lastEscaped or 0, s.lastRunners or 0)
			tally.TextColor3 = if (s.lastEscaped or 0) > 0 then C.Runner else C.Attacker
			mine.Text = lastOutcome or ""
			nextLabel.Text = ("Next round in %s  -  your crossings: %d"):format(Format.clock(s.timeLeft), s.crossings)
		end,
	}
end

return Results
