# OpenSummon Adapter Specification

OpenSummon uses a pluggable **Phone + Apps** design. `Engine/AdapterHost.lua` owns the unified driver directory, TTL pruning, deduplication, and fair sorting. Each adapter simply translates its network into standard driver sightings and ride events.

## Required Adapter Interface

Register an adapter with `OS.AdapterHost.Register(adapter)`:

```lua
local MyAdapter = {
  id = "mynet",          -- unique lowercase key
  label = "My Network",  -- short display label
  enabledDefault = true, -- initial enabled state in OpenSummonDB
  readOnly = false,      -- true for passive chat parsers
  prefix = "MYNET",      -- addon message prefix (optional)
}

function MyAdapter:Init(host) ... end
function MyAdapter:SetEnabled(on) ... end
function MyAdapter:BroadcastShift(shift) ... end
function MyAdapter:CloseShift(shift) ... end
function MyAdapter:Ping() ... end
function MyAdapter:SendRequest(target, req) ... end
function MyAdapter:SendAccept(target, reqId, price, eta) ... end
function MyAdapter:SendDecline(target, reqId, reason) ... end
function MyAdapter:SendCancel(target, reqId) ... end
function MyAdapter:SendQueuePos(target, reqId, pos, eta) ... end
function MyAdapter:SendStage(target, reqId, stage) ... end
function MyAdapter:SendLanded(target, reqId) ... end
function MyAdapter:SendSummonAccepted(target, reqId) ... end
function MyAdapter:Stats() return { rx = 0, tx = 0, dropped = 0 } end
```

## Normalized Sighting Table

Adapters report sightings via `host:ReportDriver(adapterId, sighting)`:

| Field | Type | Notes |
|---|---|---|
| `name` | string | Full character name (two-word Forever names preserved) |
| `dest` | string | Canonical place key or display name |
| `mapID` | number | Optional WoW map ID |
| `x`, `y` | number | Optional normalized coordinates (`0..1`) |
| `price` | number | Copper (`>= 0`; `0` = unpriced) |
| `state` | string | `"open"`, `"busy"`, `"paused"`, or `"offline"` |
| `seats` | number | Open party seats |
| `queue` | number | Pending riders |
| `faction` | string | `"H"` or `"A"` |
| `avgSummon` | number | Optional average seconds |
| `note` | string | Sanitized short note |
| `version` | string | Sender addon version |
| `readOnly` | boolean | True if adapter cannot send structured bookings |

## Built-In Adapters (v0.1.0)

1. `native` (`OPENSUM` v1) — read/write open protocol, enabled by default.
2. `wuber` (`WUBER` v1) — clean-room bridge to Wuber channels/whispers; ignores field `25`, field `34`, and `VG` messages. Enabled by default.
3. `chat` (`PublicChat`) — passive parser for `/Services`, `/say`, and `/yell`. Read-only rows tagged `[Chat]`. Manual ads post strictly to `Services`. Enabled by default.
4. `demondash`, `oddjobs`, `muber` (`ExternalStubs.lua`) — disabled-by-default stubs ready for Phase 2 once those protocols are verified in-game.
