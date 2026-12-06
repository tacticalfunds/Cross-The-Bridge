return function(T, M)
	local F = M.UIFormat
	local base = { phase = "Battle", role = "Runner", cannon = nil, escaped = false, eliminated = false, waiting = false, round = 1, resultsDismissed = false, lastEndReason = nil }
	local function with(over)
		local s = table.clone(base)
		for k, v in pairs(over) do
			s[k] = v
		end
		return s
	end

	T.describe("UI Format", function()
		T.it("clock formatting incl. bad input", function()
			T.eq(F.clock(0), "0:00")
			T.eq(F.clock(65), "1:05")
			T.eq(F.clock(120), "2:00")
			T.eq(F.clock(nil), "--:--")
			T.eq(F.clock(0 / 0), "--:--")
			T.eq(F.clock(-3), "--:--")
		end)

		T.it("picks the right screen for every state", function()
			T.eq(F.screenFor(with({ phase = nil })), "Loading")
			T.eq(F.screenFor(with({ phase = "Intermission", round = 0 })), "Lobby")
			T.eq(F.screenFor(with({ phase = "Intermission", lastEndReason = "TimeUp" })), "Results")
			T.eq(F.screenFor(with({ phase = "Intermission", lastEndReason = "TimeUp", resultsDismissed = true })), "Lobby")
			T.eq(F.screenFor(with({})), "Runner")
			T.eq(F.screenFor(with({ role = "Practice" })), "Runner")
			T.eq(F.screenFor(with({ escaped = true })), "Runner")
			T.eq(F.screenFor(with({ role = "Attacker", cannon = 2 })), "Cannon")
			T.eq(F.screenFor(with({ role = "Attacker", cannon = nil })), "Spectator")
			T.eq(F.screenFor(with({ role = "Spectator", eliminated = true })), "Spectator")
			T.eq(F.screenFor(with({ role = "Runner", eliminated = true })), "Spectator")
		end)

		T.it("ability states: hidden/active/used/locked/cooldown/ready", function()
			T.eq(F.abilityState(1, "Battle", "Attacker", false, false, nil, nil, 0), "hidden")
			T.eq(F.abilityState(0, "Battle", "Runner", false, false, 10, nil, 5), "active")
			T.eq(F.abilityState(0, "Battle", "Runner", false, false, nil, nil, 5), "used")
			T.eq(F.abilityState(1, "Preparation", "Runner", false, false, nil, nil, 5), "locked")
			T.eq(F.abilityState(1, "Battle", "Runner", true, false, nil, nil, 5), "locked")
			T.eq(F.abilityState(1, "Battle", "Runner", false, false, nil, 6, 5), "cooldown")
			T.eq(F.abilityState(1, "Battle", "Practice", false, false, nil, 4, 5), "ready")
		end)

		T.it("ammo view: firing, reloading, idle", function()
			local v = F.ammoView(10, 16, 0, 101.5, 3, "Battle", 100, 8)
			T.eq(v.status, "firing")
			T.near(v.fraction, 0.5)
			v = F.ammoView(0, 16, 104, 0, 3, "Battle", 100, 8)
			T.eq(v.status, "reloading")
			T.near(v.fraction, 0.5)
			v = F.ammoView(16, 16, 0, 0, 3, "Preparation", 100, 8)
			T.eq(v.status, "idle")
			v = F.ammoView(nil, nil, nil, nil, 3, "Battle", 100, nil)
			T.eq(v.status, "firing")
		end)

		T.it("integrity levels", function()
			T.eq(F.integrityLevel(100), "good")
			T.eq(F.integrityLevel(60), "warn")
			T.eq(F.integrityLevel(25), "critical")
			T.eq(F.integrityLevel(nil), "unknown")
		end)

		T.it("theme text colours meet 4.5:1 on the dark panel", function()
			local panel = { 30, 26, 23 } -- Theme.Color.Panel
			for name, c in pairs({
				Text = { 244, 235, 216 },
				TextDim = { 196, 184, 160 },
				Runner = { 76, 196, 106 },
				Attacker = { 242, 163, 58 },
				Cyan = { 89, 211, 224 },
				Danger = { 240, 92, 96 },
			}) do
				T.ok(F.contrastRatio(c, panel) >= 4.5, name .. " contrast " .. F.contrastRatio(c, panel))
			end
			-- dark text on accent fills (badges, buttons, warning strip)
			local onAccent = { 24, 20, 16 }
			for name, c in pairs({ Runner = { 76, 196, 106 }, Attacker = { 242, 163, 58 }, Cyan = { 89, 211, 224 }, Warn = { 240, 196, 64 }, Danger = { 240, 92, 96 } }) do
				T.ok(F.contrastRatio(onAccent, c) >= 4.5, "on " .. name .. " " .. F.contrastRatio(onAccent, c))
			end
		end)

		T.it("ui scale keeps touch targets usable", function()
			T.eq(F.uiScale(1280, 720, false), 1)
			T.ok(F.uiScale(640, 360, true) >= 0.8)
			T.ok(72 * F.uiScale(400, 300, true) >= 56)
			T.ok(F.uiScale(3840, 2160, false) <= 1.35)
			T.eq(F.uiScale(0, 0, false), 1)
		end)

		T.it("aim throttling: interval, movement and keep-alive", function()
			local p = { X = 0, Y = 0, Z = 0 }
			T.ok(F.shouldSendAim(-math.huge, 0, 0.15, 0.6, nil, p, 1))
			T.ok(not F.shouldSendAim(0, 0.1, 0.15, 0.6, p, { X = 50, Y = 0, Z = 0 }, 1))
			T.ok(not F.shouldSendAim(0, 0.2, 0.15, 0.6, p, { X = 0.5, Y = 0, Z = 0 }, 1))
			T.ok(F.shouldSendAim(0, 0.2, 0.15, 0.6, p, { X = 5, Y = 0, Z = 0 }, 1))
			T.ok(F.shouldSendAim(0, 0.7, 0.15, 0.6, p, p, 1))
		end)
	end)
end
