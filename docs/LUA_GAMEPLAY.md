# Lua gameplay guide

Version 0.5.0 contains an original Lua implementation of the interaction, an SDK backend, and a complete mock-host demonstration. It does not require JavaScript execution inside the SDK. The existing MIT JavaScript core remains available as a separate implementation and behavioral reference.

The shipped profile is disabled. No actual GTA VI animation identifiers, particle identifiers, native sound cues, game assets, or target safety mapping are verified or supplied. Filling in a citation or setting an opt-in flag is not evidence of native compatibility. No real game, menu, runner, Windows rendering or controller hardware has been tested. This is source for integration and offline testing, not a playable release.

## What works in the offline entry-point tests

P toggles a session; Escape cancels. Keys are configurable in `profile.lua`. Activation is edge-triggered, requires a neutral frame, consumes the selected keys before activation, and cannot repeat while held. Unsafe/unknown context or failed input consumption blocks activation and cancels an existing session.

The session progresses through loading, animated start, animated loop with a stylized stream, animated ending, and cooldown. The stream duration is sampled once, uniformly over all 2,501 millisecond values from 5,500 through 8,000 inclusive. Start/end default to 250 ms each; cooldown is 3 seconds. There is a 200 ms debounce, 2.5 second loading timeout and 750 ms maximum frame gap. The engine accepts an injected random function; the entry-point tests use a deterministic stock-Lua `math.random` substitute in their private sandbox.

The original stream renderer draws a short yellow curved arc with documented `vh.draw.line`, using a profile's world projection and per-segment visibility tests. This is overlay geometry, **not a native particle effect**. It never draws a segment without positive visibility. Contact tracing receives the actual drawn segments; an invisible projected stream cannot create contact effects. An optional separately mapped native emitter can replace the arc only with finite lifetime and owned stop/update callbacks.

Nearby civilians within the configured radius (12 metres by default) must have line of sight to Jason. They attempt a bounded recording action and an original/authorized disbelief line; unsupported speech falls back to an owned subtitle, `Bystander: What the fuck!?`. Unsupported recording can use an optional offended reaction. This does not force damage or combat. Every distinct witness is dispatched once per act, with a bounded cross-act cooldown/history. Police are checked before civilian budgets; one witnessing officer requests a minimum of one wanted star once per act. A raise-only mapping never lowers an existing rating.

Optional contact processing distinguishes ground from an unprotected NPC's visible clothing. It validates session/world identity, visible stream match, distance, position and target facts. Traces run at most every 100 ms; contact effects at most every 250 ms globally and 500 ms per target, with a 24-effect act budget and at most eight contact targets. Wetness/splash lifetime is at most 1.2 seconds and bounded by the stream remainder. Contact targets receive a separately deduplicated startled/offended reaction. Clothing effects require explicit localization and preservation of pre-existing wetness; no global wetness, weather or permanent decals are used.

## Civilian hostility and alternatives

The shared seeded policy defaults to a 30% witness roll and 60% direct-victim roll, with at most one hostile request per act. Verified agency/capabilities and free tasks are required. Contact reuses the first actor roll and never overwrites an active recording task. See [the reaction guide](NPC_REACTIONS.md) for configuration, event/context facts, fallback choices and ownership requirements. Concrete native hostility/fleeing mappings remain unverified and disabled.

## Controls

| Control | Implemented result |
| --- | --- |
| P / Escape | Toggle / cancel in the configured mock host. SDK keyboard calls also require an approved live host authorizer and complete target profile; none is approved. |
| Hold LB then click R3 (L1 + R3) | Candidate mapping is parsed but disabled in SDK 0.16.0: `block_input("pad")` only blocks d-pad/A/B. Neither shoulder nor R3 is safely consumed. |
| Configurable controller chord | The mapper can use two distinct d-pad/A/B buttons (for example modifier `up`, button `a`); it blocks `pad` before action. Modifier must be held in the previous frame before the button press. Initial held, simultaneous, button-first, release and reconnect-held input do not activate. A real game's conflicts still need review. |

The mod does not use LB + Y / L1 + Triangle. CLI demos simulate controls automatically and accept no interactive keyboard/controller input.

## Preview downloads

No playable public release is available. The [review-branch CI artifacts](https://github.com/ImPanick/take-a-leak/actions/workflows/offline.yml?query=branch%3Areview%2Fvicehook-0.16-sdk-readiness) are experimental script packages, require GitHub sign-in with repository read access, and expire after seven days. Build from this branch's source with the commands below for a fresh package. The shipped profile stays disabled; none of these downloads establishes game compatibility.

## Offline install, loading and uninstall

Use Python 3.10+, Node 22+ for the full suite, and a stock 64-bit-integer Lua 5.4 interpreter. On Windows substitute `python` or `py -3` for `python3`. Run from the repository root. Choose fresh output/sandbox paths on repeat runs.

```sh
python3 tools/vicehook_sdk.py demo --lua /path/to/lua
python3 tools/vicehook_sdk.py all --lua /path/to/lua --output .build/gameplay.zip
python3 tools/vicehook_sdk.py fixture --root .build/sdk-sandbox --mock
python3 tools/vicehook_sdk.py install --archive .build/gameplay.zip --root .build/sdk-sandbox --mock --dry-run
python3 tools/vicehook_sdk.py install --archive .build/gameplay.zip --root .build/sdk-sandbox --mock
python3 tools/vicehook_sdk.py test --lua /path/to/lua --mod-root .build/sdk-sandbox/mods/scripts/take-a-leak
python3 tools/vicehook_sdk.py install --archive .build/gameplay.zip --root .build/sdk-sandbox --mock --action uninstall
```

This builds source scripts, stages an explicitly synthetic folder, and loads the exact staged `main.lua` in the fake SDK. It does not start a game. Update uses `--action update`; old owned readiness packages can migrate without overwriting new foreign paths. Edits to owned files block update/uninstall, and unrelated saved data is preserved. Real deployment is refused before reading the selected directory. Never add a mock marker to a real game or runner folder.

For a future authorized compatible target, the SDK's documented layout is `<mods>/scripts/take-a-leak/main.lua`, beside that folder's `manifest.ini`, `profile.lua`, and `tal/` modules. ViceMenu or ViceLua loads it automatically. ViceMenu's Lua mods page can reload scripts; ViceLua watches the mod's Lua files. Another menu's version does not establish that it supplies this host. No game/runner/SDK installer or binaries are included, and this project does not install or update those components.

## Production execution authorization

The shipped `tal/authorization.lua` has **no approved production host authorizer** and denies gameplay calls. A profile's enabled/reviewed flags or a user confirmation cannot establish lawful offline story-mode. Even a manually enabled profile stays inert under the real module. The gameplay engine, mapped SDK operations and complete mock workflow remain intact: the authored test harness substitutes an explicitly in-memory authority that is not included in the Lua artifact. Unknown/online state, lost capability and transitions stop new effects; only approved safe owned cleanup can continue. Existing profile fields below describe a future integration contract, not a way to bypass authorization. See [release policy](RELEASE_POLICY.md) and [distribution review](RELEASE_AUDIT.md).

## Target profile contract

`adapters/vicehook016/mod/profile.lua` is an original configuration template, loaded with the SDK's documented local `require`. It contains no game identifiers or files. A target integrator must provide a legitimate, publicly documented implementation of the providers below, cite its mapping with `mappingSource`, and validate it in an authorized offline installation before distributing an enabled profile. Do not extract a local leaked build or substitute raw-memory/pattern hooks for missing API facts.

For an eventual approved host, the mapping configuration is `enabled=true`, `reviewedClothedAnimation=true`, `idleTaskHandoff=true`, and `animation.start`, `.loop`, `.ending` tables containing reviewed `dict`/`clip` names. Every phase must remain clothed, preserve the outfit and be interruptible. `vh.anim.exists/request/loaded` prepares dictionaries; `play` uses finite duration and `stop` always names the exact owned dictionary/clip. **SDK `anim.play` clears tasks.** This backend therefore requires a positively proven idle task handoff and continued task safety. It does not claim to preserve arbitrary background tasks. A task replacement prevents another animation phase; a stale actor generation is never mutated during cleanup. Native clip duration supplies a final bound if the Lua host stops calling frames.

`providers.world(vh, nowMs)` must return all of these fields, from known live facts rather than constant assumptions:

```lua
{
  mode = "offline_single_player", worldId = "stable-world-generation",
  ready = true, paused = false, cutscene = false, missionLocked = false,
  controlsAvailable = true, focused = true, menuOpen = false, typing = false,
  player = {
    id = "stable-player-generation", entity = nativeEntity, character = "jason",
    position = {x=0,y=0,z=0}, alive = true, onFoot = true,
    inVehicle = false, ragdoll = false, falling = false, swimming = false,
    climbing = false, inCombat = false, aiming = false, sprinting = false, arrested = false,
    taskIdle = true, taskSafe = true,
    streamOrigin = clothedFrontPosition, streamForward = unitForwardVector,
  }
}
```

The values shown describe the shape, not a valid stock safety implementation. Unknown/missing facts block. `taskIdle` is required at acquisition and checked again after loading; `taskSafe` is required throughout. `providers.sameActor(vh, entity, playerId, worldId)` must positively validate the same actor generation, including on unload. `worldId` changes on save/world replacement; actor IDs change on reuse/respawn. The provider must resolve Jason lawfully; this project supplies no model hash.

For `stream.kind="projected_arc"`, supply `providers.project(position, world) -> x,y` in normalized screen coordinates, and `providers.visible(a,b,world) -> boolean` for actual segment occlusion. Projection is not visibility. Native particles instead require `finiteEmitterReviewed=true` and `startEmitter(session,world,ttlMs,now) -> ownedToken`, `updateEmitter(token,session,world,now) -> true`, `stopEmitter(token)`. The native itself must enforce finite lifetime, not merely rely on future Lua frames.

### Optional mappings

All callbacks run synchronously on the SDK script thread. Unsupported features return false/nil; they must not borrow another mod's resources. Mutation callbacks return owned handles or lease tokens, enforce the supplied TTL themselves, and have idempotent scoped stop functions. Marking a callback as reviewed is an explicit integration responsibility, not runtime certification.

| Feature | Required providers and declarations |
| --- | --- |
| NPC snapshots | `nearby(world,radius,limit) -> array`, with at most 64 inspected. Each NPC has `id`, `entity`, `position`, `alive`, `human`, `isPlayer`, `missionProtected`, `canSeePlayer` (NPC-to-player LOS) and role `bystander`, `hostile` or `police`. Event/agency fields are `witnessedAct`, `perceivedContact`, `canIdentifySource`, `taskAvailable`, `reactionAllowed`, `hostilityAllowed` and `fleeAllowed`; only positive known facts permit the corresponding reactions. Mutations also require `sameNpc(vh,npc,worldId) -> true`. |
| Recording/offense/contact reaction | `npcTasksReviewed=true`; `record`/`stopRecord`, `offend`/`stopOffense`, `contactReaction`/`stopContactReaction`. Start signature `(session,npc,world,ttlMs,now) -> token`. Use bounded, non-damaging tasks with a proven handoff. |
| Original speech | `originalSpeechReviewed=true`; `speak(session,npc,text,ttlMs,now) -> token`, `stopSpeech(token)`. No Rockstar voice performances, ripped audio, or third-party proprietary media. Otherwise the SDK subtitle fallback is used. |
| Wanted minimum | `raiseOnlyWantedReviewed=true`; `getWanted(player) -> integer 0..5`, `raiseWanted(player,positiveDelta)`. The latter must be strictly raise-only on the script thread. The engine reads current, raises only the difference if below one, verifies the resulting floor, and does not retry failed dispatches each frame. |
| Native stream/splash sound | `nativeSoundReviewed=true`, `sound(session,phase,world,ttlMs,now)`, `stopSound(token)`; separately `nativeSplashReviewed=true`, `splash(session,hit,ttlMs,now)`, `stopSplash(token)`. No native sound identifiers are supplied. |
| File sound alternative | `sound.start/loop/ending` are optional user-owned/licensed mod-local filenames. The backend uses documented `vh.audio.play_at/move/stop`; every phase plays a finite file once; the loop-phase bed is stopped at the stream deadline. An unbounded Windows playback loop is never requested. Supply only finite files no longer than the phase budget (8 seconds maximum for the loop bed). This is Windows file playback, not the game's native mixer. No files are bundled. Missing sound is optional. |
| Trace/contact | `trace(session,world,maxRange,visibleSegments) -> hit`; `finiteOwnedContactReviewed=true`, `contact(session,hit,ttlMs,now)`, `stopContact(token)`. Clothing additionally requires `localizedClothingReviewed=true` and `preservesExistingWetness=true`. A hit contains `complete`, matching `sessionId`/`worldId`, `matchesVisibleStream`, `position`, `normal`, and kind `ground` or `npc`; NPC hits also contain `npc` and `visibleClothing=true`. Only finite owned overlays may be added/removed; retain existing wetness ownership. |

`tal.native.bind(vh, descriptor)` is an optional mapper for a profile's documented symbolic native calls. The descriptor supplies a known `NAMESPACE::NAME`, HTTPS documentation source and an ordered `args` array of `{ref="contextKey"}` or `{value=literal}`. It checks `vh.native_id`; each call requires approved live authorization and a `context.worldId` matching the host generation before invoking `vh.native` with exact arguments. It accepts no numeric native IDs, anonymous unknown hashes, memory reads or inferred pointer layouts. Catalogue presence is not evidence that the native's semantics work in an installed build; prove them before enabling a profile.

## SDK evidence and remaining integration work

The adapter accepts only ViceHook **0.16.0**, Lua API **2**, stock Lua **5.4** with 64-bit integers. Public source pin: [`b0992801087c635fb814ad86db1603e0095e791e`](https://github.com/0x000NULL/vicehook/tree/b0992801087c635fb814ad86db1603e0095e791e). Its [Lua API](https://github.com/0x000NULL/vicehook/blob/b0992801087c635fb814ad86db1603e0095e791e/docs/lua-api.md), [cookbook](https://github.com/0x000NULL/vicehook/blob/b0992801087c635fb814ad86db1603e0095e791e/docs/cookbook.md), [header declarations](https://github.com/0x000NULL/vicehook/blob/b0992801087c635fb814ad86db1603e0095e791e/sdk/inc/main.h) and [Lua template](https://github.com/0x000NULL/vicehook/tree/b0992801087c635fb814ad86db1603e0095e791e/template-lua) document the entry point, lifecycle, input, animation, file audio, overlay and subtitle calls used here. `sdk.lock.json` records the checked file identities. No SDK native table is distributed.

The public native catalogue contains mixed verification labels. It lacks a complete proven set of this mod's offline/pause/cutscene/control/actor/task facts and safe emitter/recording/contact mappings. Familiar GTA V signatures must not be assumed: some names are absent or have different argument types/counts. We have not promoted inferred names into a verified GTA VI profile. GTA V/RDR2 references in the older presentation notes remain evidence about those games only.

Newer **v0.31.0**, public commit [`d6e64257c222e4eeddc9bcbf4688bb62fdeec48a`](https://github.com/0x000NULL/vicehook/tree/d6e64257c222e4eeddc9bcbf4688bb62fdeec48a), was assessed separately through its [Lua documentation](https://github.com/0x000NULL/vicehook/blob/d6e64257c222e4eeddc9bcbf4688bb62fdeec48a/docs/lua-api.md). It adds built-in helper libraries including world drawing/projection. Its pad blocking is still documented as d-pad/A/B, and `anim.play` still clears tasks. Its world drawing also explicitly does not hide behind walls. These facts do not solve the remaining safety/asset mapping requirements. This package does not accept 0.31.0 or upgrade anything installed.

Next integration work is concrete: obtain a lawful compatible offline target and validated script host; establish complete live safety and actor-generation providers; review clothed clips and idle handoff; prove projection/LOS or a bounded emitter; then validate optional native audio, bystander recording, raise-only wanted and localized contact ownership. Record exact versions and real results. Until then the default profile stays disabled and no playable release is claimed.

Cleanup stops only registered handles and named clips, attempts all owners even after an error, and blocks new sessions while cleanup is unresolved. Timers are checked per frame; a paused/stalled host cannot be made to execute cleanup by Lua alone. Native durations/provider TTLs are therefore mandatory. SDK unload runs on reload/host shutdown, not game process exit. These are practical boundaries of this integration.
