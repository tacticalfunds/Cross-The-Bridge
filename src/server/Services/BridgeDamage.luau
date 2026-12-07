--!strict
-- Visible per-hit damage layered ON TOP of BridgePhysics (which still owns
-- health, cracks, rail snaps, sag, collapse and its own debris):
--
--   * Dents: deck planks (BridgeDeck=true) near a blast drop and tilt toward it.
--     Done by briefly disabling the plank's joints to non-stud parts, moving it,
--     and re-enabling (WeldConstraints re-capture the offset; classic Welds get
--     C0/C1 recomputed), so the section stays one welded assembly and the
--     plank's own studs move with it.
--   * Blast holes: once a section is at <= HoleHealthFraction health, hits knock
--     the nearest 1-2 planks out. The original plank (+ its studs) is hidden and
--     made non-colliding (a real gap); a clone (+ cloned studs, welded,
--     non-colliding, massless) is thrown as server-owned debris with a
--     mass-scaled impulse and removed after HoleDebrisLifetime seconds.
--   * Everything is recorded and undone by restoreSegment (after a successful
--     Repair) and restoreAll (AFTER BridgePhysics.Reset on round start/reset).
--     Plank poses are restored relative to a welded neighbour, so sag/reset
--     moves made by BridgePhysics are respected.
-- Sections that are CollapsePending or Destroyed are left to BridgePhysics.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")
local DentMath = require(ReplicatedStorage:WaitForChild("BridgeCore"):WaitForChild("DentMath"))

local BridgeDamage = {}
BridgeDamage.__index = BridgeDamage

type PlankState = {
	part: BasePart,
	segment: Model,
	original: CFrame,
	ref: BasePart?, -- welded structural neighbour
	rel: CFrame, -- original pose relative to ref
	drop: number,
	holed: boolean,
	hidden: { [BasePart]: { transparency: number, collide: boolean, query: boolean } },
}

local function isStud(p: Instance): boolean
	return p:GetAttribute("DecorativeStud") == true
end

local function otherPart(joint: Instance, me: BasePart): BasePart?
	local j = joint :: any
	local ok, a, b = pcall(function()
		return j.Part0, j.Part1
	end)
	if not ok then
		return nil
	end
	if a == me then
		return b
	elseif b == me then
		return a
	end
	return nil
end

-- Studs welded directly to this plank.
local function studsOf(plank: BasePart): { BasePart }
	local list = {}
	for _, j in ipairs(plank:GetJoints()) do
		local o = otherPart(j, plank)
		if o and isStud(o) then
			table.insert(list, o)
		end
	end
	return list
end

-- Move a welded plank (and its studs) without breaking the section assembly.
local function moveWelded(plank: BasePart, target: CFrame)
	local structural = {}
	for _, j in ipairs(plank:GetJoints()) do
		local o = otherPart(j, plank)
		if o and not isStud(o) and (j:IsA("WeldConstraint") or j:IsA("JointInstance")) then
			table.insert(structural, j)
		end
	end
	for _, j in ipairs(structural) do
		(j :: any).Enabled = false
	end
	plank.CFrame = target
	for _, j in ipairs(structural) do
		if j:IsA("JointInstance") then
			local w = j :: any
			if w.Part1 == plank and w.Part0 then
				w.C1 = target:Inverse() * w.Part0.CFrame * w.C0
			elseif w.Part0 == plank and w.Part1 then
				w.C0 = target:Inverse() * w.Part1.CFrame * w.C1
			end
		end
		(j :: any).Enabled = true
	end
end

function BridgeDamage.new(ctx: any)
	local self = setmetatable({}, BridgeDamage)
	self.ctx = ctx
	self.planks = {} :: { [BasePart]: PlankState }
	self.list = {} :: { { part: BasePart, segment: Model } }
	self.holes = {} :: { [Model]: number }
	self.debris = 0
	for _, seg in ipairs(ctx.world.segments) do
		for _, d in ipairs(seg:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("BridgeDeck") == true and not isStud(d) then
				table.insert(self.list, { part = d, segment = seg })
			end
		end
	end
	if #self.list == 0 then
		warn("[BridgeServer] no BridgeDeck=true parts found; dents/holes disabled")
	end
	return self
end

function BridgeDamage:_state(part: BasePart, segment: Model): PlankState
	local st = self.planks[part]
	if not st then
		local ref: BasePart? = nil
		for _, j in ipairs(part:GetJoints()) do
			local o = otherPart(j, part)
			if o and not isStud(o) then
				ref = o
				break
			end
		end
		st = {
			part = part,
			segment = segment,
			original = part.CFrame,
			ref = ref,
			rel = if ref then ref.CFrame:Inverse() * part.CFrame else CFrame.identity,
			drop = 0,
			holed = false,
			hidden = {},
		}
		self.planks[part] = st
	end
	return st
end

local function sectionBusy(seg: Model): boolean
	return seg:GetAttribute("Destroyed") == true or seg:GetAttribute("CollapsePending") == true
end

local function healthFraction(seg: Model): number
	local h, m = seg:GetAttribute("Health"), seg:GetAttribute("MaxHealth")
	if type(h) == "number" and type(m) == "number" and m > 0 then
		return h / m
	end
	return 1
end

-- Returns the colour/material of the plank nearest the blast (for client splinters).
function BridgeDamage:onImpact(pos: Vector3): (Color3?, Enum.Material?)
	local cfg = self.ctx.config
	local reach = math.max(cfg.DentRadius, cfg.HoleRadius)
	local nearest, nearestD = nil :: BasePart?, math.huge
	local perSection: { [Model]: { { key: any, distance: number, holed: boolean } } } = {}

	for _, entry in ipairs(self.list) do
		local part, seg = entry.part, entry.segment
		if not part.Parent or sectionBusy(seg) then
			continue
		end
		local d = (part.Position - pos).Magnitude
		if d >= reach then
			continue
		end
		local st = self.planks[part]
		if st and st.holed then
			continue
		end
		if d < nearestD then
			nearest, nearestD = part, d
		end
		perSection[seg] = perSection[seg] or {}
		table.insert(perSection[seg], { key = part, distance = d, holed = false })

		-- dent
		local drop, tilt = DentMath.dent(d, if st then st.drop else 0, cfg)
		if drop > 0 then
			local s2 = self:_state(part, seg)
			s2.drop += drop
			local away = part.Position - pos
			local flat = Vector3.new(away.X, 0, away.Z)
			local axis = if flat.Magnitude > 0.05 then flat.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
			local target = (CFrame.new(-Vector3.yAxis * drop) * part.CFrame)
			target = CFrame.new(target.Position) * CFrame.fromAxisAngle(axis, math.rad(tilt) * 0.5) * target.Rotation
			pcall(moveWelded, part, target)
		end
	end

	-- holes
	for seg, candidates in pairs(perSection) do
		local keys = DentMath.pickHoles(candidates, healthFraction(seg), self.holes[seg] or 0, cfg)
		for _, part in ipairs(keys) do
			self:_knockOut(part :: BasePart, seg, pos)
		end
	end

	if nearest then
		return nearest.Color, nearest.Material
	end
	return nil, nil
end

function BridgeDamage:_knockOut(part: BasePart, seg: Model, blast: Vector3)
	local cfg = self.ctx.config
	local st = self:_state(part, seg)
	if st.holed then
		return
	end
	st.holed = true
	self.holes[seg] = (self.holes[seg] or 0) + 1
	local studs = studsOf(part)

	-- flying debris copy (only if under the cap; the hole happens either way)
	if self.debris < cfg.HoleDebrisCap then
		local ok = pcall(function()
			local model = Instance.new("Model")
			model.Name = "BlastPlank"
			local plank = part:Clone()
			for _, c in ipairs(plank:GetChildren()) do
				if c:IsA("JointInstance") or c:IsA("Constraint") or c:IsA("Attachment") then
					c:Destroy()
				end
			end
			plank.Anchored = false
			plank.CanCollide = true
			plank.CanQuery = false
			plank.CanTouch = false
			plank:SetAttribute("BridgeDeck", nil)
			plank.Parent = model
			for _, stud in ipairs(studs) do
				local sc = stud:Clone()
				for _, c in ipairs(sc:GetChildren()) do
					if c:IsA("JointInstance") or c:IsA("Constraint") then
						c:Destroy()
					end
				end
				sc.Anchored = false
				sc.CanCollide = false
				sc.CanQuery = false
				sc.CanTouch = false
				sc.Massless = true
				sc.Parent = model
				local w = Instance.new("WeldConstraint")
				w.Part0, w.Part1 = plank, sc
				w.Parent = plank
			end
			model.PrimaryPart = plank
			model.Parent = self.ctx.services.Projectiles.folder
			plank:SetNetworkOwner(nil)
			local away = plank.Position - blast
			local flat = Vector3.new(away.X, 0, away.Z)
			local dir = (if flat.Magnitude > 0.1 then flat.Unit else Vector3.xAxis) * 0.6 + Vector3.yAxis
			plank:ApplyImpulse(dir.Unit * plank.AssemblyMass * cfg.HoleDebrisSpeed)
			plank:ApplyAngularImpulse(Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * plank.AssemblyMass * 20)
			self.debris += 1
			Debris:AddItem(model, cfg.HoleDebrisLifetime)
			task.delay(cfg.HoleDebrisLifetime, function()
				self.debris -= 1
			end)
		end)
		if not ok then
			warn("[BridgeServer] blast-hole debris failed for " .. part:GetFullName())
		end
	end

	-- the hole: hide the plank and its studs, remove collision
	local function hide(p: BasePart)
		if not st.hidden[p] then
			st.hidden[p] = { transparency = p.Transparency, collide = p.CanCollide, query = p.CanQuery }
		end
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
	end
	hide(part)
	for _, stud in ipairs(studs) do
		hide(stud)
	end
end

function BridgeDamage:_restore(st: PlankState)
	local part = st.part
	if not part.Parent then
		return
	end
	for p, saved in pairs(st.hidden) do
		if p.Parent then
			p.Transparency = saved.transparency
			p.CanCollide = saved.collide
			p.CanQuery = saved.query
		end
	end
	if st.drop > 0 then
		local ref = st.ref
		local target = if ref and ref.Parent then ref.CFrame * st.rel else st.original
		pcall(moveWelded, part, target)
	end
end

-- After a successful BridgePhysics repair of `segmentName`.
function BridgeDamage:restoreSegment(segmentName: string?)
	if not segmentName then
		return
	end
	for part, st in pairs(self.planks) do
		if st.segment.Name == segmentName then
			self:_restore(st)
			self.planks[part] = nil
		end
	end
	for seg in pairs(self.holes) do
		if seg.Name == segmentName then
			self.holes[seg] = nil
		end
	end
end

-- Round start / reset. Idempotent. Call AFTER BridgePhysics.Reset.
function BridgeDamage:restoreAll()
	for _, st in pairs(self.planks) do
		self:_restore(st)
	end
	table.clear(self.planks)
	table.clear(self.holes)
end

return BridgeDamage
