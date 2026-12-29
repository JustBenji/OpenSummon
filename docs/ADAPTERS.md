# OpenSummon Adapter Specification

OpenSummon uses a pluggable **Phone + Apps** design. `Engine/AdapterHost.lua` owns the unified driver directory, TTL pruning, deduplication, and fair sorting. Each adapter translates its network into standard driver sightings and ride events.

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
function MyAdapter:SendStage(target, reqId, stage, payee, crew) ... end
function MyAdapter:SendLanded(target, reqId) ... end
function MyAdapter:SendSummonAccepted(target, reqId) ... end
function MyAdapter:Stats() return { rx = 0, tx = 0, dropped = 0, seen = 0 } end
```

## Normalized Sighting Table

Adapters report sightings via `host:ReportDriver(adapterId, sighting)`. `AdapterHost` rejects self-driver sightings and unknown or mismatched factions, clamps `ts <= OS.Now()`, and allowlists only clean neutral fields:

| Field | Type | Notes |
|---|---|---|
| `name` | string | Display name (two-word and hyphenated Forever names preserved) |
| `rawName` | string | Optional canonical `Name-Realm` sender string for cross-realm whispers |
| `dest` | string | Canonical place key or display name |
| `mapID` | number | Optional WoW UI map ID (`0` when unknown or inside an instance) |
| `x`, `y` | number | Optional normalized coordinates (`0..1`) |
| `price` | number | Copper (`>= 0`; `0` = unpriced, displayed as `Ask`) |
| `state` | string | `"open"`, `"busy"`, `"paused"`, or `"offline"` |
| `seats` | number \| `nil` | Open party/raid seats (`nil` = unknown, NEVER coerced to `0`; `0` = explicitly full and ranked below open seats in `FairSort.StateRank`) |
| `queue` | number | Pending riders (`>= 0`) |
| `faction` | string | Required `"H"` or `"A"` matching local player faction |
| `avgSummon` | number | Optional average summon duration in seconds (`20..900`, else `0`) |
| `note` | string | Sanitized short note |
| `version` | string | Sender addon version |
| `realm` | string | Sanitized realm name (up to 32 UTF-8 bytes) |
| `danger` | string \| boolean \| `nil` | Optional neutral hazard indicator (e.g., `"level:seconds"` from Wuber `f[18]`, preserved across sparse merges) |
| `guildHouse` | string \| boolean \| `nil` | Optional neutral guild-house marker (from Wuber `f[31]`, preserved across sparse merges) |
| `team` | number \| `nil` | Optional positive integer crew/team size (e.g., `1..3` from Wuber `f[8]`, preserved across sparse merges) |
| `readOnly` | boolean | `true` if adapter cannot send structured bookings (demoted below structured peers on ties) |

> Third-party priority/promotional fields (such as Wuber `f[25]`, `f[33]` `wuberHour`, `f[34]`, and `VG` messages) are never forwarded into `AdapterHost` or `FairSort`.

## Built-In Adapters (v0.2.0)

1. `native` (`OPENSUM` v1) — read/write open protocol, enabled by default. Preferred automatically by `PickSendAdapter` when a driver is seen on both `native` and `wuber`.
2. `wuber` (`WUBER` v1) — clean-room bridge to Wuber channels/whispers with round 1..4 overflow channel walking (`Wuber<Word><F>[round]`), sender-bound `D`/`X`, `f[29]` ruleset codes (`A..J`), outbound skip when `price < 5000` (no fake `50s` clamp), `portal <-> waiting` stage mapping, and VIP stripping (`f[25]`, `f[34]`, `Q f[3]`, `VG`). Enabled by default.
3. `chat` (`PublicChat`) — passive parser for `/Services`, `/say`, and `/yell` excluding Mage portal ads, prioritizing buyer demand cues, handling `1g 50s` / `1,5g` / `1,000g` prices, reporting `seats = nil`, and never parsing `CHAT_MSG_WHISPER`. Manual `/Services` ad posting enforces `adCooldown` (`900s` default) and templates via `OS.FormatTemplate`. Enabled by default.
4. `demondash`, `oddjobs`, `muber` (`ExternalStubs.lua`) — disabled-by-default stubs ready for Phase 2 once those protocols are verified in-game.
