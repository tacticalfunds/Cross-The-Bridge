-- Studio runner. In the command bar (Edit or Run mode):
--   require(game.ServerStorage.BridgeTests.StudioRunner)()
local ReplicatedStorage = game:GetService("ReplicatedStorage")

return function(): boolean
	local Core = ReplicatedStorage:WaitForChild("BridgeCore")
	local UI = ReplicatedStorage:WaitForChild("BridgeUI")
	local TestKit = require(script.Parent.TestKit)
	local M = { TestKit = TestKit, UIFormat = require(UI.Format) }
	for _, name in ipairs({ "Config", "RoundMachine", "Session", "CannonState", "Targeting", "Ballistics", "Validation", "RateLimiter", "Scheduler", "FXMath", "DentMath" }) do
		M[name] = require(Core[name])
	end
	local T = TestKit.new()
	for _, spec in ipairs(script.Parent.specs:GetChildren()) do
		if spec:IsA("ModuleScript") then
			require(spec)(T, M)
		end
	end
	return T.report()
end
