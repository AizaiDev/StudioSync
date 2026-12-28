--!strict

const Config = require(script.Parent.Config)

const TimeSlice = {}

--- A function for long work to call between steps: it waits a frame each time the work since the last
--- wait has used up its share of one.
function TimeSlice.New(): () -> ()
	local startedAt = os.clock()
	return function()
		if os.clock() - startedAt >= Config.WORK_SLICE_SECONDS then
			task.wait()
			startedAt = os.clock()
		end
	end
end

return TimeSlice
