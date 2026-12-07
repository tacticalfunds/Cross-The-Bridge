-- CLI runner:  luau tests/run.luau   (from the repository root, Luau >= 0.6xx)
-- Not used inside Studio (Studio uses StudioRunner).
local TestKit = require("./TestKit")
local M = {
	Config = require("../src/shared/BridgeCore/Config"),
	RoundMachine = require("../src/shared/BridgeCore/RoundMachine"),
	Session = require("../src/shared/BridgeCore/Session"),
	CannonState = require("../src/shared/BridgeCore/CannonState"),
	Targeting = require("../src/shared/BridgeCore/Targeting"),
	Ballistics = require("../src/shared/BridgeCore/Ballistics"),
	Validation = require("../src/shared/BridgeCore/Validation"),
	RateLimiter = require("../src/shared/BridgeCore/RateLimiter"),
	Scheduler = require("../src/shared/BridgeCore/Scheduler"),
	FXMath = require("../src/shared/BridgeCore/FXMath"),
	DentMath = require("../src/shared/BridgeCore/DentMath"),
	UIFormat = require("../src/shared/BridgeUI/Format"),
	TestKit = TestKit,
}
local T = TestKit.new()
for _, name in ipairs({ "RoundMachine", "Session", "CannonState", "Targeting", "Ballistics", "Validation", "RateLimiter", "Scheduler", "FXMath", "DentMath", "UIFormat" }) do
	require("./specs/" .. name .. ".spec")(T, M)
end
local ok = T.report()
if not ok then
	error("tests failed")
end
