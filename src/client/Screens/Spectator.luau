--!strict
-- SCREEN 4b - Spectator controls (late joiners, eliminated runners,
-- attackers who left their cannon). Bottom-centre bar:
--   [<]  WATCHING: Name (Runner, 64% bridge)  [>]   [MY VIEW]   [PRACTICE RUN]*
-- * only on a solo server. Eliminated state shows a red "Knocked out" tag.
-- Empty state: "No runners on the bridge" with the arrows disabled.
-- Camera changes are client-only (CameraSubject); nothing is sent to the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UI = ReplicatedStorage:WaitForChild("BridgeUI")
local Theme = require(UI:WaitForChild("Theme"))
local Components = require(UI:WaitForChild("Components"))

local C, S = Theme.Color, Theme.Size
local Spectator = {}

local function runners(): { Player }
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local role = p:GetAttribute("Role")
		if (role == "Runner" or role == "Practice") and p:GetAttribute("Escaped") ~= true and p:GetAttribute("Eliminated") ~= true then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	return list
end
Spectator.runners = runners

function Spectator.new(parent: Instance, ctx: any)
	local root = Components.make("Frame", { Name = "Spectator", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = parent })

	local tag = Components.make("Frame", {
		Name = "StatusTag",
		Position = UDim2.fromOffset(S.Margin, S.Margin),
		Size = UDim2.fromOffset(220, 34),
		BackgroundColor3 = C.Spectator,
		Parent = root,
	}, { Components.corner(17), Components.stroke(C.WoodDark, 2) })
	local tagText = Components.label({ Text = "SPECTATING", Font = Theme.Font.Heading, TextSize = S.Text, Color = C.TextOnAccent, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), StrokeTransparency = 1, Parent = tag })

	local bar = Components.panel({
		Name = "SpectateBar",
		Parent = root,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -S.Margin),
		Size = UDim2.fromOffset(640, 80),
		Studs = 5,
		Padding = 8,
	})
	Components.list(bar.body, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center)
	local prev = Components.button({ Text = "<", Accent = C.Spectator, Size = UDim2.fromOffset(S.TouchMin, S.TouchMin), LayoutOrder = 1, Parent = bar.body })
	local watching = Components.label({ Text = "", Font = Theme.Font.BodyBold, TextSize = S.Text, XAlign = Enum.TextXAlignment.Center, Wrapped = true, Size = UDim2.fromOffset(230, S.TouchMin), LayoutOrder = 2, Parent = bar.body })
	local nextBtn = Components.button({ Text = ">", Accent = C.Spectator, Size = UDim2.fromOffset(S.TouchMin, S.TouchMin), LayoutOrder = 3, Parent = bar.body })
	local myView = Components.button({ Text = "MY VIEW", Accent = C.Cyan, Size = UDim2.fromOffset(120, S.TouchMin), TextSize = S.Text, LayoutOrder = 4, Parent = bar.body })
	local practice = Components.button({ Text = "PRACTICE RUN", Accent = C.Runner, Size = UDim2.fromOffset(140, S.TouchMin), TextSize = S.Text, LayoutOrder = 5, Parent = bar.body })

	local index = 0
	local watchingPlayer: Player? = nil

	local function setSubject(p: Player?)
		watchingPlayer = p
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local hum = p and p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			camera.CameraSubject = hum
		else
			local own = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if own then
				camera.CameraSubject = own
			end
		end
	end

	local function cycle(dir: number)
		local list = runners()
		if #list == 0 then
			setSubject(nil)
			return
		end
		index = ((index - 1 + dir) % #list) + 1
		setSubject(list[index])
	end
	prev.button.Activated:Connect(function()
		cycle(-1)
	end)
	nextBtn.button.Activated:Connect(function()
		cycle(1)
	end)
	myView.button.Activated:Connect(function()
		index = 0
		setSubject(nil)
	end)
	practice.button.Activated:Connect(function()
		ctx.send("PracticeRunner")
	end)

	local api = {}
	api.root = root
	function api.setActive(on: boolean)
		if root.Visible == on then
			return
		end
		root.Visible = on
		if not on then
			index = 0
			setSubject(nil)
		end
	end
	function api.update(s: any)
		local list = runners()
		local empty = #list == 0
		prev.setEnabled(not empty)
		nextBtn.setEnabled(not empty)
		practice.root.Visible = s.playerCount <= 1
		if watchingPlayer and not table.find(list, watchingPlayer) then
			setSubject(nil) -- runner crossed/fell/left: fall back to own view
		end
		if empty then
			watching.Text = "No runners on the bridge"
		elseif watchingPlayer then
			watching.Text = "WATCHING: " .. watchingPlayer.DisplayName
		else
			watching.Text = ("%d runner%s crossing - use < > to watch"):format(#list, if #list == 1 then "" else "s")
		end
		if s.eliminated then
			tag.BackgroundColor3 = C.Danger
			tagText.Text = "KNOCKED OUT"
		else
			tag.BackgroundColor3 = C.Spectator
			tagText.Text = if s.phase == "Preparation" then "NEXT ROUND SOON" else "SPECTATING"
		end
	end
	return api
end

return Spectator
