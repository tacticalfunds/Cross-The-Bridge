--!strict
-- SCREEN 3 - Lobby / Intermission (lumber camp).
-- One centred-top noticeboard (doesn't cover the camp or the bridge view):
-- title, countdown to the next round (or "Waiting for players" empty state),
-- the three routes as a quick tip strip, how roles work, your crossings, and
-- a solo hint. No buttons are required to start - rounds start on their own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Format = require(UI:WaitForChild("Format"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local Lobby = {}

local ROUTES = {
	{ name = "MAIN SPAN", text = "Wide, with tollhouse cover", color = C.Runner },
	{ name = "LOWER WALK", text = "Under the deck, out of sight", color = C.Cyan },
	{ name = "SHORTCUT", text = "Fast stepping stones - risky", color = C.Attacker },
}

function Lobby.new(parent: Instance, _ctx: any)
	local board = Components.panel({
		Name = "Lobby",
		Parent = parent,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(560, 236),
		Studs = 6,
		Accent = C.Cyan,
	})
	board.root.Visible = false
	Components.list(board.body, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
	Components.label({ Text = "BRIDGE SIEGE", Font = Theme.Font.Heading, TextSize = S.Heading, Color = C.Attacker, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 1, Parent = board.body })
	local headline = Components.label({ Text = "", Font = Theme.Font.Heading, TextSize = S.Display, XAlign = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 2, Parent = board.body })
	local sub = Components.label({ Text = "", TextSize = S.Text, Color = C.TextDim, XAlign = Enum.TextXAlignment.Center, LayoutOrder = 3, Parent = board.body })

	local routes = Components.make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundTransparency = 1, LayoutOrder = 4, Parent = board.body })
	Components.list(routes, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	for i, r in ipairs(ROUTES) do
		local tile = Components.make("Frame", {
			Size = UDim2.new(1 / 3, -6, 1, 0),
			BackgroundColor3 = C.PanelRaised,
			LayoutOrder = i,
			Parent = routes,
		}, { Components.corner(6), Components.stroke(r.color, 2, 0.2), Components.make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4) }) })
		Components.label({ Text = r.name, Font = Theme.Font.Heading, TextSize = S.TextSmall + 1, Color = r.color, Parent = tile })
		Components.label({ Text = r.text, TextSize = S.TextSmall, Color = C.Text, Wrapped = true, Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 30), Parent = tile })
	end
	local footer = Components.label({ Text = "", TextSize = S.TextSmall, Color = C.TextDim, XAlign = Enum.TextXAlignment.Center, Wrapped = true, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 5, Parent = board.body })

	return {
		root = board.root,
		update = function(s: any)
			if s.waiting then
				headline.Text = "Waiting for players"
				sub.Text = "The round starts as soon as someone is here."
			else
				headline.Text = Format.clock(s.timeLeft)
				sub.Text = ("Round %d starts soon - roles are assigned at the start"):format((s.round or 0) + 1)
			end
			if s.playerCount <= 1 then
				footer.Text = ("Solo: you'll run a practice crossing while all three cannons fire automatically.  Crossings: %d"):format(s.crossings)
			else
				footer.Text = ("Runners cross; about 1 in 3 players mans a cannon (everyone takes turns). Cannons fire on their own.  Crossings: %d"):format(s.crossings)
			end
		end,
	}
end

return Lobby
