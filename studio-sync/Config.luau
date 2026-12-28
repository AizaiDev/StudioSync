--!strict

--- attributePrefix names the ServerStorage attributes each game's agents read, such as
--- CloudSeekersSyncCommit, so it stays what that game's CLAUDE.md documents. tokenSetting is the
--- plugin setting that holds the game's token.
export type Game = {
	name: string,
	repository: string,
	branch: string,
	attributePrefix: string,
	tokenSetting: string,
}

export type Place = {
	label: string,
	project: string,
	game: Game,
}

export type Attributes = {
	commit: string,
	syncedAt: string,
	request: string,
	paused: string,
	changes: string,
	kept: string,
	lock: string,
	statusPrefix: string,
	seenPrefix: string,
}

const TOKEN_PREFIX = "StudioSync_Token_"

const CLOUD_SEEKERS: Game = {
	name = "CloudSeekers",
	repository = "AizaiDev/CloudSeekers",
	branch = "main",
	attributePrefix = "CloudSeekersSync",
	tokenSetting = TOKEN_PREFIX .. "AizaiDev",
}

const FLOODED: Game = {
	name = "Flooded",
	repository = "ExZeret/Flooded",
	branch = "main",
	attributePrefix = "FloodedSync",
	tokenSetting = TOKEN_PREFIX .. "ExZeret",
}

const EMBLEM_TALES: Game = {
	name = "Emblem Tales",
	repository = "EmblemTales/main",
	branch = "main",
	attributePrefix = "EmblemTalesSync",
	tokenSetting = TOKEN_PREFIX .. "EmblemTales",
}

local function AttributesFor(game: Game): Attributes
	const prefix = game.attributePrefix
	return {
		commit = `{prefix}Commit`,
		syncedAt = `{prefix}At`,
		request = `{prefix}Request`,
		paused = `{prefix}Paused`,
		changes = `{prefix}Changes`,
		kept = `{prefix}Kept`,
		lock = `{prefix}Lock`,
		statusPrefix = `{prefix}Status_`,
		seenPrefix = `{prefix}Seen_`,
	}
end

local function OwnerOf(repository: string): string
	return string.match(repository, "^[^/]+") or repository
end

return {
	NAME = "Studio Sync",
	REPOSITORY = "AizaiDev/StudioSync",
	BRANCH = "main",
	CI_WORKFLOW = "ci",
	SETTINGS = {
		tokenPrefix = TOKEN_PREFIX,
		games = "StudioSync_Games",
		autoSync = "StudioSync_AutoSync",
		showStatus = "StudioSync_ShowStatus",
		engine = "StudioSync_EngineCode",
	},
	PLUGIN_FOLDER = "studio-sync",
	LOADER_FOLDER = "studio-sync-loader",
	PLACE_LIST_FILE = "studio-sync.json",
	GAMES = { CLOUD_SEEKERS, FLOODED, EMBLEM_TALES },
	AttributesFor = AttributesFor,
	OwnerOf = OwnerOf,
	POLL_SECONDS = 5,
	RECHECK_SECONDS = 300,
	WORK_SLICE_SECONDS = 0.004,
	MAX_AUTO_DELETES = 20,
	MAX_PARALLEL_FETCHES = 6,
	FETCH_BATCH_SIZE = 200,
	MAX_LISTED_CHANGES = 60,
	LOCK_CONFIRM_SECONDS = 3,
	LOCK_STALE_SECONDS = 120,
	SEEN_STALE_SECONDS = 60,
	MATERIAL_FIRST_REFILL_SECONDS = 90,
	MATERIAL_CHECK_SECONDS = 300,
	MATERIAL_RECHECK_SECONDS = 60,
	MATERIAL_REFILL_SECONDS = 10,
	MATERIAL_REFUSED_WAIT_SECONDS = 300,
	MATERIAL_REFUSALS_BEFORE_WARNING = 3,
	ATTRIBUTE_HOST = "ServerStorage",
}
