--!strict
-- Input validation for untrusted client payloads. Pure (no Roblox globals);
-- the server additionally checks typeof(v) == "Vector3" before calling.

local Validation = {}

function Validation.isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Returns x, y, z if v looks like a finite vector within maxCoordinate, else nil + reason.
function Validation.readVector(v: any, maxCoordinate: number): (number?, number?, number?, string?)
	if v == nil then
		return nil, nil, nil, "Missing"
	end
	local t = type(v)
	if t ~= "table" and t ~= "userdata" and t ~= "vector" then
		return nil, nil, nil, "NotVector"
	end
	local ok, x, y, z = pcall(function()
		return v.X, v.Y, v.Z
	end)
	if not ok then
		return nil, nil, nil, "NotVector"
	end
	if not (Validation.isFiniteNumber(x) and Validation.isFiniteNumber(y) and Validation.isFiniteNumber(z)) then
		return nil, nil, nil, "NonFinite"
	end
	if math.abs(x) > maxCoordinate or math.abs(y) > maxCoordinate or math.abs(z) > maxCoordinate then
		return nil, nil, nil, "TooLarge"
	end
	return x, y, z, nil
end

function Validation.distance(a: any, b: any): number
	local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

export type Bounds = { minX: number, minY: number, minZ: number, maxX: number, maxY: number, maxZ: number }

-- Validates an aim point: finite, bounded, within range of origin and inside padded bounds.
function Validation.validateAim(
	v: any,
	origin: any,
	maxRange: number,
	bounds: Bounds?,
	padding: number,
	maxCoordinate: number
): (boolean, string?)
	local x, y, z, reason = Validation.readVector(v, maxCoordinate)
	if x == nil then
		return false, reason
	end
	local p = { X = x :: number, Y = y :: number, Z = z :: number }
	if Validation.distance(p, origin) > maxRange then
		return false, "OutOfRange"
	end
	if bounds then
		if
			p.X < bounds.minX - padding
			or p.X > bounds.maxX + padding
			or p.Y < bounds.minY - padding
			or p.Y > bounds.maxY + padding
			or p.Z < bounds.minZ - padding
			or p.Z > bounds.maxZ + padding
		then
			return false, "OutOfBounds"
		end
	end
	return true, nil
end

function Validation.isActionName(action: any, maxLength: number): boolean
	return type(action) == "string" and #action > 0 and #action <= maxLength
end

return Validation
