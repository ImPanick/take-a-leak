# Experimental Lua gameplay adapter

Version 0.5.0 implements an original Lua start/loop/end interaction, duration randomization, input/cancellation, safe-state guards, cooldown, witness/contact processing, seeded civilian choices (30% witness / 60% victim hostility, one hostile request per act), and SDK-owned cleanup. It does not need a JavaScript bridge. The shipped `profile.lua` is disabled. The production authorization module also denies gameplay calls because no documented live offline-story authorization reader, verified target safety mapping or reviewed native animation profile is available. Profile/user confirmation cannot substitute for that reader.

The documented entry point is `scripts/take-a-leak/main.lua`, with its `tal/` modules and `profile.lua`. Only ViceHook 0.16.0 / Lua API 2 is accepted. Its pinned public source is `b0992801087c635fb814ad86db1603e0095e791e`; `sdk.lock.json` records the checked documentation identities. No SDK/runner/game binaries, native catalogue, game identifiers or media are included.

[Full gameplay guide, profile contract, source evidence, installation and uninstall](https://github.com/ImPanick/take-a-leak/blob/review/vicehook-0.16-sdk-readiness/docs/LUA_GAMEPLAY.md)

The backend uses documented animation, key blocking, overlay line, subtitle and optional mod-local file-audio calls. It draws an original stylized arc through a supplied projection/visibility provider, or can use a separately mapped finite native emitter. Native particles/audio, complete world facts, NPC recording and wanted/contact operations require explicit legitimate target mappings; none is claimed as tested in a game.

P/Escape toggle/cancel in the configured fake host. Both keys are configurable. LB/R3 remains disabled because 0.16 pad blocking covers only d-pad/A/B. The animation helper clears tasks, so enabling a profile requires proven idle-only task handoff and continued task safety, not arbitrary task restoration.

From the complete source checkout, with Python and stock Lua 5.4:

```sh
python3 tools/vicehook_sdk.py demo --lua /path/to/lua
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output .build/gameplay.zip
```

The full pipeline also requires Node 22+. It loads the exact source and packaged `main.lua` in an original restricted mock SDK. The demo uses synthetic clip/audio names and simulates input; it does not load the SDK DLL or a game. Real deployment is refused by the CLI; only a user-selected synthetic `--mock` root is staged. No playable release or native runtime validation is claimed.

> **Legal:** Independently developed, unofficial mod for authorized offline single-player use only. Original project code is [MIT-licensed](../../LICENSE). ViceHook is a separately installed prerequisite; no game files, proprietary assets, loaders or circumvention tools are distributed. Rockstar Games and Take-Two retain their respective rights; no affiliation or endorsement. See [NOTICE.md](../../NOTICE.md) for third-party attribution.
