--!strict
--[=[
	Persistence adapter that backs the DataService with the vendored
	ProfileStore (sitting beside this file). Data.Server only touches a tiny
	surface, so this maps it onto ProfileStore sessions:

		openStore(name, useMock, template) -> Store
		load(store, key, template, mode, dontSave?, cancel?) -> Profile?
		removeKey(store, key)
		sendMessage(store, key, message) -> boolean

	Each profile exposes Data, OnSessionEnd (a framework Signal), :AddUserId,
	:Reconcile, :EndSession, plus :setMessageHandler so the server can bridge
	ProfileStore's cross-server message queue to addGlobalCallback.
	ProfileStore handles session locking, auto-save, template reconcile, and
	the BindToClose flush.
]=]

local RunService = game:GetService("RunService")

local Signal = require(script.Parent.Signal)

local Profile = {}
Profile.__index = Profile

export type Mode = "session" | "view"

export type Store = {
	_ps: any,
	_useMock: boolean,
}

export type Profile = typeof(setmetatable(
	{} :: {
		Data: any,
		OnSessionEnd: Signal.Signal<>,
		_profile: any,
		_isView: boolean,
		_ended: boolean,
	},
	Profile
))

-- ProfileStore is server-only and self-initialises a Heartbeat/BindToClose
-- loop on require, so pull it in lazily from the server-only `openStore`.
local ProfileStore: any = nil

local function requireProfileStore(): any
	if not ProfileStore then
		ProfileStore = require(script.Parent.ProfileStore) :: any
	end
	return ProfileStore
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- ProfileStore.Mock mirrors every store method against an in-memory DataStore
-- - what we want when useMock is set (Studio with API access off). Its
-- StartSessionAsync ignores params, but mock sessions never conflict so the
-- Cancel guard is real-store only.
local function realmOf(store: Store): any
	return if store._useMock then store._ps.Mock else store._ps
end

local function wrap(psProfile: any, isView: boolean, template: any): Profile
	local data = if psProfile ~= nil then psProfile.Data else deepCopy(template)

	local self: Profile = setmetatable({
		Data = data,
		OnSessionEnd = Signal.new(),
		_profile = psProfile,
		_isView = isView,
		_ended = false,
	}, Profile) :: any

	if psProfile ~= nil and not isView then
		psProfile.OnSessionEnd:Connect(function()
			if self._ended then
				return
			end
			self._ended = true
			self.OnSessionEnd:fire()
		end)
	end

	return self
end

-- Build a ProfileStore for `name`. The template binds here because
-- ProfileStore reconciles Profile.Data against it.
function Profile.openStore(name: string, useMock: boolean, template: any): Store
	assert(RunService:IsServer(), "DataService.Profile can only open a store on the server")
	assert(type(template) == "table", "DataService.Profile.openStore: template table is required")
	local PS = requireProfileStore()
	return {
		_ps = PS.New(name, template),
		_useMock = useMock == true,
	}
end

-- Start a ProfileStore session (mode "session") or load a read-only snapshot
-- (mode "view"). Session mode returns nil only when the session couldn't
-- start (e.g. the cancel guard fired because the player left). View mode
-- never blocks another server and never saves; with no saved data yet it
-- hands back an in-memory, template-shaped snapshot.
function Profile.load(
	store: Store,
	key: string,
	template: any,
	mode: Mode,
	_dontSave: boolean?,
	cancel: (() -> boolean)?
): Profile?
	local realm = realmOf(store)

	if mode == "view" then
		local psProfile = realm:GetAsync(key)
		return wrap(psProfile, true, template)
	end

	local psProfile
	if store._useMock then
		psProfile = realm:StartSessionAsync(key)
	else
		psProfile = realm:StartSessionAsync(key, { Cancel = cancel })
	end

	if psProfile == nil then
		return nil
	end

	return wrap(psProfile, false, template)
end

function Profile.removeKey(store: Store, key: string)
	local realm = realmOf(store)
	local ok, err = pcall(function()
		realm:RemoveAsync(key)
	end)
	if not ok then
		warn(`[FireCrackData] RemoveAsync failed for '{key}': {err}`)
	end
end

-- Post a message to the profile under `key` via ProfileStore's cross-server
-- queue. Delivered to handlers registered with :setMessageHandler.
function Profile.sendMessage(store: Store, key: string, message: any): boolean
	local realm = realmOf(store)
	local ok, result = pcall(function()
		return realm:MessageAsync(key, message)
	end)
	if not ok then
		warn(`[FireCrackData] MessageAsync failed for '{key}': {result}`)
		return false
	end
	return result == true
end

-- ── Per-profile surface consumed by Data.Server ────────────────────────────

function Profile.AddUserId(self: Profile, userId: number)
	if self._profile then
		self._profile:AddUserId(userId)
	end
end

function Profile.Reconcile(self: Profile)
	if self._profile then
		self._profile:Reconcile()
		-- Reconcile mutates Data in place; refresh our cached reference anyway.
		self.Data = self._profile.Data
	end
end

function Profile.EndSession(self: Profile)
	if self._isView or self._ended or not self._profile then
		return
	end
	self._profile:EndSession()
end

-- Register a ProfileStore message handler. fn(message, processed) runs for
-- each queued/incoming message; call processed() to consume it.
function Profile.setMessageHandler(self: Profile, fn: (message: any, processed: () -> ()) -> ())
	if self._isView or not self._profile then
		return
	end
	self._profile:MessageHandler(fn)
end

return Profile
