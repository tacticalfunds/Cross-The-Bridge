--!strict
-- Reusable Bridge Siege UI components. Each builder returns a table with the
-- root Instance (`.root`) and small setter methods; no global state.
-- Visual language: timber frame (wood gradient + grain), iron corner brackets
-- with bolts, dark studded inner panel, a short row of real raised studs.

local TweenService = game:GetService("TweenService")
local Theme = require(script.Parent:WaitForChild("Theme"))

local C = Theme.Color
local S = Theme.Size
local Components = {}

-- Generic instance builder: make("Frame", {props}, {children})
function Components.make(class: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(class)
	local parent = nil
	for k, v in pairs(props or {}) do
		if k == "Parent" then
			parent = v
		else
			(inst :: any)[k] = v
		end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end
local make = Components.make

local function corner(r: number?): UICorner
	return make("UICorner", { CornerRadius = UDim.new(0, r or S.Corner) })
end
Components.corner = corner

local function stroke(color: Color3, thickness: number, transparency: number?): UIStroke
	return make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end
Components.stroke = stroke

-- One raised stud: base disc, darker rim, highlight gradient, drop shadow.
function Components.stud(size: number, color: Color3): Frame
	local holder = make("Frame", { Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 })
	make("Frame", {
		Name = "Shadow",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 2),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55,
		Parent = holder,
	}, { corner(size) })
	make("Frame", {
		Name = "Cap",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		Parent = holder,
	}, {
		corner(size),
		stroke(color:Lerp(Color3.new(0, 0, 0), 0.45), 1),
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color:Lerp(Color3.new(0, 0, 0), 0.2)),
		}),
	})
	return holder
end

-- A row of `count` studs, centred on the top edge of `parent`.
function Components.studRow(parent: GuiObject, count: number, color: Color3?)
	local row = make("Frame", {
		Name = "Studs",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(count * (S.Stud + 6), S.Stud),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = parent,
	}, {
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 6),
		}),
	})
	for _ = 1, count do
		Components.stud(S.Stud, color or C.WoodLight).Parent = row
	end
	return row
end

-- Iron L-bracket with two bolts at a corner. corner: "TL" | "TR" | "BL" | "BR"
function Components.bracket(parent: GuiObject, which: string)
	local x = if which == "TL" or which == "BL" then 0 else 1
	local y = if which == "TL" or which == "TR" then 0 else 1
	local holder = make("Frame", {
		Name = "Bracket" .. which,
		AnchorPoint = Vector2.new(x, y),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = parent,
	})
	local function bar(size: UDim2, pos: UDim2)
		make("Frame", {
			Size = size,
			Position = pos,
			AnchorPoint = Vector2.new(x, y),
			BackgroundColor3 = C.Iron,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = holder,
		}, { corner(2), stroke(C.IronLight, 1, 0.5) })
	end
	bar(UDim2.fromOffset(22, 7), UDim2.fromScale(x, y))
	bar(UDim2.fromOffset(7, 22), UDim2.fromScale(x, y))
	local function bolt(px: number, py: number)
		make("Frame", {
			Size = UDim2.fromOffset(S.Bolt - 2, S.Bolt - 2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(x, if x == 0 then px else -px, y, if y == 0 then py else -py),
			BackgroundColor3 = C.Bolt,
			ZIndex = 5,
			Parent = holder,
		}, { corner(S.Bolt) })
	end
	bolt(3.5, 3.5)
	bolt(15, 3.5)
	return holder
end

export type Panel = { root: Frame, body: Frame, accent: Frame? }

-- Timber-framed panel. props: Name, Size, Position, AnchorPoint, Accent (Color3?),
-- Studs (number of studs on the top edge, 0 for none), Padding.
function Components.panel(props: { [string]: any }): Panel
	local root = make("Frame", {
		Name = props.Name or "Panel",
		Size = props.Size,
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		AutomaticSize = props.AutomaticSize or Enum.AutomaticSize.None,
		BackgroundColor3 = C.Wood,
		BorderSizePixel = 0,
		Parent = props.Parent,
	}, {
		corner(S.Corner + 2),
		stroke(C.WoodDark, 2),
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, C.WoodLight),
				ColorSequenceKeypoint.new(0.15, C.Wood),
				ColorSequenceKeypoint.new(0.55, C.WoodGrain),
				ColorSequenceKeypoint.new(1, C.WoodDark),
			}),
		}),
		make("UIPadding", {
			PaddingTop = UDim.new(0, S.FrameBorder),
			PaddingBottom = UDim.new(0, S.FrameBorder),
			PaddingLeft = UDim.new(0, S.FrameBorder),
			PaddingRight = UDim.new(0, S.FrameBorder),
		}),
	})
	local body = make("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = props.AutomaticSize or Enum.AutomaticSize.None,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		Parent = root,
	}, {
		corner(S.Corner),
		stroke(Color3.new(0, 0, 0), 1, 0.4),
		make("UIPadding", {
			PaddingTop = UDim.new(0, props.Padding or 10),
			PaddingBottom = UDim.new(0, props.Padding or 10),
			PaddingLeft = UDim.new(0, (props.Padding or 10) + 2),
			PaddingRight = UDim.new(0, (props.Padding or 10) + 2),
		}),
	})
	local accent = nil
	if props.Accent then
		accent = make("Frame", {
			Name = "Accent",
			Size = UDim2.new(1, -16, 0, 3),
			Position = UDim2.new(0.5, 0, 0, 3),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundColor3 = props.Accent,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = root,
		}, { corner(2) })
	end
	if (props.Studs or 0) > 0 then
		Components.studRow(root, props.Studs, C.WoodLight)
	end
	if props.Brackets ~= false then
		for _, w in ipairs({ "TL", "TR", "BL", "BR" }) do
			Components.bracket(root, w)
		end
	end
	return { root = root, body = body, accent = accent }
end

function Components.label(props: { [string]: any }): TextLabel
	return make("TextLabel", {
		Name = props.Name or "Label",
		Text = props.Text or "",
		FontFace = props.Font or Theme.Font.Body,
		TextSize = props.TextSize or S.Text,
		TextColor3 = props.Color or C.Text,
		TextXAlignment = props.XAlign or Enum.TextXAlignment.Left,
		TextYAlignment = props.YAlign or Enum.TextYAlignment.Center,
		TextWrapped = props.Wrapped or false,
		RichText = props.RichText or false,
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, (props.TextSize or S.Text) + 6),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		AutomaticSize = props.AutomaticSize or Enum.AutomaticSize.None,
		LayoutOrder = props.LayoutOrder or 0,
		ZIndex = props.ZIndex or 1,
		Parent = props.Parent,
	}, {
		-- subtle dark outline keeps text legible over bright sky/water
		make("UIStroke", {
			Color = Color3.new(0, 0, 0),
			Thickness = 1,
			Transparency = props.StrokeTransparency or 0.55,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		}),
	})
end

function Components.list(parent: Instance, direction: Enum.FillDirection?, padding: number?, align: any?)
	return make("UIListLayout", {
		FillDirection = direction or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, padding or S.Gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = parent,
	})
end

-- Big wooden button. Returns { root, button, setEnabled(bool), setText(str) }
function Components.button(props: { [string]: any })
	local accent = props.Accent or C.Cyan
	local btn = make("TextButton", {
		Name = props.Name or "Button",
		Text = props.Text or "",
		FontFace = Theme.Font.Heading,
		TextSize = props.TextSize or S.TextLarge,
		TextColor3 = C.TextOnAccent,
		AutoButtonColor = false,
		BackgroundColor3 = accent,
		Size = props.Size or UDim2.fromOffset(180, S.TouchMin),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, {
		corner(S.Corner),
		stroke(accent:Lerp(Color3.new(0, 0, 0), 0.5), 2),
		make("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(200, 200, 200)),
		}),
	})
	Components.studRow(btn, 3, accent:Lerp(Color3.new(1, 1, 1), 0.2))
	local enabled = true
	btn.MouseEnter:Connect(function()
		if enabled then
			TweenService:Create(btn, Theme.Motion.Fast, { BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.15) }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if enabled then
			TweenService:Create(btn, Theme.Motion.Fast, { BackgroundColor3 = accent }):Play()
		end
	end)
	return {
		root = btn,
		button = btn,
		setEnabled = function(on: boolean)
			enabled = on
			btn.Active = on
			btn.BackgroundColor3 = if on then accent else C.Disabled
			btn.TextColor3 = if on then C.TextOnAccent else C.TextDim
		end,
		setText = function(t: string)
			btn.Text = t
		end,
	}
end

-- Plank-segmented integrity meter. set(pct 0..100 or nil, level)
function Components.meter(props: { [string]: any })
	local segments = props.Segments or 10
	local root = make("Frame", {
		Name = props.Name or "Meter",
		Size = props.Size or UDim2.fromOffset(260, 18),
		BackgroundColor3 = C.PanelStud,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(4), stroke(C.Iron, 2) })
	local fill = make("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Runner,
		BorderSizePixel = 0,
		Parent = root,
	}, {
		corner(4),
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)) }),
	})
	for i = 1, segments - 1 do
		make("Frame", {
			Name = "Plank" .. i,
			Size = UDim2.new(0, 2, 1, 0),
			Position = UDim2.fromScale(i / segments, 0),
			BackgroundColor3 = C.WoodDark,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = root,
		})
	end
	local levelColor = { good = C.Runner, warn = C.Warn, critical = C.Danger, unknown = C.Disabled }
	return {
		root = root,
		set = function(pct: number?, level: string)
			local f = if type(pct) == "number" then math.clamp(pct / 100, 0, 1) else 1
			TweenService:Create(fill, Theme.Motion.Normal, {
				Size = UDim2.fromScale(f, 1),
				BackgroundColor3 = levelColor[level] or C.Disabled,
			}):Play()
		end,
	}
end

-- Row of shell pips for cannon ammo. set(ammo, reloading)
function Components.ammoRack(props: { [string]: any })
	local max = props.Max or 16
	local root = make("Frame", {
		Name = "AmmoRack",
		Size = UDim2.fromOffset(max * 14, 16),
		BackgroundTransparency = 1,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	})
	Components.list(root, Enum.FillDirection.Horizontal, 3, Enum.HorizontalAlignment.Center)
	local pips = {}
	for i = 1, max do
		pips[i] = make("Frame", {
			Name = "Shell" .. i,
			LayoutOrder = i,
			Size = UDim2.fromOffset(11, 16),
			BackgroundColor3 = C.Iron,
			Parent = root,
		}, { corner(6), stroke(Color3.new(0, 0, 0), 1, 0.3) })
	end
	return {
		root = root,
		set = function(ammo: number, reloading: boolean)
			for i, pip in ipairs(pips) do
				local full = i <= ammo
				pip.BackgroundColor3 = if full then C.Attacker elseif reloading then C.PanelStud else C.Iron
				pip.BackgroundTransparency = if full then 0 else 0.35
			end
		end,
	}
end

-- Progress bar (next shot / restock / sprint drain).
function Components.progress(props: { [string]: any })
	local root = make("Frame", {
		Name = props.Name or "Progress",
		Size = props.Size or UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = C.PanelStud,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(4) })
	local fill = make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = props.Color or C.Cyan,
		BorderSizePixel = 0,
		Parent = root,
	}, { corner(4) })
	return {
		root = root,
		set = function(f: number, color: Color3?)
			fill.Size = UDim2.fromScale(math.clamp(f, 0, 1), 1)
			if color then
				fill.BackgroundColor3 = color
			end
		end,
	}
end

-- Role chip: coloured studded tab with role name.
function Components.roleBadge(props: { [string]: any })
	local root = make("Frame", {
		Name = "RoleBadge",
		Size = UDim2.fromOffset(128, 30),
		BackgroundColor3 = C.Runner,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(15), stroke(C.WoodDark, 2) })
	Components.stud(10, Color3.new(1, 1, 1)).Parent = root
	local text = Components.label({
		Text = "RUNNER",
		Font = Theme.Font.Heading,
		TextSize = S.Text,
		Color = C.TextOnAccent,
		XAlign = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		StrokeTransparency = 1,
		Parent = root,
	})
	local dot = root:FindFirstChildWhichIsA("Frame") :: Frame
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 10, 0.5, 0)
	return {
		root = root,
		set = function(role: string?)
			local r = role or "Spectator"
			root.BackgroundColor3 = Theme.RoleColor[r] or C.Spectator
			text.Text = string.upper(if r == "Practice" then "Practice run" else r)
		end,
	}
end

-- Ability button: key cap, name, count pips, state caption, progress overlay.
-- setState(state, count, progress 0..1?) where state from Format.abilityState.
function Components.abilityButton(props: { [string]: any })
	local accent = props.Accent or C.Runner
	local size = props.Size or S.AbilityButton
	local btn = make("TextButton", {
		Name = props.Name or "Ability",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(size + 24, size + 22),
		BackgroundColor3 = C.WoodDark,
		LayoutOrder = props.LayoutOrder or 0,
		Parent = props.Parent,
	}, { corner(10), stroke(C.Wood, 3) })
	local face = make("Frame", {
		Name = "Face",
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		BackgroundColor3 = C.PanelRaised,
		Parent = btn,
	}, { corner(8) })
	local ring = stroke(accent, 2)
	ring.Parent = face
	local cooldown = make("Frame", {
		Name = "Overlay",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = C.Cyan,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		Parent = face,
	}, { corner(8) })
	local title = Components.label({
		Text = string.upper(props.Title or "Ability"),
		Font = Theme.Font.Heading,
		TextSize = S.Text,
		XAlign = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 0, 0, 12),
		Size = UDim2.new(1, 0, 0, 20),
		ZIndex = 3,
		Parent = face,
	})
	local caption = Components.label({
		Text = "",
		TextSize = S.TextSmall,
		Color = C.TextDim,
		XAlign = Enum.TextXAlignment.Center,
		Position = UDim2.new(0, 0, 1, -26),
		Size = UDim2.new(1, 0, 0, 18),
		ZIndex = 3,
		Parent = face,
	})
	local key = make("TextLabel", {
		Name = "KeyCap",
		Text = props.Key or "",
		FontFace = Theme.Font.Mono,
		TextSize = S.TextSmall,
		TextColor3 = C.TextOnAccent,
		BackgroundColor3 = C.IronLight,
		Size = UDim2.fromOffset(22, 22),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 4, 0, -4),
		ZIndex = 5,
		Parent = btn,
	}, { corner(4), stroke(C.Iron, 1) })
	-- stud pips: one per remaining use
	local pips = make("Frame", {
		Name = "Uses",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 38),
		Size = UDim2.fromOffset(60, 12),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = face,
	})
	Components.list(pips, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Center)

	local function setPips(n: number)
		for _, c in ipairs(pips:GetChildren()) do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for _ = 1, math.clamp(n, 0, 5) do
			Components.stud(11, accent).Parent = pips
		end
	end

	local captions = {
		ready = "Ready",
		active = "Active",
		used = "Used",
		locked = "At battle",
		cooldown = "Wait",
	}
	local api = {}
	api.root = btn
	api.button = btn
	api.state = "ready"
	function api.setTouch(isTouch: boolean)
		key.Visible = not isTouch
	end
	function api.setLockedCaption(text: string)
		captions.locked = text
	end
	function api.setState(state: string, count: number, progress: number?)
		api.state = state
		btn.Visible = state ~= "hidden"
		setPips(count)
		caption.Text = captions[state] or ""
		local dim = state == "used" or state == "locked"
		face.BackgroundColor3 = if dim then C.Panel else C.PanelRaised
		title.TextColor3 = if dim then C.TextDim else C.Text
		ring.Color = if state == "active" then C.Cyan elseif dim then C.Disabled else accent
		ring.Thickness = if state == "ready" then 3 else 2
		caption.TextColor3 = if state == "ready" then accent elseif state == "active" then C.Cyan else C.TextDim
		cooldown.Size = UDim2.fromScale(1, if progress then math.clamp(progress, 0, 1) else 0)
		btn.Active = state == "ready"
	end
	return api
end

-- Toast stack for server Notices. push(text, kind?)
function Components.toasts(parent: Instance)
	local root = make("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 132),
		Size = UDim2.fromOffset(520, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = parent,
	})
	Components.list(root, Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center)
	local order = 0
	return {
		root = root,
		push = function(text: string, kind: string?)
			order += 1
			local color = if kind == "danger" then C.Danger elseif kind == "good" then C.Runner else C.Cyan
			local item = make("Frame", {
				Size = UDim2.fromOffset(0, 34),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = C.Panel,
				BackgroundTransparency = 0.1,
				LayoutOrder = order,
				Parent = root,
			}, {
				corner(8),
				stroke(color, 2),
				make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }),
			})
			Components.label({
				Text = text,
				TextSize = S.Text,
				Size = UDim2.fromOffset(0, 34),
				AutomaticSize = Enum.AutomaticSize.X,
				Parent = item,
			})
			local items = {}
			for _, c in ipairs(root:GetChildren()) do
				if c:IsA("Frame") then
					table.insert(items, c)
				end
			end
			table.sort(items, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			for i = 1, #items - 3 do
				items[i]:Destroy()
			end
			task.delay(4, function()
				if item.Parent then
					TweenService:Create(item, Theme.Motion.Normal, { BackgroundTransparency = 1 }):Play()
					task.wait(0.25)
					item:Destroy()
				end
			end)
		end,
	}
end

-- Full-width warning strip. show(text, kind) / hide()
function Components.warning(parent: Instance)
	local root = make("Frame", {
		Name = "Warning",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.fromOffset(360, 36),
		BackgroundColor3 = C.Danger,
		Visible = false,
		Parent = parent,
	}, { corner(8), stroke(C.WoodDark, 2) })
	local studsL = Components.stud(10, Color3.new(1, 1, 1))
	studsL.AnchorPoint = Vector2.new(0, 0.5)
	studsL.Position = UDim2.new(0, 10, 0.5, 0)
	studsL.Parent = root
	local text = Components.label({
		Font = Theme.Font.Heading,
		TextSize = S.TextLarge,
		Color = C.TextOnAccent,
		XAlign = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		StrokeTransparency = 1,
		Parent = root,
	})
	return {
		root = root,
		show = function(t: string, kind: string?)
			text.Text = t
			root.BackgroundColor3 = if kind == "warn" then C.Warn else C.Danger
			root.Visible = true
		end,
		hide = function()
			root.Visible = false
		end,
	}
end

return Components
