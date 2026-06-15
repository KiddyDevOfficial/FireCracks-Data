--!strict
--[=[
	@module FireCrackData
	**FireCrack's Data** - a standalone, persistent, auto-replicated player
	data system for Roblox / Luau, extracted from Goling's Framework.

	A per-player reactive `Data` tree (path reads/writes + change signals)
	with a single replication `RemoteEvent` / `RemoteFunction` under
	`ReplicatedStorage/_FireCrackData`. Persistence is backed by a vendored
	[MadStudioRoblox/ProfileStore](https://github.com/MadStudioRoblox/ProfileStore)
	(session locking, periodic auto-save, template reconciliation, the
	`BindToClose` flush, and a cross-server message queue). No Wally
	dependencies - everything (including `Signal`) is bundled in-tree.

	Two ways to use it:

	1. Ergonomic factories (recommended):
	```lua
	local FireCrackData = require(ReplicatedStorage.FireCrackData)
	local DataTemplate = require(ReplicatedStorage.Shared.DataTemplate)

	-- Server
	local DataService = FireCrackData.CreateDataService({
	    Template = DataTemplate,
	    ProfileStoreIndex = "PlayerData",
	})
	DataService:Init()
	DataService:Update(player, "currency", function(c) return c + 100 end)

	-- Client
	local DataController = FireCrackData.CreateDataController({ Template = DataTemplate })
	DataController:Init()
	DataController:Start()          -- yields until first snapshot
	print(DataController:Get("currency"))
	```

	2. Raw `{ server, client }` API (camelCase), for advanced use:
	```lua
	FireCrackData.server:init({ template = DataTemplate })
	FireCrackData.server:get(player, "currency")
	FireCrackData.client:init()
	FireCrackData.client:getChangedSignal({ "settings", "musicVolume" })
	    :connect(function(volume) ... end)
	```
]=]

local Server = require(script.Server)
local Client = require(script.Client)
local Data = require(script.Data)
local Paths = require(script.Paths)
local Adapter = require(script.Adapter)

export type Server = typeof(Server)
export type Client = typeof(Client)
export type Data = Data.Data
export type Path = Data.Path
export type AnyPath = Paths.Path
export type AnyArrayPath = Paths.ArrayPath

export type DataServiceOptions<T = { [string]: any }> = Adapter.ServerOptions<T>
export type DataControllerOptions<T = { [string]: any }> = Adapter.ClientOptions<T>
export type DataServiceClass<
	T = { [string]: any },
	TPath = AnyPath,
	TArrayPath = AnyArrayPath
> = Adapter.ServerClass<T, TPath, TArrayPath>
export type DataControllerClass<
	T = { [string]: any },
	TPath = AnyPath,
	TArrayPath = AnyArrayPath
> = Adapter.ClientClass<T, TPath, TArrayPath>

return {
	-- Ergonomic factories.
	CreateDataService = Adapter.CreateService,
	CreateDataController = Adapter.CreateController,

	-- Raw package surface.
	server = Server,
	client = Client,
	Data = Data,
	Paths = Paths,
}
