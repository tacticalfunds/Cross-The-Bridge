--!strict
-- Cosmetic shell-impact effect, built entirely on each client (nothing is
-- replicated, nothing collides, nothing touches the bridge). BridgePhysics
-- still owns all real destruction, debris and splashes.
--
--   * fireball flash  : PointLight pulse + fire/spark ParticleEmitter bursts
--   * studded smoke   : classic grey cubes with Studs surfaces that puff out and fade
--   * wood chips      : small studded planks thrown in an arc (anchored, stepped here)
--   * camera shake    : Humanoid.CameraOffset jitter, strongest within 20 studs,
--                       none beyond 80; skipped when Reduced Motion is on
--   * boom            : Sound (id from BridgeAction attribute ImpactSoundId)
-- Uses only built-in rbxasset textures, so no paid or external assets.
-- Budget: debris scales with graphics quality and with how many impacts are live.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FXMath = require(ReplicatedStorage:WaitForChild("BridgeCore"):WaitForChild("FXMath"))

local ImpactFX = {}
ImpactFX.__index = ImpactFX

local MAX_DISTANCE = 700
local GRAVITY = 120
local CHIP_LIFE = 1.3
local SHAKE_TIME = 0.4
local SHAKE_STUDS = 0.6
local DEFAULT_SOUND = "rbxasset://sounds/collide.wav" -- swap for a free Creator Store boom via ImpactSoundId

local WOOD = {
	Color3.fromRGB(154, 106, 60),
	Color3.fromRGB(122, 80, 45),
	Color3.fromRGB(96, 62, 34),
}
local SMOKE = Color3.fromRGB(128, 122, 116)

type Chip = { part: BasePart, x: number, y: number, z: number, vx: number, vy: number, vz: number, age: number, life: number, spin: Vector3 }
type Shake = { strength: number, age: number }

local function inert(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

local function studs(p: BasePart)
	p.TopSurface = Enum.SurfaceType.Studs
	p.BottomSurface = Enum.SurfaceType.Inlet
	p.Material = Enum.Material.Plastic
end

function ImpactFX.new(remote: RemoteEvent?)
	local self = setmetatable({}, ImpactFX)
	self.remote = remote
	self.folder = Instance.new("Folder")
	self.folder.Name = "BridgeLocalFX"
	self.folder.Parent = Workspace
	self.chips = {} :: { Chip }
	self.pool = {} :: { BasePart }
	self.shakes = {} :: { Shake }
	self.live = 0
	self.rng = Random.new()
	self.shaking = false
	RunService.RenderStepped:Connect(function(dt)
		self:_step(math.min(dt, 0.1))
	end)
	return self
end

local function quality(): number
	local ok, level = pcall(function()
		return UserSettings().GameSettings.SavedQualityLevel.Value
	end)
	if ok and type(level) == "number" and level > 0 then
		return level
	end
	return 10 -- "Automatic" reports 0: assume full
end

local function reducedMotion(): boolean
	local ok, on = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and on == true
end

function ImpactFX:_chipPart(): BasePart
	local p = table.remove(self.pool)
	if p then
		p.Transparency = 0
		return p
	end
	local part = Instance.new("Part")
	part.Name = "WoodChip"
	part.Size = Vector3.new(0.5, 0.4, 1.6)
	inert(part)
	studs(part)
	part.Material = Enum.Material.Wood
	return part
end

function ImpactFX:_flash(pos: Vector3, radius: number)
	local holder = Instance.new("Part")
	holder.Name = "ImpactFlash"
	holder.Transparency = 1
	holder.Size = Vector3.new(1, 1, 1)
	inert(holder)
	holder.Position = pos + Vector3.new(0, 1.5, 0)
	holder.Parent = self.folder

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 80)
	light.Range = math.clamp(radius * 2, 12, 40)
	light.Brightness = 7
	light.Shadows = false
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { Brightness = 0 }):Play()

	local function emitter(props: { [string]: any }, count: number)
		local e = Instance.new("ParticleEmitter")
		e.Enabled = false
		e.LockedToPart = false
		for k, v in pairs(props) do
			(e :: any)[k] = v
		end
		e.Parent = holder
		e:Emit(count)
	end
	local q = quality() / 10
	emitter({
		Texture = "rbxasset://textures/particles/fire_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(240, 110, 40)),
		LightEmission = 0.8,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 7) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.25, 0.45),
		Speed = NumberRange.new(10, 22),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 6,
	}, math.floor(22 * q) + 6)
	emitter({
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 90)),
		LightEmission = 1,
		Size = NumberSequence.new(0.35),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(25, 45),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top,
		Acceleration = Vector3.new(0, -GRAVITY, 0),
	}, math.floor(30 * q) + 6)
	emitter({
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(150, 144, 136), Color3.fromRGB(90, 86, 82)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 11) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(60, 60),
		EmissionDirection = Enum.NormalId.Top,
		RotSpeed = NumberRange.new(-40, 40),
		Rotation = NumberRange.new(0, 360),
	}, math.floor(12 * q) + 4)

	local soundId = if self.remote then self.remote:GetAttribute("ImpactSoundId") else nil
	local sound = Instance.new("Sound")
	sound.SoundId = if type(soundId) == "string" and soundId ~= "" then soundId else DEFAULT_SOUND
	sound.Volume = 0.9
	sound.PlaybackSpeed = 0.55 + self.rng:NextNumber() * 0.15 -- low and heavy
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 20
	sound.RollOffMaxDistance = 400
	sound.Parent = holder
	sound:Play()

	task.delay(2.6, function()
		holder:Destroy()
	end)
end

-- Classic studded grey cubes that puff outward, grow and fade.
function ImpactFX:_puffs(pos: Vector3, count: number)
	for i = 1, count do
		local p = Instance.new("Part")
		p.Name = "StudPuff"
		local s = 1.6 + self.rng:NextNumber() * 1.4
		p.Size = Vector3.new(s, s, s)
		p.Color = SMOKE
		inert(p)
		studs(p)
		local a = (i / count) * 2 * math.pi
		local dir = Vector3.new(math.cos(a), 0.6 + self.rng:NextNumber() * 0.6, math.sin(a))
		p.CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)) * CFrame.Angles(self.rng:NextNumber() * 6, self.rng:NextNumber() * 6, 0)
		p.Parent = self.folder
		local goal = CFrame.new(pos + dir * (5 + self.rng:NextNumber() * 4) + Vector3.new(0, 2, 0))
			* CFrame.Angles(self.rng:NextNumber() * 6, self.rng:NextNumber() * 6, 0)
		TweenService:Create(p, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = goal,
			Size = p.Size * 2.2,
			Transparency = 1,
		}):Play()
		task.delay(0.95, function()
			p:Destroy()
		end)
	end
end

function ImpactFX:_chips(pos: Vector3, count: number)
	for i = 1, count do
		local part = self:_chipPart()
		part.Color = WOOD[self.rng:NextInteger(1, #WOOD)]
		local vx, vy, vz = FXMath.debrisVelocity(i, count, 26, 42, self.rng:NextNumber())
		part.CFrame = CFrame.new(pos + Vector3.new(0, 1, 0))
		part.Parent = self.folder
		table.insert(self.chips, {
			part = part,
			x = pos.X,
			y = pos.Y + 1,
			z = pos.Z,
			vx = vx,
			vy = vy,
			vz = vz,
			age = 0,
			life = CHIP_LIFE * (0.8 + self.rng:NextNumber() * 0.4),
			spin = Vector3.new(self.rng:NextNumber() * 14 - 7, self.rng:NextNumber() * 14 - 7, self.rng:NextNumber() * 14 - 7),
		})
	end
end

function ImpactFX:_step(dt: number)
	-- wood chips
	if #self.chips > 0 then
		local keep = {}
		for _, c in ipairs(self.chips) do
			c.age += dt
			if c.age >= c.life then
				c.part.Parent = nil
				if #self.pool < 64 then
					table.insert(self.pool, c.part)
				else
					c.part:Destroy()
				end
			else
				c.x, c.y, c.z, c.vx, c.vy, c.vz = FXMath.step(c.x, c.y, c.z, c.vx, c.vy, c.vz, GRAVITY, dt)
				local t = c.age
				c.part.CFrame = CFrame.new(c.x, c.y, c.z) * CFrame.Angles(c.spin.X * t, c.spin.Y * t, c.spin.Z * t)
				c.part.Transparency = math.clamp((c.age - (c.life - 0.3)) / 0.3, 0, 1)
				table.insert(keep, c)
			end
		end
		self.chips = keep
	end

	-- camera shake via CameraOffset (only touched while shaking)
	local char = Players.LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if #self.shakes > 0 then
		local x, y = 0, 0
		local keep = {}
		for _, s in ipairs(self.shakes) do
			s.age += dt
			local sx, sy = FXMath.shakeOffset(s.strength, s.age, SHAKE_TIME, SHAKE_STUDS, self.rng:NextNumber() * 2 - 1, self.rng:NextNumber() * 2 - 1)
			x += sx
			y += sy
			if s.age < SHAKE_TIME then
				table.insert(keep, s)
			end
		end
		self.shakes = keep
		if hum then
			hum.CameraOffset = Vector3.new(math.clamp(x, -1, 1), math.clamp(y, -1, 1), 0)
			self.shaking = true
		end
	elseif self.shaking then
		self.shaking = false
		if hum then
			hum.CameraOffset = Vector3.zero
		end
	end
end

function ImpactFX:play(pos: Vector3, radius: number?)
	if typeof(pos) ~= "Vector3" or pos ~= pos then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera and (camera.CFrame.Position - pos).Magnitude > MAX_DISTANCE then
		return
	end
	local r = if type(radius) == "number" and radius == radius then math.clamp(radius, 4, 40) else 16
	self.live += 1
	task.delay(1.5, function()
		self.live -= 1
	end)
	local q = quality()
	self:_flash(pos, r)
	self:_puffs(pos, FXMath.debrisCount(7, q, self.live - 1))
	self:_chips(pos, FXMath.debrisCount(12, q, self.live - 1))

	local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not reducedMotion() then
		local strength = FXMath.shakeStrength((root.Position - pos).Magnitude, 20, 80)
		if strength > 0 then
			table.insert(self.shakes, { strength = strength, age = 0 })
		end
	end
end

return ImpactFX
