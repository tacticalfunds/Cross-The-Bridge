--!strict
-- Generation-guarded delayed callbacks. A job scheduled in round generation G
-- runs only if the current generation is still G when it is due; otherwise
-- it is dropped. Pure: the server pumps it with (now, currentGeneration).

local warnFn: (...any) -> () = (warn :: any) or print

local Scheduler = {}
Scheduler.__index = Scheduler

type Job = { at: number, generation: number, fn: () -> (), tag: string? }

function Scheduler.new()
	return setmetatable({ jobs = {} :: { Job } }, Scheduler)
end

function Scheduler:schedule(at: number, generation: number, fn: () -> (), tag: string?)
	table.insert(self.jobs, { at = at, generation = generation, fn = fn, tag = tag })
end

-- Runs due jobs; returns (ran, dropped) counts. Errors in jobs are isolated.
function Scheduler:pump(now: number, currentGeneration: number): (number, number)
	local ran, dropped = 0, 0
	local keep = {}
	local due = {}
	for _, job in ipairs(self.jobs) do
		if job.generation ~= currentGeneration then
			dropped += 1
		elseif now >= job.at then
			table.insert(due, job)
		else
			table.insert(keep, job)
		end
	end
	self.jobs = keep
	table.sort(due, function(a, b)
		return a.at < b.at
	end)
	for _, job in ipairs(due) do
		local ok, err = pcall(job.fn)
		if not ok then
			warnFn("[BridgeCore.Scheduler] job failed: " .. tostring(err))
		end
		ran += 1
	end
	return ran, dropped
end

function Scheduler:cancelTag(tag: string)
	local keep = {}
	for _, job in ipairs(self.jobs) do
		if job.tag ~= tag then
			table.insert(keep, job)
		end
	end
	self.jobs = keep
end

function Scheduler:cancelAll()
	self.jobs = {}
end

function Scheduler:count(): number
	return #self.jobs
end

return Scheduler
