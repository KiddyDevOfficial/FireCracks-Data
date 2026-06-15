# FireCrack's Data

A standalone, persistent, auto-replicated **player data system** for
Roblox / Luau. Each player gets a reactive `Data` tree — path reads/writes
plus change signals — replicated server → client over a single
`RemoteEvent` / `RemoteFunction`, and persisted with a vendored
[ProfileStore](https://github.com/MadStudioRoblox/ProfileStore).

Extracted from Goling's Framework as a self-contained package: **no Wally
dependencies** — `Signal` and `ProfileStore` are bundled in-tree. Fully
`--!strict`; passes `luau-lsp analyze` with zero warnings.

- **Reactive tree** — `Get` / `Set` / `Update` by path (`"currency"` or
  `{ "settings", "musicVolume" }`), with per-path change signals.
- **Arrays** — `ArrayInsert` / `ArrayRemove` with insert/remove signals.
- **Persistence** — ProfileStore session locking, periodic auto-save,
  template reconciliation, `BindToClose` flush, Studio mock.
- **Cross-server messages** — per-player queue (`AddGlobalCallback` /
  `SendGlobalMessage`) backed by ProfileStore's `MessageAsync`.
- **Typed paths** — your `DataTemplate` drives compile-time path
  autocomplete on both service and controller.

---

## Install

### Wally

```toml
# wally.toml
[dependencies]
FireCrackData = "firecrack/data@^0.1.0"
```

```lua
local FireCrackData = require(game:GetService("ReplicatedStorage").Packages.FireCrackData)
```

### Rojo (manual)

Drop `src/` anywhere under `ReplicatedStorage` (named e.g. `FireCrackData`)
and require it. The repo's `default.project.json` mounts it at
`ReplicatedStorage.FireCrackData` and the example schema at
`ReplicatedStorage.Shared` for development.

```lua
local FireCrackData = require(game:GetService("ReplicatedStorage").FireCrackData)
```

### Distribution build

```bash
rojo build package.project.json -o FireCrackData.rbxm
```

---

## Data template

Define your per-player schema once and share it between server and client.
A starter lives in [`example/DataTemplate.luau`](example/DataTemplate.luau).
Keep every value JSON-compatible; new keys are auto-reconciled into existing
profiles on join. The exported `Path` / `ArrayPath` types drive autocomplete.

```lua
-- ReplicatedStorage/Shared/DataTemplate.luau
local DataTemplate = {
    currency = 0,
    level = 1,
    xp = 0,
    inventory = {} :: { string },
    settings = { musicVolume = 0.5, sfxVolume = 0.5 },
}

export type DataTemplate = typeof(DataTemplate)
export type PathSegment = "currency" | "level" | "xp" | "inventory" | "settings" | "musicVolume" | "sfxVolume"
export type Path = PathSegment | { PathSegment | number }
export type ArrayPath = "inventory" | { "inventory" | number }

return DataTemplate
```

---

## Server

```lua
-- ServerScriptService/Server/DataService.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FireCrackData = require(ReplicatedStorage.FireCrackData)
local DataTemplate = require(ReplicatedStorage.Shared.DataTemplate)

type PlayerData = DataTemplate.DataTemplate
type PlayerDataPath = DataTemplate.Path
type PlayerDataArrayPath = DataTemplate.ArrayPath

export type Class = FireCrackData.DataServiceClass<PlayerData, PlayerDataPath, PlayerDataArrayPath>

local DataService: Class = FireCrackData.CreateDataService({
    Template = DataTemplate,
    ProfileStoreIndex = "PlayerData",
    -- UseMock = true,                 -- in Studio with API access off
    OnPlayerInit = function(_self, player, data)
        -- seed runtime-only keys before the snapshot replicates
    end,
})

DataService:Init()   -- boot once on the server

return DataService
```

```lua
local profile  = DataService:WaitForData(player)
local currency = DataService:Get(player, "currency")
DataService:Update(player, "currency", function(c) return c + 100 end)
DataService:Update(player, { "settings", "musicVolume" }, function(v)
    return math.clamp(v + 0.1, 0, 1)
end)
DataService:GetChangedSignal(player, "currency"):connect(function(new) print(new) end)
```

> Signals from `:GetChangedSignal`, `:GetIndexChangedSignal`,
> `:GetArrayInsertedSignal`, and `:GetArrayRemovedSignal` are bundled
> `Signal`s — listeners use the lowercase `:connect` / `:once` /
> `:disconnect` / `:wait` API.

---

## Client

```lua
-- StarterPlayer/StarterPlayerScripts/Client/DataController.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FireCrackData = require(ReplicatedStorage.FireCrackData)
local DataTemplate = require(ReplicatedStorage.Shared.DataTemplate)

type PlayerData = DataTemplate.DataTemplate
type PlayerDataPath = DataTemplate.Path
type PlayerDataArrayPath = DataTemplate.ArrayPath

export type Class = FireCrackData.DataControllerClass<PlayerData, PlayerDataPath, PlayerDataArrayPath>

local DataController: Class = FireCrackData.CreateDataController({ Template = DataTemplate })

DataController:Init()
DataController:Start()   -- yields until the server pushes the first snapshot

return DataController
```

```lua
DataController:WaitForData()
print("currency:", DataController:Get("currency"))
DataController:GetChangedSignal("currency"):connect(function(value)
    print("currency replicated:", value)
end)
```

> `:Start()` yields until the initial snapshot arrives, so call it from a
> context where yielding is allowed (or wrap it in `task.spawn`).

---

## Cross-server messaging

Per-player queues backed by ProfileStore — delivered now if the target is
online, or queued until their next session if offline.

```lua
-- Register on every server that should react.
DataService:AddGlobalCallback("GiftGems", function(player, payload)
    DataService:Update(player, "currency", function(c) return c + payload.amount end)
    return true   -- return true to consume the message from the queue
end)

-- Send from any server.
DataService:SendGlobalMessage("GiftGems", targetUserId, { amount = 500 })
```

---

## Raw API

The ergonomic factories wrap a raw `{ server, client }` package (camelCase
methods) you can reach directly for advanced use:

```lua
FireCrackData.server:init({ template = DataTemplate })
FireCrackData.server:get(player, "currency")
FireCrackData.client:init()
FireCrackData.client:getChangedSignal({ "settings", "musicVolume" })
    :connect(function(volume) ... end)
```

For ProfileStore features not surfaced here (versioned reads,
`RobloxMetaData`, `LastSavedData`), extend [`src/Profile.luau`](src/Profile.luau)
and [`src/Server.luau`](src/Server.luau). `DataService:GetProfile(player)`
returns the profile wrapper whose `.Data` is the table ProfileStore saves.

---

## API overview

| Category | Functions / fields |
| --- | --- |
| **Factories** | `CreateDataService`, `CreateDataController` |
| **Service** | `Init`, `Server`, `WaitForData`, `HasProfile`, `GetProfile`, `Get`, `Set`, `Update`, `ArrayInsert`, `ArrayRemove`, `GetChangedSignal`, `GetIndexChangedSignal`, `GetArrayInsertedSignal`, `GetArrayRemovedSignal`, `AddGlobalCallback`, `SendGlobalMessage`, `AddPlayerRemovingCallback`, `ResetData` |
| **Controller** | `Init`, `Start`, `Client`, `WaitForData`, `Get`, `Set`, `Update`, `ArrayInsert`, `ArrayRemove`, `Fetch`, `GetChangedSignal`, `GetIndexChangedSignal`, `GetArrayInsertedSignal`, `GetArrayRemovedSignal` |
| **Raw** | `server`, `client`, `Data`, `Paths` |

---

## Layout

```
src/
├── init.luau          ← package entry (factories + raw surface)
├── Adapter.luau       ← CreateDataService / CreateDataController (no loader dep)
├── Server.luau        ← server-side data + replication
├── Client.luau        ← client-side cache + replication
├── Data.luau          ← reactive path tree + change signals
├── Networking.luau    ← RemoteEvent / RemoteFunction broker
├── Profile.luau       ← ProfileStore persistence adapter
├── ProfileStore.luau  ← vendored MadStudio/ProfileStore (Apache-2.0)
├── Paths.luau         ← path helpers / types
├── Utils.luau         ← replication action helpers
└── Signal.luau        ← bundled type-safe signal
example/
├── DataTemplate.luau  ← starter schema + Path types (copy & edit)
└── DataTypes.luau     ← re-exports PlayerData / Path aliases
```

---

## Development

```bash
aftman install
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --sourcemap=sourcemap.json --platform=roblox src example
```

---

## License

MIT — see [LICENSE](LICENSE). Bundles
[ProfileStore](https://github.com/MadStudioRoblox/ProfileStore) (Apache-2.0).
