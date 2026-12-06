--!strict
-- Bridge Siege UI theme: classic raised-stud timber + iron, dark studded
-- panels, green = runner, amber = attacker, restrained cyan highlights.
-- Text colours were chosen for >= 4.5:1 contrast on Panel (see Format.contrastRatio
-- and tests/specs/UIFormat.spec.luau).

local Theme = {}

local rgb = Color3.fromRGB

Theme.Color = {
	-- timber frame
	WoodDark = rgb(59, 38, 22),
	Wood = rgb(107, 68, 40),
	WoodLight = rgb(154, 106, 60),
	WoodGrain = rgb(84, 53, 31),
	-- iron hardware
	Iron = rgb(74, 78, 85),
	IronLight = rgb(140, 145, 152),
	Bolt = rgb(176, 181, 188),
	-- panels
	Panel = rgb(30, 26, 23),
	PanelRaised = rgb(44, 38, 33),
	PanelStud = rgb(52, 45, 39),
	-- text
	Text = rgb(244, 235, 216),
	TextDim = rgb(196, 184, 160),
	TextOnAccent = rgb(24, 20, 16),
	-- accents
	Runner = rgb(76, 196, 106),
	RunnerDark = rgb(36, 110, 58),
	Attacker = rgb(242, 163, 58),
	AttackerDark = rgb(150, 92, 20),
	Cyan = rgb(89, 211, 224),
	Danger = rgb(240, 92, 96),
	Warn = rgb(240, 196, 64),
	Disabled = rgb(98, 92, 86),
	Spectator = rgb(150, 170, 200),
}

Theme.RoleColor = {
	Runner = Theme.Color.Runner,
	Practice = Theme.Color.Runner,
	Attacker = Theme.Color.Attacker,
	Spectator = Theme.Color.Spectator,
}

Theme.Font = {
	Heading = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Regular),
	Body = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
	BodyBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
	Mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold),
}

-- Sizes are in pixels at UIScale 1 (1280x720 reference). Minimum readable
-- text is 14 px; touch targets are >= 56 px after scaling (Format.uiScale).
Theme.Size = {
	TextSmall = 14,
	Text = 16,
	TextLarge = 20,
	Heading = 24,
	Display = 40,
	Margin = 16,
	Gap = 8,
	FrameBorder = 4,
	Stud = 10,
	Bolt = 6,
	AbilityButton = 72,
	TouchMin = 56,
	Corner = 6,
}

Theme.Motion = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Pulse = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
}

return Theme
