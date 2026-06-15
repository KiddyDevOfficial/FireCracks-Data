--!strict
--[=[
	Wire-protocol enums shared by Server and Client. The numeric Action values
	travel over the replication RemoteEvent, so both sides must agree - never
	reorder them.
]=]

local Utils = {}

Utils.Action = {
	Init = 0,
	Set = 1,
	ArrayInsert = 2,
	ArrayRemove = 3,
}

export type Action = number

return Utils
