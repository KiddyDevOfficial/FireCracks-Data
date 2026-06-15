--!strict
--[=[
	Tiny RemoteEvent / RemoteFunction broker for the DataService. The server
	creates a _FireCrackData folder under ReplicatedStorage holding:

		Replicate - RemoteEvent, server -> client snapshot + mutations
		Fetch     - RemoteFunction, client -> server pull (Client:fetch)

	Both sides resolve the same instances by name; the client uses
	WaitForChild, so it's safe to call before the server has set them up.
]=]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Networking = {}

local FOLDER_NAME = "_FireCrackData"
local EVENT_NAME = "Replicate"
local FUNCTION_NAME = "Fetch"

local function ensureChild<T>(parent: Instance, name: string, className: string): T
	local existing = parent:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing :: any
	end
	if existing then
		existing:Destroy()
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = parent
	return created :: any
end

-- Create the plumbing (server-only). Returns (replicateEvent, fetchFunction).
function Networking.buildServer(): (RemoteEvent, RemoteFunction)
	assert(RunService:IsServer(), "Networking.buildServer can only run on the server")

	local folder = ensureChild(ReplicatedStorage, FOLDER_NAME, "Folder") :: Folder
	local event = ensureChild(folder, EVENT_NAME, "RemoteEvent") :: RemoteEvent
	local fn = ensureChild(folder, FUNCTION_NAME, "RemoteFunction") :: RemoteFunction
	return event, fn
end

-- Resolve the plumbing on the client, yielding until it exists. Returns
-- (replicateEvent, fetchFunction).
function Networking.buildClient(): (RemoteEvent, RemoteFunction)
	assert(RunService:IsClient(), "Networking.buildClient can only run on the client")

	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	local event = folder:WaitForChild(EVENT_NAME) :: RemoteEvent
	local fn = folder:WaitForChild(FUNCTION_NAME) :: RemoteFunction
	return event, fn
end

return Networking
