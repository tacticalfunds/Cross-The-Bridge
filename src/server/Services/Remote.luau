--!strict
-- ReplicatedStorage.BridgeAction gateway. Every client request is:
--   type-checked action name -> known handler -> per-player/per-action token
--   bucket -> handler in pcall. Payloads are validated by each handler.
-- Wire format is unchanged from the existing BridgeClient:
--   client: BridgeAction:FireServer(action, payload)
--   server: BridgeAction:FireClient(player, "Notice", text) / ("Mounted", index|nil)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Core = ReplicatedStorage:WaitForChild("BridgeCore")
local Validation = require(Core:WaitForChild("Validation"))
local RateLimiter = require(Core:WaitForChild("RateLimiter"))

local Remote = {}
Remote.__index = Remote

function Remote.new(ctx: any)
	local self = setmetatable({}, Remote)
	self.ctx = ctx
	local event = ReplicatedStorage:FindFirstChild(ctx.config.RemoteName)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = ctx.config.RemoteName
		event.Parent = ReplicatedStorage
	end
	assert(event:IsA("RemoteEvent"), "BridgeAction must be a RemoteEvent")
	self.event = event :: RemoteEvent
	-- Cosmetic config the clients read (BridgeSettings isn't replicated).
	event:SetAttribute("ImpactSoundId", ctx.config.ImpactSoundId)
	event:SetAttribute("TinnitusSoundId", ctx.config.TinnitusSoundId)
	self.handlers = {} :: { [string]: (Player, any) -> () }
	self.limiter = RateLimiter.new(ctx.config.RateLimits)
	self.rejected = 0
	self.event.OnServerEvent:Connect(function(player, action, payload)
		self:_dispatch(player, action, payload)
	end)
	return self
end

function Remote:on(action: string, handler: (Player, any) -> ())
	self.handlers[action] = handler
end

function Remote:_dispatch(player: Player, action: any, payload: any)
	if not Validation.isActionName(action, self.ctx.config.MaxActionNameLength) then
		self.rejected += 1
		return
	end
	local handler = self.handlers[action]
	if not handler then
		self.rejected += 1
		return
	end
	if not self.limiter:allow(tostring(player.UserId), action, self.ctx.now()) then
		self.rejected += 1
		return
	end
	local ok, err = pcall(handler, player, payload)
	if not ok then
		warn(("[BridgeServer] %s from %s failed: %s"):format(action, player.Name, tostring(err)))
	end
end

function Remote:notice(player: Player, text: string)
	if player.Parent then
		self.event:FireClient(player, "Notice", text)
	end
end

function Remote:noticeAll(text: string)
	self.event:FireAllClients("Notice", text)
end

function Remote:mounted(player: Player, index: number?)
	if player.Parent then
		self.event:FireClient(player, "Mounted", index)
	end
end

function Remote:forget(player: Player)
	self.limiter:forget(tostring(player.UserId))
end

return Remote
