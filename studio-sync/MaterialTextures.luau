--!strict

const MaterialService = game:GetService("MaterialService")
const SerializationService = game:GetService("SerializationService")

const Config = require(script.Parent.Config)
const TexturePack = require(script.Parent.TexturePack)

const MAPS = { "RoughnessMap", "ColorMap", "NormalMap", "MetalnessMap" }

export type Attempts = { [MaterialVariant]: number }

--- waiting counts what is still blank, for a later pass. stuck names a variant whose uploads have now
--- failed Config.MATERIAL_ATTEMPTS_BEFORE_WARNING times; later passes keep trying it, after the others.
export type Pass = {
	refilled: { string },
	waiting: number,
	stuck: string?,
}

const MaterialTextures = {}

local function FirstMap(variant: MaterialVariant): string?
	for _, map in MAPS do
		-- any: the map is picked by name
		if (variant :: any)[map] ~= "" then
			return map
		end
	end
	return nil
end

local function IsBlank(variant: MaterialVariant): boolean
	return not TexturePack.IsLinked(SerializationService:SerializeInstancesAsync({ variant }))
end

local function FindBlank(attempts: Attempts): { MaterialVariant }
	const blank: { MaterialVariant } = {}
	for _, descendant in MaterialService:GetDescendants() do
		if descendant:IsA("MaterialVariant") and FirstMap(descendant) and IsBlank(descendant) then
			table.insert(blank, descendant)
		end
	end
	for variant in attempts do
		if not table.find(blank, variant) then
			attempts[variant] = nil
		end
	end
	table.sort(blank, function(a, b)
		const triedA, triedB = attempts[a] or 0, attempts[b] or 0
		return if triedA == triedB then a.Name < b.Name else triedA < triedB
	end)
	return blank
end

local function SetMapAgain(variant: MaterialVariant)
	const map = FirstMap(variant)
	if map then
		-- any: the map is picked by name
		const anyVariant = variant :: any
		const kept = anyVariant[map]
		anyVariant[map] = ""
		anyVariant[map] = kept
	end
end

--- Whether this Studio refills for the place: the lowest UserId among those that checked main lately.
function MaterialTextures.IsRefiller(
	hostAttributes: { [string]: any },
	seenPrefix: string,
	studioId: string,
	now: number
): boolean
	const own = tonumber(studioId)
	if not own then
		return true
	end
	for name, seenAt in hostAttributes do
		if string.sub(name, 1, #seenPrefix) == seenPrefix and type(seenAt) == "number" then
			const other = tonumber(string.sub(name, #seenPrefix + 1))
			if other and other < own and now - seenAt < Config.SEEN_STALE_SECONDS then
				return false
			end
		end
	end
	return true
end

--- Gives each MaterialVariant that lost its texture pack a new one, slowly enough to stay under
--- Roblox's upload limit, and ends the pass at the first upload that did not take.
function MaterialTextures.Refill(
	attempts: Attempts,
	IsStopped: () -> boolean,
	SetRefilling: (refilling: boolean) -> ()
): Pass
	const pass: Pass = { refilled = {}, waiting = 0, stuck = nil }
	const blank = FindBlank(attempts)
	SetRefilling(#blank > 0)
	for index, variant in blank do
		if IsStopped() then
			break
		end
		if variant:IsDescendantOf(MaterialService) and IsBlank(variant) then
			SetMapAgain(variant)
			task.wait(Config.MATERIAL_REFILL_SECONDS)
			if IsBlank(variant) then
				attempts[variant] = (attempts[variant] or 0) + 1
				pass.waiting = #blank - index + 1
				if attempts[variant] == Config.MATERIAL_ATTEMPTS_BEFORE_WARNING then
					pass.stuck = variant.Name
				end
				break
			end
			table.insert(pass.refilled, variant.Name)
		end
	end
	SetRefilling(pass.waiting > 0)
	return pass
end

return MaterialTextures
