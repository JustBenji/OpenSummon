# OpenSummon Native Protocol (`OPENSUM` v1)

Clean-room, open, plain-text addon message protocol for *World of Warcraft: Forever* (`1.60.1`).

- **Addon Prefix:** `OPENSUM`
- **Protocol Version:** `1`
- **Delimiter:** `~` (values are sanitized to strip `~`, `\r`, `\n`, and `|`)
- **Max Payload:** `255` bytes (beacon `D` capped at `<= 250` bytes)
- **Channels:** `OpenSummonH` (Horde), `OpenSummonA` (Alliance)
- **Format:** `<kind>~1~<f1>~<f2>~...`

## Packet Types

| Kind | Direction | Fields (after `<kind>~1~`) | Purpose |
|---|---|---|---|
| `D` | Channel | `dest~mapID~x~y~price~state~seats~queue~faction~ver~note~avgSummon~realm` | Driver shift beacon |
| `X` | Channel | `dest` | Driver shift closed |
| `Q` | Channel | `faction~ver` | Rider requests active beacons |
| `R` | Whisper | `id~dest~price~note~ver` | Rider booking request (`id` = 6 ASCII letters) |
| `A` | Whisper | `id~price~eta` | Driver accepts request |
| `N` | Whisper | `id~reason` | Driver declines (`busy`, `full`, `closed`, `shards`, `price`, `blocked`, `combat`) |
| `C` | Whisper | `id` | Rider cancels request |
| `P` | Whisper | `id~position~eta` | Queue position update |
| `S` | Whisper | `id~stage` | Ride stage (`invited`, `summoning`, `portal`, `arrived`, `paid`, `done`, `failed`) |
| `L` | Whisper | `id` | Rider confirms landed at destination |
| `Y` | Whisper | `id` | Rider confirms summon dialog accepted |

## Fairness Design

The `OPENSUM` protocol deliberately omits every form of VIP flag, cryptographic founder proof, priority tier, or paid boost field. All peers carry identical wire weight.

## Wuber Interop (`WUBER` v1)

See `Adapters/WuberBridge.lua` and `docs/ADAPTERS.md` for how OpenSummon interoperates with existing `WUBER` peers while stripping VIP flags (`f[25]`, `f[34]`, and `VG` messages).
