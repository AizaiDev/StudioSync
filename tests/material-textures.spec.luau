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

local function Load(name: string, environment: { [string]: any }): any
	local path = `studio-sync/{name}.luau`
	local source = fs.readFile(path):gsub("%f[%a]const%s+", "local ")
	return luau.load(source, { debugName = path, environment = environment, injectGlobals = true })()
end

local function FromHex(hex: string): buffer
	local bytes = hex:gsub("%x%x", function(pair)
		return string.char(tonumber(pair, 16) :: number)
	end)
	return buffer.fromstring(bytes)
end

-- Cut from what Studio's SerializationService wrote on 2026-12-22 for one MaterialVariant.
local LINKED =
	"3c726f626c6f782189ff0d0a1a0a0000010000000100000000000000000000004d455441240000002200000000000000f01301000000120000004578706c696369744175746f4a6f696e7473040000007472756553535452110000001c0000000000000050000000000105000a0200500000000000494e5354220000002000000000000000f011000000000f0000004d6174657269616c56617269616e7400010000000000000050524f50180000001600000000000000f0070000000009000000416c7068614d6f6465120000000350524f504d0000004b00000000000000f03c0000000012000000546578747572655061636b436f6e74656e742200000002010000001c000000726278617373657469643a2f2f313231323733333333313530393339000000000000000050524e540e0000000d00000000000000d000010000000000000000000001454e44000000000009000000000000003c2f726f626c6f783e"
local BLANK =
	"3c726f626c6f782189ff0d0a1a0a0000010000000100000000000000000000004d455441240000002200000000000000f01301000000120000004578706c696369744175746f4a6f696e7473040000007472756553535452110000001c0000000000000050000000000105000a0200500000000000494e5354220000002000000000000000f011000000000f0000004d6174657269616c56617269616e7400010000000000000050524f50290000002c00000000000000f00d0000000013000000526f7567686e6573734d6170436f6e74656e74221c0003020050000000000050524f50280000002b00000000000000f00c0000000012000000546578747572655061636b436f6e74656e74221b0003020050000000000050524e540e0000000d00000000000000d000010000000000000000000001454e44000000000009000000000000003c2f726f626c6f783e"

local Config = Load("Config", {})
local TexturePack = Load("TexturePack", {})

check("a pack id reads as linked", TexturePack.IsLinked(FromHex(LINKED)) == true)
check("an empty pack reads as not linked", TexturePack.IsLinked(FromHex(BLANK)) == false)
do
	local renamed = LINKED:gsub("546578747572655061636b", "546578747572655061636c")
	check("a file without the property is an error, not a blank", not pcall(TexturePack.IsLinked, FromHex(renamed)))
end

local function NewVariant(name: string, fields: { [string]: any }): any
	local values: { [string]: any } = {
		Name = name,
		RoughnessMap = "",
		ColorMap = "",
		NormalMap = "",
		MetalnessMap = "",
		blank = true,
		refuses = 0,
		writes = {},
	}
	for key, value in fields do
		values[key] = value
	end
	return setmetatable({}, {
		__index = function(_, key)
			if key == "IsA" then
				return function(_, className)
					return className == "MaterialVariant"
				end
			elseif key == "IsDescendantOf" then
				return function()
					return true
				end
			end
			return values[key]
		end,
		__newindex = function(_, key, value)
			values[key] = value
			if not key:match("Map$") then
				return
			end
			table.insert(values.writes, `{key}={value}`)
			if value ~= "" and values.refuses == 0 then
				values.blank = false
			elseif value ~= "" then
				values.refuses -= 1
			end
		end,
	})
end

local function World(variants: { any }): any
	local waits: { number } = {}
	local module = Load("MaterialTextures", {
		script = { Parent = { Config = "Config", TexturePack = "TexturePack" } },
		require = function(name: string)
			return if name == "Config"
				then Config
				else {
					IsLinked = function(variant)
						return not variant.blank
					end,
				}
		end,
		game = {
			GetService = function(_, name)
				return if name == "MaterialService"
					then {
						GetDescendants = function()
							return variants
						end,
					}
					else {
						SerializeInstancesAsync = function(_, instances)
							return instances[1]
						end,
					}
			end,
		},
		task = {
			wait = function(seconds)
				table.insert(waits, seconds)
			end,
		},
	})
	local shown: { boolean } = {}
	local attempts = {}
	return {
		module = module,
		waits = waits,
		shown = shown,
		Refill = function(stopAfter: number?)
			return module.Refill(attempts, function()
				return stopAfter ~= nil and #waits >= stopAfter
			end, function(refilling)
				table.insert(shown, refilling)
			end)
		end,
	}
end

do
	local lost = NewVariant("Metal", { RoughnessMap = "r", ColorMap = "c" })
	local colorOnly = NewVariant("WallBrick", { ColorMap = "c" })
	local fine = NewVariant("Moss", { RoughnessMap = "r", blank = false })
	local mapless = NewVariant("Plain", {})
	local world = World({ colorOnly, fine, lost, mapless })
	local pass = world.Refill()
	check("every blank variant is refilled", table.concat(pass.refilled, ",") == "Metal,WallBrick")
	check("the map comes back as it was", table.concat(lost.writes, ",") == "RoughnessMap=,RoughnessMap=r")
	check("a variant with no roughness map uses its color map", colorOnly.ColorMap == "c" and #colorOnly.writes == 2)
	check("a linked variant is not touched", #fine.writes == 0)
	check("a variant with no maps is not touched", #mapless.writes == 0)
	check(
		"uploads are spaced out",
		#world.waits == 2 and world.waits[1] == Config.MATERIAL_REFILL_SECONDS and pass.waiting == 0
	)
	check("the status shows while it refills and clears after", world.shown[1] == true and world.shown[2] == false)
	check("nothing blank means nothing written", #world.Refill().refilled == 0 and #world.waits == 2)
end

do
	local first = NewVariant("A", { RoughnessMap = "r", refuses = 100 })
	local second = NewVariant("B", { RoughnessMap = "r" })
	local third = NewVariant("C", { RoughnessMap = "r" })
	local world = World({ first, second, third })
	local pass = world.Refill()
	check("a refused upload ends the pass", #pass.refilled == 0 and pass.waiting == 3 and #second.writes == 0)
	check("a refused variant keeps its map", first.RoughnessMap == "r")
	check("the status stays while something is blank", world.shown[#world.shown] == true)
	pass = world.Refill()
	check(
		"the next pass tries the others before the refused one",
		table.concat(pass.refilled, ",") == "B,C" and pass.waiting == 1 and pass.stuck == nil
	)
	pass = world.Refill()
	check("a variant refused again and again is named once", pass.stuck == "A", tostring(pass.stuck))
	check("and only once", world.Refill().stuck == nil)
end

do
	local world = World({
		NewVariant("A", { RoughnessMap = "r" }),
		NewVariant("B", { RoughnessMap = "r" }),
	})
	check("a stopped plugin writes nothing more", #world.Refill(1).refilled == 1)
end

do
	local IsRefiller = World({}).module.IsRefiller
	local now = 1000
	local seen = { Seen_20 = now, Seen_30 = now - 5, Other_1 = now }
	check("the lowest UserId refills", IsRefiller(seen, "Seen_", "20", now))
	check("a higher UserId leaves it alone", not IsRefiller(seen, "Seen_", "30", now))
	check(
		"a Studio not seen lately does not hold it back",
		IsRefiller({ Seen_20 = now - Config.SEEN_STALE_SECONDS, Seen_30 = now }, "Seen_", "30", now)
	)
	check("a Studio with no player refills", IsRefiller(seen, "Seen_", "Local", now))
end

if #failures > 0 then
	for _, failure in failures do
		print("FAIL " .. failure)
	end
	process.exit(1)
end
print("material-textures: ok")
