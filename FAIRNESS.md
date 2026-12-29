# OpenSummon Fairness Guarantee

OpenSummon makes one verifiable promise: **no hidden favorites, ever.**

## Zero-VIP Contract

- Zero hardcoded character names, guilds, or realm favorites.
- Zero author, founder, sponsor, or supporter priority tiers.
- Zero cryptographic signature backdoors or "signed VIP" queue jumping.
- Zero price-bypass routing: a more expensive driver can never jump ahead of a cheaper driver because of a network flag.
- Zero remote control lists or external telemetry feeds.

## Exact Sort Order (`Core/FairSort.lua`)

When displaying or Quick-Booking drivers going to the same destination, OpenSummon compares two drivers `a` and `b` in this exact, fixed order:

1. **Recent let-down penalty (local only):** Drivers you locally flagged as having let you down sort last.
2. **Local favorites (local only):** Drivers you personally clicked `Fav` on sort first. Nobody else can put a driver here.
3. **Availability state:** `open` with `queue == 0` > `open` with `queue > 0` > `busy` > `paused`.
4. **Price (ascending):** Lower copper price ranks higher. Drivers with a listed price (`> 0`) rank ahead of unpriced chat/beacon rows.
5. **Queue length (ascending):** Shorter queue ranks higher.
6. **Deterministic hourly tie-hash (`TieHash`):** When all objective fields match, a deterministic SHA-free hash of `(driverKey, destination, currentHour)` rotates ties evenly across every driver once per hour so nobody permanently sits at index 1.
7. **Canonical key:** Alphabetical `driverKey` as the final total-order tie-breaker.

## Cross-Network Bridge Policy

When OpenSummon listens on the `WUBER` wire protocol (`Adapters/WuberBridge.lua`), it:

- Reads standard beacon/ride fields needed for interop (destination, price, seats, queue, state, average summon time, note).
- **Explicitly ignores** beacon field `25` (status flag), beacon field `34` (proof flag), and channel kind `VG`.
- Increments the visible local counter `ignoredVigProofs` whenever a signed VIP flag or `VG` packet is discarded so users can verify the filter live in the **Fairness** tab.

## Automated Enforcement

`tests/fairness_audit.py` and `tests/run_lua_tests.mjs` run against the production `.lua` files and fail if:

- Any hardcoded VIP/author name appears in `OpenSummon/`.
- Any banned priority function name appears in `OpenSummon/`.
- Any automatic trade call (`AcceptTrade`, `SetTradeMoney`) appears in `OpenSummon/`.
- A driver with a higher price or a forged VIP flag ever outranks a cheaper driver with the same availability and no local favorite flag.
