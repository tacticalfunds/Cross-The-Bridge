--!strict
-- Pure UI logic (no Roblox globals) so it is unit-testable from the CLI:
-- screen selection, labels, ability/ammo states, contrast, responsive scale.

local Format = {}

function Format.clock(seconds: number?): string
	if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
		return "--:--"
	end
	local s = math.floor(seconds + 0.5)
	return ("%d:%02d"):format(s // 60, s % 60)
end

export type HudState = {
	phase: string?, -- nil while loading
	role: string?,
	cannon: number?,
	escaped: boolean,
	eliminated: boolean,
	waiting: boolean,
	round: number,
	resultsDismissed: boolean,
	lastEndReason: string?,
}

-- Which top-level screen to show.
-- Loading | Lobby | Results | Runner | Cannon | Spectator
function Format.screenFor(s: HudState): string
	if s.phase == nil then
		return "Loading"
	end
	if s.phase == "Intermission" then
		if s.round > 0 and s.lastEndReason ~= nil and not s.resultsDismissed then
			return "Results"
		end
		return "Lobby"
	end
	if s.role == "Attacker" and s.cannon ~= nil then
		return "Cannon"
	end
	if (s.role == "Runner" or s.role == "Practice") and not s.eliminated then
		return "Runner" -- includes escaped (shows the "crossed" state)
	end
	return "Spectator"
end

function Format.phaseLabel(phase: string?, waiting: boolean): string
	if phase == nil then
		return "Connecting"
	elseif phase == "Intermission" then
		return if waiting then "Waiting for players" else "Next round"
	elseif phase == "Preparation" then
		return "Get ready"
	elseif phase == "Battle" then
		return "Battle"
	end
	return phase
end

-- "good" | "warn" | "critical" | "unknown"
function Format.integrityLevel(pct: number?): string
	if type(pct) ~= "number" or pct ~= pct then
		return "unknown"
	end
	if pct <= 25 then
		return "critical"
	elseif pct <= 60 then
		return "warn"
	end
	return "good"
end

-- Ability button state:
-- "ready" | "active" | "used" | "locked" (wrong phase) | "hidden" (not a runner) | "cooldown"
function Format.abilityState(
	count: number?,
	phase: string?,
	role: string?,
	escaped: boolean,
	eliminated: boolean,
	activeUntil: number?,
	cooldownUntil: number?,
	now: number
): string
	if role ~= "Runner" and role ~= "Practice" then
		return "hidden"
	end
	if activeUntil and now < activeUntil then
		return "active"
	end
	if (count or 0) <= 0 then
		return "used"
	end
	if escaped or eliminated or phase ~= "Battle" then
		return "locked"
	end
	if cooldownUntil and now < cooldownUntil then
		return "cooldown"
	end
	return "ready"
end

export type AmmoView = { label: string, status: string, fraction: number }

-- status: "firing" (counting to next shot) | "reloading" | "idle" (not battle)
function Format.ammoView(
	ammo: number?,
	maxAmmo: number?,
	reloadUntil: number?,
	nextShotAt: number?,
	interval: number,
	phase: string?,
	now: number,
	restockTime: number?
): AmmoView
	local a = ammo or 0
	local m = maxAmmo or 16
	if a <= 0 and reloadUntil and reloadUntil > now then
		local left = reloadUntil - now
		return { label = ("Restocking %.1fs"):format(left), status = "reloading", fraction = 1 - math.clamp(left / math.max(restockTime or 8, 0.01), 0, 1) }
	end
	if phase ~= "Battle" then
		return { label = ("%d / %d shells - holding fire"):format(a, m), status = "idle", fraction = 0 }
	end
	local left = if nextShotAt and nextShotAt > 0 then math.max(0, nextShotAt - now) else interval
	return {
		label = ("%d / %d shells - next shot %.1fs"):format(a, m, left),
		status = "firing",
		fraction = 1 - math.clamp(left / math.max(interval, 0.01), 0, 1),
	}
end

function Format.endReasonText(reason: string?): string
	local map = {
		TimeUp = "Time's up - the bridge held.",
		AllEscaped = "Every runner made it across!",
		AllEliminated = "The cannons won this round.",
		RunnersDone = "Every runner crossed or fell.",
		NoRunners = "No runners were left.",
		NoPlayers = "Round cancelled.",
		Reset = "Round reset.",
	}
	return map[reason or ""] or "Round over."
end

-- WCAG relative-luminance contrast between two {r,g,b} 0..255 colours.
local function lum(c: { number }): number
	local function ch(v: number): number
		v /= 255
		return if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * ch(c[1]) + 0.7152 * ch(c[2]) + 0.0722 * ch(c[3])
end

function Format.contrastRatio(a: { number }, b: { number }): number
	local la, lb = lum(a), lum(b)
	if la < lb then
		la, lb = lb, la
	end
	return (la + 0.05) / (lb + 0.05)
end

-- UIScale for a viewport; touch devices get >= touchFloor so 72px buttons stay >= 56px.
function Format.uiScale(width: number, height: number, touch: boolean): number
	if width <= 0 or height <= 0 then
		return 1
	end
	local s = math.min(width / 1280, height / 720)
	local floor = if touch then 0.8 else 0.7
	return math.clamp(s, floor, 1.35)
end

-- Throttle helper for aim sends. Sends at most every `interval`; resends a
-- stationary aim every `keepAlive` so the server's AimHoldTime doesn't lapse.
function Format.shouldSendAim(
	lastAt: number,
	now: number,
	interval: number,
	keepAlive: number,
	lastPos: any?,
	pos: any,
	minMove: number
): boolean
	if now - lastAt < interval then
		return false
	end
	if lastPos == nil or now - lastAt >= keepAlive then
		return true
	end
	local dx, dy, dz = pos.X - lastPos.X, pos.Y - lastPos.Y, pos.Z - lastPos.Z
	return dx * dx + dy * dy + dz * dz >= minMove * minMove
end

return Format
