# OpenSummons Fairness Guarantee

OpenSummons makes one verifiable promise: **no hidden favorites, ever.**

## Zero-VIP Contract

- Zero hardcoded character names, guilds, or realm favorites.
- Zero author, founder, sponsor, or supporter priority tiers.
- Zero cryptographic signature backdoors or "signed VIP" queue jumping.
- Zero price-bypass routing: a more expensive driver can never jump ahead of a cheaper driver because of a network flag.
- Zero remote control lists, global blocklists, or external telemetry feeds.

## Exact Sort Order (`Core/FairSort.lua`)

When displaying or Quick-Booking drivers going to the same destination, OpenSummons compares two drivers `a` and `b` in this exact, fixed order:

1. **Recent let-down penalty (local only, 24h TTL):** Drivers you locally flagged as having let you down sort last while their 24-hour timestamp is active (clearable in the **Blocklist** sub-view).
2. **Local favorites (local only):** Drivers you personally clicked `Fav` on sort first. Nobody else can put a driver here.
3. **Availability state (`FairSort.StateRank`):**
   - Rank `1`: `open` with `queue == 0` (and `seats == nil` or `seats > 0`)
   - Rank `2`: `open` with `queue > 0` (and `seats == nil` or `seats > 0`)
   - Rank `3`: `open` with explicit `seats == 0` (full party/raid; note `seats == nil` is treated as unknown, never full)
   - Rank `4`: `busy`
   - Rank `5`: `paused`
4. **Price (ascending):** Lower copper price ranks higher. Drivers with a listed price (`> 0`) rank ahead of unpriced (`0`, displayed as `Ask`) rows. On an exact timestamp tie during merge, a Wuber bridge price never overwrites a structured native `OPENSUM` price.
5. **Queue length (ascending):** Shorter queue ranks higher.
6. **Structured network preference:** Structured addon listings (`[OS]`, `[W]`) rank ahead of passive read-only `[Chat]` rows when state, price, and queue are equal.
7. **Deterministic hourly tie-hash (`TieHash`):** When all objective fields match, a deterministic pure-Lua 5.1 hash of `(driverKey, destination, currentHour)` rotates ties evenly across every driver once per hour so nobody permanently sits at index 1.
8. **Canonical key:** Alphabetical canonical `driverKey` as the final total-order tie-breaker.

## Cross-Network Bridge Policy & Live Verification

When OpenSummons listens on the `WUBER` wire protocol (`Adapters/WuberBridge.lua`), it:

- Binds `D` sightings and `X` removals strictly to the authenticated addon message `sender` (ignoring attempts to spoof another player via field `17`).
- Reads standard neutral interop fields (destination, coordinates, price, seats, queue, state, average summon time, note, team, danger, guild house).
- **Explicitly ignores** beacon field `25` (status flag), beacon field `34` (proof flag), `Q` field `3`, and channel kind `VG`, and never passes `wuberHour` (field `33`) into `FairSort`.
- Increments local counters (`ignoredVigFlags`, `ignoredVigProofs`) whenever third-party priority flags or `VG` packets are discarded.

Starting in v0.2.0, the standalone Fairness tab was removed to keep the main navigation lean (`Ride` | `Drive` | `Networks`). Live fairness counters (`Ignored VIP: X flags / Y proofs | Tie hour: H`) are shown in the **Networks** tab footer and can be printed anytime via `/os fairness`.

## Automated Enforcement

`tests/fairness_audit.py` and `tests/run_lua_tests.mjs` run against the production `.lua` files and fail if:

- Any hardcoded VIP/author name appears in `OpenSummon/`.
- Any banned priority function name appears in `OpenSummon/`.
- Any unsafe automatic trade or macro-bypass API (`AcceptTrade`, `SetTradeMoney`, `PickupTradeMoney`, `AddTradeMoney`, `RunMacroText`, etc.) appears in `OpenSummon/`.
- A driver with a higher price or a forged VIP flag ever outranks a cheaper driver with the same availability and no local favorite flag.
