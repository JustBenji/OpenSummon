# OpenSummon

> **"They are the app. We are the phone."**

A lean, clean-room, MIT-licensed universal summoning addon for *World of Warcraft: Forever* (`1.60.1`, `Interface: 16001`).

OpenSummon lets riders and warlock drivers see, compare, and coordinate summons across multiple independent addon networks and public chat in one fair, transparent window — with **zero VIP overrides, zero hardcoded players, and zero hidden routing**.

## Why OpenSummon Exists

Existing summoning addons often lock players into a single closed network or ship opaque ranking rules. OpenSummon is written from scratch under the MIT License with three design principles:

1. **Universal ("Phone + Pluggable Apps"):** OpenSummon runs its own open `OPENSUM` protocol and loads pluggable network adapters (starting with a read/write Wuber wire bridge and passive public `/Services` chat parsing, plus clean stubs for future adapters).
2. **Provably Fair (Zero-VIP):** Every player's sort position comes strictly from transparent, client-side rules documented in [FAIRNESS.md](FAIRNESS.md) and enforced by automated tests.
3. **Lean & ToS-Safe:** No media bloat, no automatic trades, no protected-API bypasses. Every invite, summon cast, accept, and ad post happens from a real player click.

## Features (v0.1.0)

- **Ride tab:** Searchable destination list (65+ Forever capitals, towns, dungeons, Phase 1 raids, and zones), cross-network deduplicated driver list, one-click `Book` / `Quick Book` / `Cancel`, local `Fav` / `Hide` / `Watch`, and live demand-gap hints.
- **Drive tab:** Shift status (`Open` / `Pause` / `Close`) with automatic pause on low Soul Shards, death, or combat; 3-window clicker crew roster; unified cross-network request queue with `Accept`, `Decline`, `Invite`, hardware-click `Summon` (`SecureActionButtonTemplate`), and `Done`.
- **Networks tab:** Per-adapter toggles and live counters (`OPENSUM` native, `WUBER` bridge with ignored-signed-flag counter, passive `PublicChat`, plus disabled-by-default stubs for Demon Dash, Odd Jobs, and MUBER Forever).
- **Fairness tab:** Live view of the exact sort order rules and local safety counters.
- **Slash commands:** `/os` and `/opensummon` toggle the window or run quick actions (`open`, `pause`, `close`, `status`, `fairness`, `networks`).

## Safety Note on Rival Addons

Before installing third-party summoning addons (such as community-linked forks or *Summoners Union* packs), always inspect the `.toc` and `.lua` files for unexpected external scripts, unverified trade hooks, or auto-whisper spam. OpenSummon never calls `AcceptTrade` or `SetTradeMoney`.

## Install / Deploy

Run the included PowerShell deploy script to mirror `OpenSummon\` into your WoW Forever `Interface\AddOns\OpenSummon\` folder:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1
```

By default, the script deploys to `%WOW_FOREVER_ADDONS%\OpenSummon` if that environment variable is set, or `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\OpenSummon`. For a custom WoW install path, pass `-TargetDir`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy.ps1 -TargetDir "<WoW>\_forever_\Interface\AddOns\OpenSummon"
```

## Verify Locally

```powershell
python tests\fairness_audit.py
node tests\run_lua_tests.mjs
```

## License

MIT — see [LICENSE](LICENSE). Built from scratch as a clean-room implementation. No source code, media, or localization tables are copied from Wuber or any GPL-3.0 addon.
