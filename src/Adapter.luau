--!strict
--[=[
	@module Adapter
	Ergonomic factories that wrap the raw `{ server, client }` Data package
	into ready-to-use objects with PascalCase methods and lifecycle hooks.

	  * `CreateDataService(options)`    - server object. Call `:Init()` once
	    on the server (boots `server:init(...)`), then use `:Get` / `:Set` /
	    `:Update` / change signals.
	  * `CreateDataController(options)` - client object. Call `:Init()` then
	    `:Start()` on the client (`:Start` yields until the server pushes the
	    first snapshot).

	Unlike the framework this was extracted from, these factories have **no
	loader dependency** - the returned tables are plain objects you drive
	yourself (or register with any loader). `Name` / `Dependencies` are kept
	on the table purely as metadata for loaders that look for them.

	`CreateDataService<T>` / `CreateDataController<T>` take a template type
	`T` (usually `DataTemplate.DataTemplate`) so `:Get` / `:Update` path
	arguments autocomplete from your schema.
]=]

local RunService = game:GetService("RunService")

local Server = require(script.Parent.Server)
local Client = require(script.Parent.Client)
local Paths = require(script.Parent.Paths)

local Adapter = {}

export type AnyPath = Paths.Path
export type AnyArrayPath = Paths.ArrayPath

export type ServerOptions<T = { [string]: any }> = {
	Name: string?,
	Dependencies: { string }?,
	Template: T,
	ProfileStoreIndex: string?,
	ProfileStoreDataPrefix: string?,
	UseMock: boolean?,
	ViewedUserId: number?,
	OverriddenUserId: number?,
	DontSave: boolean?,
	ResetData: boolean?,
	OnPlayerInit: ((self: any, player: Player, data: T) -> ())?,
}

export type ClientOptions<T = { [string]: any }> = {
	Name: string?,
	Dependencies: { string }?,
	-- Pass the same table as the server `Template` so `T` is inferred.
	Template: T?,
}

export type ServerClass<T = { [string]: any }, TPath = AnyPath, TArrayPath = AnyArrayPath> = {
	Name: string,
	Dependencies: { string },
	Init: (self: ServerClass<T, TPath, TArrayPath>) -> (),
	Server: (self: ServerClass<T, TPath, TArrayPath>) -> any,
	WaitForData: (self: ServerClass<T, TPath, TArrayPath>, player: Player) -> any,
	HasProfile: (self: ServerClass<T, TPath, TArrayPath>, player: Player) -> boolean,
	GetProfile: (self: ServerClass<T, TPath, TArrayPath>, player: Player) -> any,
	Get: (self: ServerClass<T, TPath, TArrayPath>, player: Player, path: TPath?) -> any,
	Set: (
		self: ServerClass<T, TPath, TArrayPath>,
		player: Player,
		path: TPath,
		value: any,
		dontReplicate: boolean?
	) -> (),
	Update: (
		self: ServerClass<T, TPath, TArrayPath>,
		player: Player,
		path: TPath,
		callback: (prev: any) -> any,
		dontReplicate: boolean?
	) -> any,
	ArrayInsert: (
		self: ServerClass<T, TPath, TArrayPath>,
		player: Player,
		path: TArrayPath,
		value: any,
		index: number?,
		dontReplicate: boolean?
	) -> (),
	ArrayRemove: (
		self: ServerClass<T, TPath, TArrayPath>,
		player: Player,
		path: TArrayPath,
		index: number,
		dontReplicate: boolean?
	) -> any,
	GetChangedSignal: (self: ServerClass<T, TPath, TArrayPath>, player: Player, path: TPath) -> any,
	GetIndexChangedSignal: (self: ServerClass<T, TPath, TArrayPath>, player: Player, path: TPath) -> any,
	GetArrayInsertedSignal: (self: ServerClass<T, TPath, TArrayPath>, player: Player, path: TArrayPath) -> any,
	GetArrayRemovedSignal: (self: ServerClass<T, TPath, TArrayPath>, player: Player, path: TArrayPath) -> any,
	AddGlobalCallback: (
		self: ServerClass<T, TPath, TArrayPath>,
		key: string,
		callback: (player: Player, data: { any }) -> boolean?
	) -> any,
	SendGlobalMessage: (
		self: ServerClass<T, TPath, TArrayPath>,
		key: string,
		userId: number | string,
		data: { any }
	) -> boolean,
	AddPlayerRemovingCallback: (
		self: ServerClass<T, TPath, TArrayPath>,
		fn: (player: Player, data: T) -> ()
	) -> () -> (),
	ResetData: (self: ServerClass<T, TPath, TArrayPath>, player: Player) -> (),
}

export type ClientClass<T = { [string]: any }, TPath = AnyPath, TArrayPath = AnyArrayPath> = {
	Name: string,
	Dependencies: { string },
	Init: (self: ClientClass<T, TPath, TArrayPath>) -> (),
	Start: (self: ClientClass<T, TPath, TArrayPath>) -> (),
	Client: (self: ClientClass<T, TPath, TArrayPath>) -> any,
	WaitForData: (self: ClientClass<T, TPath, TArrayPath>) -> any,
	Get: (self: ClientClass<T, TPath, TArrayPath>, path: TPath?) -> any,
	Set: (self: ClientClass<T, TPath, TArrayPath>, path: TPath, value: any) -> (),
	Update: (
		self: ClientClass<T, TPath, TArrayPath>,
		path: TPath,
		callback: (prev: any) -> any
	) -> any,
	ArrayInsert: (
		self: ClientClass<T, TPath, TArrayPath>,
		path: TArrayPath,
		value: any,
		index: number?
	) -> (),
	ArrayRemove: (self: ClientClass<T, TPath, TArrayPath>, path: TArrayPath, index: number) -> any,
	Fetch: (self: ClientClass<T, TPath, TArrayPath>, path: TPath?, dontSet: boolean?) -> any,
	GetChangedSignal: (self: ClientClass<T, TPath, TArrayPath>, path: TPath) -> any,
	GetIndexChangedSignal: (self: ClientClass<T, TPath, TArrayPath>, path: TPath) -> any,
	GetArrayInsertedSignal: (self: ClientClass<T, TPath, TArrayPath>, path: TArrayPath) -> any,
	GetArrayRemovedSignal: (self: ClientClass<T, TPath, TArrayPath>, path: TArrayPath) -> any,
}

function Adapter.CreateService<T, TPath, TArrayPath>(options: ServerOptions<T>): ServerClass<T, TPath, TArrayPath>
	assert(type(options) == "table", "CreateDataService: options table is required")
	assert(type(options.Template) == "table", "CreateDataService: `Template` (table) is required")

	-- Plain object (no loader identity stamping); `any` view so the method
	-- definitions and private `_server` field stay strict-clean.
	local def: any = {
		Name = options.Name or "DataService",
		Dependencies = options.Dependencies or {},
		_server = nil,
	}

	function def:Init()
		if not RunService:IsServer() then
			return
		end

		local server = Server
		self._server = server

		if options.OnPlayerInit then
			(server :: any).onPlayerInit = function(_self, player, data)
				options.OnPlayerInit(self, player, data)
			end
		end

		server:init({
			template = options.Template,
			useMock = options.UseMock,
			viewedUserId = options.ViewedUserId,
			overridenUserId = options.OverriddenUserId,
			dontSave = options.DontSave,
			resetData = options.ResetData,
			profileStoreIndex = options.ProfileStoreIndex,
			profileStoreDataPrefix = options.ProfileStoreDataPrefix,
		})
	end

	function def:Server()
		return self._server
	end

	function def:WaitForData(player: Player)
		return self._server:waitForData(player)
	end

	function def:HasProfile(player: Player): boolean
		return self._server:hasProfile(player)
	end

	function def:GetProfile(player: Player)
		return self._server:getProfile(player)
	end

	function def:Get(player: Player, path: TPath?)
		return self._server:get(player, path)
	end

	function def:Set(player: Player, path: TPath, value: any, dontReplicate: boolean?)
		return self._server:set(player, path, value, dontReplicate)
	end

	function def:Update(player: Player, path: TPath, callback: (prev: any) -> any, dontReplicate: boolean?)
		return self._server:update(player, path, callback, dontReplicate)
	end

	function def:ArrayInsert(player: Player, path: TArrayPath, value: any, index: number?, dontReplicate: boolean?)
		return self._server:arrayInsert(player, path, value, index, dontReplicate)
	end

	function def:ArrayRemove(player: Player, path: TArrayPath, index: number, dontReplicate: boolean?)
		return self._server:arrayRemove(player, path, index, dontReplicate)
	end

	function def:GetChangedSignal(player: Player, path: TPath)
		return self._server:getChangedSignal(player, path)
	end

	function def:GetIndexChangedSignal(player: Player, path: TPath)
		return self._server:getIndexChangedSignal(player, path)
	end

	function def:GetArrayInsertedSignal(player: Player, path: TArrayPath)
		return self._server:getArrayInsertedSignal(player, path)
	end

	function def:GetArrayRemovedSignal(player: Player, path: TArrayPath)
		return self._server:getArrayRemovedSignal(player, path)
	end

	function def:AddGlobalCallback(key: string, callback: (player: Player, data: { any }) -> boolean?)
		return self._server:addGlobalCallback(key, callback)
	end

	function def:SendGlobalMessage(key: string, userId: number | string, data: { any }): boolean
		return self._server:sendGlobalMessage(key, userId, data)
	end

	function def:AddPlayerRemovingCallback(fn: (player: Player, data: T) -> ()): () -> ()
		return self._server:addPlayerRemovingCallback(fn)
	end

	function def:ResetData(player: Player)
		return self._server:resetData(player)
	end

	return def :: ServerClass<T, TPath, TArrayPath>
end

function Adapter.CreateController<T, TPath, TArrayPath>(
	options: ClientOptions<T>?
): ClientClass<T, TPath, TArrayPath>
	local opts: ClientOptions<T> = options or {}

	local def: any = {
		Name = opts.Name or "DataController",
		Dependencies = opts.Dependencies or {},
		_client = nil,
	}

	function def:Init()
		if not RunService:IsClient() then
			return
		end
		local client = Client
		self._client = client
		client:bind()
	end

	function def:Start()
		if not RunService:IsClient() then
			return
		end
		self._client:init()
	end

	function def:Client()
		return self._client
	end

	function def:WaitForData()
		return self._client:waitForData()
	end

	function def:Get(path: TPath?)
		return self._client:get(path)
	end

	function def:Set(path: TPath, value: any)
		return self._client:set(path, value)
	end

	function def:Update(path: TPath, callback: (prev: any) -> any)
		return self._client:update(path, callback)
	end

	function def:ArrayInsert(path: TArrayPath, value: any, index: number?)
		return self._client:arrayInsert(path, value, index)
	end

	function def:ArrayRemove(path: TArrayPath, index: number)
		return self._client:arrayRemove(path, index)
	end

	function def:Fetch(path: TPath?, dontSet: boolean?)
		return self._client:fetch(path, dontSet)
	end

	function def:GetChangedSignal(path: TPath)
		return self._client:getChangedSignal(path)
	end

	function def:GetIndexChangedSignal(path: TPath)
		return self._client:getIndexChangedSignal(path)
	end

	function def:GetArrayInsertedSignal(path: TArrayPath)
		return self._client:getArrayInsertedSignal(path)
	end

	function def:GetArrayRemovedSignal(path: TArrayPath)
		return self._client:getArrayRemovedSignal(path)
	end

	return def :: ClientClass<T, TPath, TArrayPath>
end

return Adapter
