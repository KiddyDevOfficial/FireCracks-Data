--!strict
-- Runtime helpers and fallback types for the data path API.

local Paths = {}

export type Path = string | { string | number }
export type ArrayPath = Path

function Paths.toString(path: string | { any }): string
	if type(path) == "string" then
		return path
	end
	local parts = table.create(#path * 2)
	for i, key in path do
		if i > 1 then
			table.insert(parts, ".")
		end
		if type(key) == "number" then
			table.insert(parts, "#")
		end
		table.insert(parts, tostring(key))
	end
	return table.concat(parts)
end

return Paths
