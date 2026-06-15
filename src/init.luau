--!strict
--[=[
	FireCrack's Data - standalone persistent, auto-replicated player data
	for Roblox / Luau, extracted from Goling's Framework.

	A per-player reactive Data tree (path reads/writes + change signals)
	replicated over a single RemoteEvent/RemoteFunction. Persistence rides on
	a vendored ProfileStore: session locking, auto-save, template reconcile,
	the BindToClose flush, and a cross-server message queue. No Wally deps -
	everything, Signal included, is bundled in-tree.

	Two ways in. Ergonomic factories (recommended):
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
	DataController:Start() -- yields until the first snapshot
	print(DataController:Get("currency"))
	```

	Or the raw { server, client } API (camelCase) for advanced use:
	`FireCrackData.server:init({ template = DataTemplate })`,
	`FireCrackData.client:getChangedSignal(path):connect(...)`.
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
