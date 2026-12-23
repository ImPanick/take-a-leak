# ViceHook 0.16.0 SDK readiness prototype

**Gameplay is disabled. This is not a playable mod, native gameplay adapter, or runtime-validated release.** It checks the documented Lua entry point and exposes a readiness report. It does not run the JavaScript gameplay core inside the SDK, invoke game natives, consume controls, animate a ped, emit particles, or play media.

## Exact source pin

Public [ViceHook v0.16.0](https://github.com/0x000NULL/vicehook/tree/v0.16.0), annotated tag `9e314591c0130d52baf759345b4817f9a5bdc561`, resolves to commit `b0992801087c635fb814ad86db1603e0095e791e`. The checked file identities are recorded in `sdk.lock.json`. Only original adapter code is distributed; no SDK DLL/import library, runtime binary, NativeDB table, game asset or third-party sound is included.

The pinned [Lua API](https://github.com/0x000NULL/vicehook/blob/b0992801087c635fb814ad86db1603e0095e791e/docs/lua-api.md) documents Lua **5.4.7**, `vh.api = 2`, and `scripts/<id>/main.lua`. Its [template](https://github.com/0x000NULL/vicehook/tree/b0992801087c635fb814ad86db1603e0095e791e/template-lua) confirms the folder/manifest layout. The documented hosts are ViceMenu or ViceLua. A different menu's file version does not establish that it provides this script host. No installed menu or runtime has been inspected or tested for this adapter.

Only exact hook version `0.16.0` and Lua API level `2` are accepted by the script. Older/newer/unknown versions remain inert. The manifest also declares `min_vicehook = 0.16.0` and `min_api = 2`. Host version matching establishes a checked interface, not a legal installation or verified gameplay capability.

## Verified interface versus unsupported gameplay

| Area | Public 0.16 evidence and current result |
| --- | --- |
| Lifecycle | `vh.on_frame`, `vh.on_unload`, `vh.ticks`, `vh.version`, `vh.has`: exercised through the real script entry point in an original fake SDK. Unload concerns reload/host shutdown; it does not run when the game process itself closes. |
| Keyboard | `vh.key_down` reads P and documented hexadecimal Escape (`0x1B`). Per-key blocking is documented, but the world/ownership/consumption guarantees needed by the gameplay core are not validated. No key is consumed and no hotkey starts the act. |
| Controller | `vh.pad()` exposes `lb` and `rs`. The pinned [header](https://github.com/0x000NULL/vicehook/blob/b0992801087c635fb814ad86db1603e0095e791e/sdk/inc/main.h) and Lua API limit pad blocking to d-pad/A/B. They do not establish safe LB/R3 consumption. The candidate chord remains disabled. |
| Animation | `vh.anim` exists in 0.16, but `play` explicitly clears the ped's tasks. This does not satisfy the existing scoped task-ownership contract. No reviewed clothed start/loop/end profile or verified task-restoration strategy is supplied. Native/staged animation capabilities remain false. |
| Sound | `vh.audio` plays files in the mod folder through Windows; it is not the game's mixer. No native stream/splash cue mapping is verified or bundled. Native sound capabilities remain false. |
| Particles/contact | No emitter asset/lifetime/owned-removal mapping, visible stream trace, localized clothing wetness or baseline restoration is verified. All remain unsupported. |
| NPCs/wanted | No complete documented mapping for protected-actor classification, visibility, bounded recording/contact tasks or monotonic wanted updates has been verified. Unsupported. |
| Safety and core language | The core needs positive offline/world/actor-generation and safe-state facts. These are not inferred from DLL presence or a menu version. ViceHook 0.16 documents Lua/C++ hosts, not execution of the current JavaScript core; no undocumented JS host or IPC bridge is invented. `coreExecuted` is false. |

The script's `getCapabilities`, `readWorld`, `readInput` and `consumeBindings` fail closed. A copied readiness snapshot cannot enable gameplay. Only a diagnostic page/status export is provided; cleanup removes only the export it still owns. The MIT JavaScript core and its tests remain independent and unchanged.

## Offline pipeline

Use Node.js 22+, Python 3.10+ and a locally available stock Lua 5.4 interpreter. The checks here were executed with Lua 5.4.7 compiled from [official source](https://www.lua.org/ftp/lua-5.4.7.tar.gz), SHA-256 `9fbf5e28ef86c69858f6d3d34eccc32e911c1a28b4120ff3e84aaa70cfbf1e30` (published in the [official directory](https://www.lua.org/ftp/)). That interpreter is a test tool, not shipped in the mod package.

```sh
python3 tools/vicehook_sdk.py test --lua /path/to/lua
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output /path/to/fresh-readiness.zip
```

On Windows use `python` or `py -3`. The `all` command runs the existing full offline pipeline, the SDK version matrix, builds a scripts-only ZIP, and reruns the same entry-point tests from the extracted artifact. Tests cover missing host/functions, wrong hook/API/Lua versions, integer precision, controller limitations, unload/error handling and export ownership. A stock Lua interpreter loads the actual `main.lua` in a restricted fake SDK, not just a library helper.

No C++ `.asi` or Windows DLL is built: this uses the documented Lua template. No actual ViceHook binary is loaded. Windows/game/renderer execution remains untested. The artifact should not be presented as compatible gameplay merely because its syntax and fake-host tests pass.

## Synthetic install only

Real deployment is deliberately unsupported. The existing production-runtime allowlist stays empty. The SDK staging CLI accepts only `--mock` and an explicit temporary root containing `mods/scripts/` and `.take-a-leak-vicehook-test.json` with exactly:

```json
{"mockOnly": true, "sdkVersion": "0.16.0", "luaApi": 2}
```

```sh
python3 tools/vicehook_sdk.py install --archive readiness.zip --root TEMPORARY_ROOT --mock --dry-run
python3 tools/vicehook_sdk.py install --archive readiness.zip --root TEMPORARY_ROOT --mock
python3 tools/vicehook_sdk.py install --archive readiness.zip --root TEMPORARY_ROOT --mock --action update
python3 tools/vicehook_sdk.py install --archive readiness.zip --root TEMPORARY_ROOT --mock --action uninstall
```

This tests the SDK's `scripts/take-a-leak/main.lua` layout, not runtime discovery or deployment. Existing mod folders, edited owned files, links, unexpected archive paths and foreign receipts are refused. Update/uninstall preserve unrelated files and user data. Do not put a mock marker in a real game/runner directory. Nothing here downloads, installs, upgrades or modifies a runner, menu, SDK binary or game.

## Required before native gameplay can be enabled

Establish a legitimate compatible offline target and validated script host, choose and test an explicit language bridge/port for the neutral core, prove each safety fact and input-consumption path, supply reviewed clothed clip phases with scoped task ownership, and verify named native emitter/audio/reaction APIs plus finite cleanup. Record exact versions and tests. Unknown capabilities must remain false; do not use pattern scanning, raw memory, private engine layouts or protection workarounds to fill the gaps.
