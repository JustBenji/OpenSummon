# OpenSummon Native Protocol (`OPENSUM` v1)

Clean-room, open, plain-text addon message protocol for *World of Warcraft: Forever* (`1.60.1`).

- **Addon Prefix:** `OPENSUM`
- **Protocol Version:** `1`
- **Delimiter:** `~` (values are sanitized to strip `~`, `\r`, `\n`, control chars, and `|`)
- **Max Payload:** `255` bytes (beacon `D` trims `note` first, then UTF-8-safely caps at `<= 250` bytes)
- **Channels:** `OpenSummonH` (Horde), `OpenSummonA` (Alliance)
- **Transport Gating:** `D`, `X`, and `Q` are accepted only on `CHANNEL` or `WHISPER` (spoofed `GUILD`/`PARTY`/`RAID` packets are dropped). Ride lifecycle packets (`R`, `A`, `N`, `C`, `P`, `S`, `L`, `Y`) are accepted only on `WHISPER` with an exact 6-ASCII-letter `id`.
- **Rate Limiting:** Channel sends (`D`, `X`, `Q`) flow through the shared `OS.ChannelOutbox` (coalesced by `(prefix, kind)`, burst `4`, `1/s` rate). Whispers remain synchronous via `OS.SendAddonMsg`. Inbound `Q` queries observe a `15s` quiet window with `0.5..3.0s` jittered reply.
- **Format:** `<kind>~1~<f1>~<f2>~...`

## Packet Types

| Kind | Direction | Fields (after `<kind>~1~`) | Purpose |
|---|---|---|---|
| `D` | Channel | `dest~mapID~x~y~price~state~seats~queue~faction~ver~note~avgSummon~realm` | Driver shift beacon (`mapID`/`x`/`y` blank when unknown; `seats` blank = unknown `nil`, `0` = full; `price = 0` = `Ask`) |
| `X` | Channel | `dest` | Driver shift closed (bound strictly to authenticated `sender`) |
| `Q` | Channel | `faction~ver` | Rider requests active beacons |
| `R` | Whisper | `id~dest~price~note~ver` | Rider booking request (`id` = 6 ASCII letters) |
| `A` | Whisper | `id~price~eta` | Driver accepts request |
| `N` | Whisper | `id~reason` | Driver declines (`busy`, `full`, `closed`, `shards`, `price`, `blocked`, `combat`) |
| `C` | Whisper | `id` | Rider cancels request (sender-verified against queued rider key) |
| `P` | Whisper | `id~position~eta` | Queue position update (sent only when position changes) |
| `S` | Whisper | `id~stage[~payee~crew1..crew6]` | Ride stage update plus optional payee and up to 6 clicker crew names |
| `L` | Whisper | `id` | Rider confirms landed at destination (sender-verified) |
| `Y` | Whisper | `id` | Rider confirms summon dialog accepted (sender-verified) |

## Ride Stages (`S`)

Stages advance monotonically using numeric `STAGE_RANK` (`Engine/Rider.lua`):

1. `queued` (`1`) — Request sent (`R`), awaiting driver acceptance (`A`).
2. `accepted` (`2`) — Driver accepted (`A`); rider waits for party invite.
3. `invited` (`3`) — Driver clicked Invite (`S~invited`, includes `payee` and `crew` names so the rider verifies crew party invites and trades).
4. `summoning` (`4`) — Driver began casting *Ritual of Summoning* (confirmed via `UNIT_SPELLCAST_START`/`CHANNEL_START`).
5. `portal` (`5`) — Summon portal active / awaiting clickers (mapped to/from `"waiting"` on the `WUBER` bridge).
6. `summon_accepted` (`6`) — Rider clicked Accept Summon (`Y`).
7. `arrived` (`7`) — Rider zoned into destination (`L`).
8. `paid` (`8`) — Rider's manual trade completed (`UI_INFO_MESSAGE` matching `ERR_TRADE_COMPLETE` with verified driver or crew).
9. `done` (`9`) — Driver marked ride complete (`S~done`).

## Blocklist Policy (Silent Drop)

When a Warlock driver receives an inbound `R` request, `Engine/Driver.lua` checks `OS.Block.IsBlocked(rawRider, "rider")` **before** shift state or queue checks. Requests from blocked riders are dropped silently:

- **Zero wire reply** (no `N~blocked` whisper is sent back).
- Increments the local counter `OS.db.stats.blockedDrops`.
- Blocklists are strictly client-local and are never broadcast over `OPENSUM` or `WUBER`.

## Fairness Design

The `OPENSUM` protocol deliberately omits every form of VIP flag, cryptographic founder proof, priority tier, or paid boost field. All peers carry identical wire weight.

## Wuber Interop (`WUBER` v1)

See `Adapters/WuberBridge.lua` and `docs/ADAPTERS.md` for how OpenSummon interoperates with existing `WUBER` peers (including overflow channel walking, ruleset codes `A..J`, skipping outbound Wuber beacons below `50s`, and stripping VIP fields `f[25]`, `f[34]`, `Q f[3]`, and `VG` messages).
