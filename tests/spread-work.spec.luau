--!strict
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local failures = {}

local function check(name: string, ok: boolean, detail: string?)
	if not ok then
		table.insert(failures, name .. (if detail then " - " .. detail else ""))
	end
end

local function Load(name: string, modules: { [string]: any }, globals: { [string]: any }): any
	local path = `studio-sync/{name}.luau`
	local source = fs.readFile(path):gsub("%f[%a]const%s+", "local ")
	local parent = {}
	for moduleName in modules do
		parent[moduleName] = moduleName
	end
	local environment = table.clone(globals)
	environment.script = { Parent = parent }
	environment.require = function(moduleName: string)
		return modules[moduleName]
	end
	return luau.load(source, { debugName = path, environment = environment, injectGlobals = true })()
end

local Config = Load("Config", {}, {})
local FRAME_SECONDS = 1 / 60

do
	local clock = 0
	local waits = 0
	local TimeSlice = Load("TimeSlice", { Config = Config }, {
		os = {
			clock = function()
				return clock
			end,
		},
		task = {
			wait = function()
				waits += 1
				clock += FRAME_SECONDS
			end,
		},
	})
	local Pause = TimeSlice.New()
	Pause()
	check("work inside its share of a frame does not wait", waits == 0)
	clock += Config.WORK_SLICE_SECONDS
	Pause()
	check("work past its share waits a frame", waits == 1)
	Pause()
	check("the frame it waited does not count as work", waits == 1)
	clock += Config.WORK_SLICE_SECONDS
	Pause()
	check("each later share waits again", waits == 2)
end

do
	local hashed: { string } = {}
	local function NewScript(name: string, source: string): any
		return {
			Name = name,
			ClassName = "ModuleScript",
			Source = source,
			IsA = function(_, className: string)
				return className == "ModuleScript"
			end,
			GetAttribute = function() end,
		}
	end
	local children = { NewScript("One", "return 1"), NewScript("Two", "return 2") }
	local service = {
		GetChildren = function()
			return children
		end,
	}
	local ProjectMap = Load("ProjectMap", { Config = Config, Sha1 = {} }, {})
	local World = Load("World", {
		Sha1 = {
			GitBlob = function(source: string): string
				table.insert(hashed, source)
				return `sha of {source}`
			end,
		},
		SyncPlan = Load("SyncPlan", { Config = Config, ProjectMap = ProjectMap }, {}),
	}, {
		game = {
			GetService = function()
				return service
			end,
		},
	})

	local function ReadPlace(): { string }
		local world = World.New({ S = "ServerScriptService" })
		local blobs = {}
		for _, name in { "One", "Two" } do
			local lookup = world.Lookup({ "S", name }, { "ServerScriptService", "ModuleScript" }, {}, {})
			table.insert(blobs, lookup.sourceBlobs[1])
		end
		return blobs
	end

	local first = ReadPlace()
	check(
		"the first sync hashes every script",
		#hashed == 2 and first[1] == "sha of return 1",
		table.concat(first, ", ")
	)

	children = { NewScript("One", "return 1"), NewScript("Two", "return 2") }
	for _ = 1, 3 do
		ReadPlace()
	end
	check("a recheck hashes no script again, whichever handle Studio gives it", #hashed == 2, tostring(#hashed))

	children = { NewScript("One", "return 1"), NewScript("Two", "return 22") }
	local edited = ReadPlace()
	check(
		"an edited script is hashed again",
		#hashed == 3 and edited[2] == "sha of return 22",
		table.concat(edited, ", ")
	)

	ReadPlace()
	children = { NewScript("One", "return 1"), NewScript("Two", "return 2") }
	ReadPlace()
	check("a source the last two syncs did not see is forgotten", #hashed == 4, tostring(#hashed))
end

do
	local ProjectMap = Load("ProjectMap", { Config = Config, Sha1 = {} }, {})
	local SyncPlan = Load("SyncPlan", { Config = Config, ProjectMap = ProjectMap }, {})
	local function EntriesOf(names: { string }): any
		local mapping: any = { entries = {}, byKey = {}, services = {}, problems = {}, exclusiveContainers = {} }
		for _, name in names do
			local entry = {
				path = { "S", name },
				classes = { "ServerScriptService", "ModuleScript" },
				key = `S/{name}`,
				className = "ModuleScript",
				properties = {},
				attributes = {},
			}
			table.insert(mapping.entries, entry)
			mapping.byKey[entry.key] = entry
		end
		return mapping
	end
	local world = {
		Lookup = function()
			return {
				status = "Found",
				className = "ModuleScript",
				sourceBlobs = {},
				properties = {},
				attributes = {},
			}
		end,
		Children = function(path: { string })
			return if #path == 1 then { { name = "Leftover", className = "ModuleScript" } } else {}
		end,
	}
	local function PausesIn(desired: any, previous: any): number
		local pauses = 0
		SyncPlan.Build(desired, previous, world, function()
			pauses += 1
		end)
		return pauses
	end

	local desired = EntriesOf({ "One", "Two" })
	local later = PausesIn(desired, EntriesOf({ "One", "Two", "Gone" }))
	check("a sync can pause at every script and every removed one", later == 3, tostring(later))
	desired.exclusiveContainers = { { path = { "S" }, classes = { "ServerScriptService" } } }
	local first = PausesIn(desired, nil)
	check("a first sync can also pause while it looks for leftovers", first == 4, tostring(first))
end

if #failures > 0 then
	for _, failure in failures do
		print("FAIL " .. failure)
	end
	process.exit(1)
end
print("spread-work: ok")
