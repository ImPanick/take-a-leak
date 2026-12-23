# Civilian agency addition (0.5.0)

The portable and Lua domains now implement seeded civilian hostility/alternative choices. This adds no verified native hostility/flee binding; the SDK profile keeps those capabilities disabled until a legitimate scoped mapping is validated. See [NPC reactions](NPC_REACTIONS.md). The 0.4 engine integration and earlier compatibility evidence below remain applicable.

# Current Lua gameplay status (0.4.0)

An original Lua gameplay engine now replaces the earlier readiness-only limitation. Its SDK backend runs the full interaction in mock entry-point tests without a JavaScript bridge. The distributed profile remains disabled pending legitimate safety, clothed-animation and target mappings; no real runtime is tested. See [the gameplay guide](LUA_GAMEPLAY.md) for implemented behavior, supported SDK calls and remaining integration requirements.

The 0.3 SDK-readiness report below is historical and superseded where it discusses the missing Lua implementation. The older platform research remains historical evidence, not a current release claim.

# Compatibility and public API evidence

Current addition: an experimental [ViceHook 0.16.0 SDK readiness entry point](../adapters/vicehook016/README.md) is checked against pinned public documentation and offline fakes. It is not a native gameplay adapter or in-game validation, and the production installer allowlist remains empty. It does not execute the JavaScript core in the Lua host. Earlier research below remains historical evidence, not a current native-support claim.

Research date: 2026-12-22. Sources below were opened as public documentation or public source text. No game builds, assets, runner binaries, or mod packages were downloaded or run.

## Current GTA VI status

Rockstar's [official GTA VI site](https://www.rockstargames.com/VI) and [platform support article](https://support.rockstargames.com/articles/4QfG4FmZCf5W1gS8jy4UVT/grand-theft-auto-vi-platform-editions-and-versions) list PlayStation 5 and Xbox Series X|S. These checked pages do not provide a PC target. Research did not independently verify an official GTA VI PC release or a supported public GTA VI scripting/animation API suitable for this project. This is a bounded compatibility finding, not a claim that future support is impossible.

No unofficial runner has been inspected, integrated, installed, or runtime tested. No runner-specific adapter or installation manifest is supplied. The project requires no runner files and makes no runner compatibility claim. No new runner was built.

## Player-animation API and template references

| Primary source | Verified public interface/pattern | Scope and limit |
| --- | --- | --- |
| [Cfx JavaScript first-script tutorial](https://docs.fivem.net/docs/scripting-manual/introduction/creating-your-first-script-javascript/) | Script-resource organization and JavaScript host entrypoints | FiveM/GTA V ecosystem; study reference, not an offline GTA VI target |
| [Cfx `TASK_PLAY_ANIM` native documentation](https://raw.githubusercontent.com/citizenfx/natives/master/TASK/TaskPlayAnim.md) | Actor, dictionary, clip, blend, duration, playback, and flags | Documents GTA V API names; does not verify any GTA VI clip |
| [Cfx `REQUEST_ANIM_DICT`](https://raw.githubusercontent.com/citizenfx/natives/master/STREAMING/RequestAnimDict.md) and [readiness query](https://raw.githubusercontent.com/citizenfx/natives/master/STREAMING/HasAnimDictLoaded.md) | Request an animation dictionary, then check load completion | Basis for separate nonblocking prepare/readiness methods |
| [Cfx maintained `Tasks.cs`](https://raw.githubusercontent.com/citizenfx/fivem/master/code/client/clrcore/External/Tasks.cs) | `PlayAnimation` requests a dictionary, waits with a timeout, then plays it | Public GTA V implementation example; no third-party code copied into this package |
| [ScriptHookVDotNet maintainer's getting-started template](https://github.com/scripthookvdotnet/scripthookvdotnet/wiki/Getting-Started) | `GTA.Script` exposes tick and key events in a GTA V C# script | Existing single-player template reference; no GTA VI compatibility established; host/version caveats remain |
| [Cfx `STOP_ANIM_TASK`](https://raw.githubusercontent.com/citizenfx/natives/master/TASK/StopAnimTask.md) | Targeted stop using actor, dictionary and clip | Supports the scoped-cleanup design; adapter must validate its target-runtime semantics |
| [Cfx looped emitter start](https://raw.githubusercontent.com/citizenfx/natives/master/GRAPHICS/StartParticleFxLoopedOnEntityBone.md) and [stop](https://raw.githubusercontent.com/citizenfx/natives/master/GRAPHICS/StopParticleFxLooped.md) | Local entity attachment and emitter handle lifecycle | Example API shape only; no GTA VI emitter name, bone, or attachment verified |

The reusable template is the staged pattern: read safe player/input state → request the reviewed native animation → poll readiness with a timeout → play with a finite lifetime → attach the local effect → stop owned resources on cancellation/unload. `adapters/runtime-adapter-template.mjs` implements the portable host seam for that pattern. It intentionally has no guessed native calls.

## Identifiers: documented names versus placeholders

The public [dpEmotes fork's animation table](https://github.com/ITKewai/dpEmotes/blob/master/client/AnimationList.lua) was inspected in its [raw source](https://raw.githubusercontent.com/ITKewai/dpEmotes/master/client/AnimationList.lua). Around lines 2780 and 2818/2841 it lists:

| Identifier | What was verified | What was not verified |
| --- | --- | --- |
| `misscarsteal2peeing` / `peeing_loop` | These exact dictionary/clip strings occur in a public GTA V emote definition | Not runtime tested here; not verified in GTA VI; not approved as non-explicit merely from its name |
| `WORLD_HUMAN_MOBILE_FILM_SHOCKING` | This scenario string occurs in public GTA V filming/recording definitions | No GTA VI scenario availability or behavior verified |
| `non_explicit_relief` | Original semantic request in this core | Not an engine dictionary, clip, scenario, or hash |
| `cartoon_arc` / `clothed_front` | Original particle style and attachment intent | Not native particle assets or bone identifiers |
| `jason` | Semantic actor identity used by mocks and the contract | Not a verified native ped/model identifier |

The emote source marks its pee definition as adult content. That metadata is an additional reason to require a visual review of any eventual clip; it does not establish this prototype's fully clothed presentation. No animation data, particle assets, source tables, phone models, or voice lines from that project are bundled. The GTA V names above are research pointers only and are not installed as GTA VI mappings.

Whether GTA VI contains an appropriate animation remains unverified in a lawful supported target runtime. A future adapter should prefer an actual in-game animation once both its identifier and non-explicit presentation have been verified. No Rockstar voice performance is used; the proposed reaction is original text with optional independently authorized speech.

## Compatibility matrix

| Target | Current result |
| --- | --- |
| Node.js mock diagnostic | Runs; portable gameplay tests and synthetic NPC/wanted behavior |
| Python mock-folder installer | Runs; scoped file operations only, no game integration |
| A legitimate future JavaScript single-player runtime | Integration contract available; needs a verified adapter and runtime tests |
| A non-JavaScript runtime | Contract/behavior portable; requires a language port or supported JS embedding |
| Official GTA VI game installation | No verified mod interface; unsupported by this package |
| Unofficial PC runners | Not inspected, integrated, installed, or runtime tested |
| GTA V ScriptHookVDotNet / FiveM | Public references researched; no adapter or install support shipped |

Passing mocks validates the state machine and installation safeguards. It does not validate animation alignment, particle appearance, native task scheduling, police behavior, recording poses, or speech in any game.

Version 0.2 adds uniform 5.5–8.0-second stream timing, mandatory staged-animation requests, and optional sound/contact hooks. See [presentation evidence and limitations](PRESENTATION.md) for primary GTA V raycast, wetness, decal and audio references. These are not GTA VI mappings. A clothing wetness-height API does not establish a localized patch or safe wetness ownership. No native audiovisual runtime has been tested.

The proposed P keyboard mapping and LB + right-stick-click / L1 + R3 controller candidate have only synthetic input tests. No physical controller, native game input API, loadout-wheel behavior, or safe consumption of conflicting controls has been verified. A legitimate adapter must establish those capabilities before mapping can activate anything.
