-- Minimal test harness usable from Studio and from the luau CLI.
local TestKit = {}

function TestKit.new()
	local T = { passed = 0, failed = 0, failures = {}, prefix = "" }

	function T.describe(name: string, fn: () -> ())
		local saved = T.prefix
		T.prefix = saved .. name .. " > "
		fn()
		T.prefix = saved
	end

	function T.it(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			T.passed += 1
		else
			T.failed += 1
			table.insert(T.failures, T.prefix .. name .. ": " .. tostring(err))
		end
	end

	function T.eq(actual: any, expected: any, msg: string?)
		if actual ~= expected then
			error(("%sexpected %s, got %s"):format(msg and (msg .. ": ") or "", tostring(expected), tostring(actual)), 2)
		end
	end

	function T.ok(value: any, msg: string?)
		if not value then
			error(msg or "expected truthy", 2)
		end
	end

	function T.near(actual: number, expected: number, eps: number?, msg: string?)
		if math.abs(actual - expected) > (eps or 1e-6) then
			error(("%sexpected ~%s, got %s"):format(msg and (msg .. ": ") or "", tostring(expected), tostring(actual)), 2)
		end
	end

	function T.report(): boolean
		for _, f in ipairs(T.failures) do
			print("FAIL " .. f)
		end
		print(("BridgeCore tests: %d passed, %d failed"):format(T.passed, T.failed))
		return T.failed == 0
	end

	return T
end

-- Deterministic RNG for tests (LCG), returns [0,1).
function TestKit.rng(seed: number): () -> number
	local state = seed
	return function()
		state = (state * 1103515245 + 12345) % 2147483648
		return state / 2147483648
	end
end

function TestKit.v(x: number, y: number, z: number)
	return { X = x, Y = y, Z = z }
end

return TestKit
