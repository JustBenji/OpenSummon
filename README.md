# OpenSummons

> **"They are the app. We are the phone."**

A lean, clean-room, MIT-licensed universal summoning addon for *World of Warcraft: Forever* (`1.60.1`, `Interface: 16001`).

OpenSummons lets riders and warlock drivers see, compare, and coordinate summons across multiple independent addon networks and public chat in one fair, transparent window — with **zero VIP overrides, zero hardcoded players, and zero hidden routing**.

## Why OpenSummons Exists

Existing summoning addons often lock players into a single closed network or ship opaque ranking rules. OpenSummons is written from scratch under the MIT License with three design principles:

1. **Universal ("Phone + Pluggable Apps"):** OpenSummons runs its own open `OPENSUM` protocol and loads pluggable network adapters (including a clean-room read/write `WUBER` wire bridge with live overflow channel discovery and passive public `/Services` chat parsing, plus clean stubs for future adapters).
2. **Provably Fair (Zero-VIP):** Every player's sort position comes strictly from transparent, client-side rules documented in [FAIRNESS.md](FAIRNESS.md) and enforced by automated tests.
3. **Lean & ToS-Safe:** No media bloat, no automatic trades, no background whispers, no protected-API bypasses. Every invite, summon cast, accept, kick, trade opener, and `/Services` ad post happens from a real player click.

## Features (v0.2.0)

- **Ride tab:** Searchable destination list (`Where to?` + Clear `X`, `Max` price filter, `Open now` filter, 20s-throttled `Ping`), scrollable cross-network deduplicated driver list (mouse wheel past 10 rows), `Quick Book` with up to 3 automatic open-driver fallbacks, `Watch` demand gaps, local `Fav` and `Block`, and a stage-contextual active ride banner (`queuePos`, `eta`, `Accept Invite`, `Accept Summon`, `Trade`, `Leave Party`, `Cancel` / `End Ride`).
- **Drive tab:** Shift controls (`Open` / `Pause` / `Resume` / `Close`) with manual vs automatic pause separation (combat, death, low Soul Shards, AFK, taxi, instances), `Dest` / `Price` / `Seats` (`Auto` / `Raid` / `Manual`) / `Note` fields with an inline Wuber `< 50s` skip hint, real `GROUP_ROSTER_UPDATE` 3-window clicker crew roster with click-only `Invite Crew`, manual `/Services` ad poster with `Wait MM:SS` cooldown, and a selectable unified queue with max-3 contextual actions per stage (`Accept`/`Decline`/`Block`, `Invite`/`Whisper`/`Decline`, `Done`/`Trade`/`Kick`).
- **Combat-safe Floating Summon Button & Keybinds (`Bindings.xml`):** `OpenSummonCastButton` is a visible `UIParent` `SecureActionButtonTemplate` shown only while a driver shift is open (deferred cleanly to `PLAYER_REGEN_ENABLED` if toggled in combat), dynamically targeting the selected queued rider and casting localized *Ritual of Summoning* with optional `/p` callout trimmed first to `<= 255` bytes. Bindable under *ESC -> Key Bindings -> AddOns -> OpenSummon*.
- **Networks tab:** Per-adapter toggles and live counters (`OPENSUM` native, `WUBER` bridge with live channel status e.g. `Ch: WuberRouteH`, passive `PublicChat` with `Ads` parsed & `/Services` posts right on the row, plus disabled-by-default stubs for Demon Dash, Odd Jobs, and MUBER Forever) and a footer displaying live `Ignored VIP` flags/proofs and hourly tie-rotation counters.
- **Blocklist & Settings sub-views:** Client-local blocklist (silent drop for blocked riders, local hide for blocked drivers, plus one-click `Clear Let-Downs`), alert sounds/flash, auto-pause, `minShards`, `autoLeaveOnCancel`, `partyCallout`, `showMinimap`, `ruleset` (`EU-PvE`..`US-HC`), `/Services` cooldown, and ad/party callout templates.
- **Minimap Button & Slash Commands:** Live numeric badge (queued requests while driving, else open drivers), gentle border alert highlight, right-click to open `Settings`, `/os minimap` to toggle visibility, and `/os` / `/opensummon` / `/opensummons` (`toggle`, `ride`, `drive`, `networks`, `blocklist`, `settings`, `fairness`, `open`, `pause`, `resume`, `close`, `status`).

## Safety Note on Other Addons

Before installing other third-party summoning addons (such as community-linked forks or *Summoners Union* packs), always inspect the `.toc` and `.lua` files for unexpected external scripts, unverified trade hooks, or auto-whisper spam. In accordance with Blizzard's World of Warcraft Terms of Service and UI Add-On Development Policy, OpenSummons never automates trades or protected actions and never calls `AcceptTrade`, `SetTradeMoney`, `PickupTradeMoney`, `AddTradeMoney`, or `RunMacroText` — every invite, summon cast, accept, trade opener, and `/Services` post happens from a real player click.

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
