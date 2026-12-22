# Animated interaction, native sound and temporary contact effects

Version 0.2 implements portable scheduling, validation, and lifecycle requests. It does **not** render an animated character, play audio, or make clothing wet. Those results require an existing legitimate offline runtime and a verified adapter with reviewed in-game assets. No GTA VI animation/particle/audio/wetness identifiers are verified or supplied. No game files or proprietary media are bundled.

## Per-act duration and phases

The controller draws once after safe activation and mandatory capability checks. With a uniform random value `U` in `[0, 1)`, the default draw is `5500 + floor(U * 2501)` milliseconds: each integer duration from 5,500 through 8,000 is represented by an equal input interval. The default source is `Math.random`, used for cosmetic variation. Inject `{ random: () => 0.5 }` as the constructor's third argument to select 6,750 ms reproducibly. Invalid samples fail before acquiring native resources. Blocked attempts do not draw, and active ticks never resample.

`streamMinMs` and `streamMaxMs` configure the range, including a fixed equal-bound range for tests. `status().streamDurationMs` reports the most recent accepted sample. The former `streamMs` setting is no longer supported.

Normal progression is:

1. Prepare all reviewed clothed native start/loop/end segments within the existing load timeout.
2. Start the native entry animation for `warmupMs` (150 ms by default).
3. Switch to the **animated loop**, start the local emitter for the sampled duration, and request native stream sound's start phase if supported.
4. After `soundLeadInMs` (100 ms), request the sound loop once. Run bounded contact and witness checks while the stream is active.
5. At the sampled deadline, stop the owned emitter, transition stream audio to its bounded end cue, and play the native ending animation for `endingMs` (300 ms).
6. Clear owned effects/audio/tasks through session cleanup, then start the existing cooldown.

`stagedAnimation: true` is mandatory alongside `nativeAnimation`, `localParticles`, and `nonExplicitPresentation`. A standing/static ped with an emitter does not qualify. An adapter may map reviewed clip segments or an equivalent supported native sequence, but must preserve clothing and animate the active loop throughout the act. No particular clip or playback flags are assumed. `isAnimationPlaying` verifies ownership of the active native task.

The emitter's `durationMs`, `maxLifetimeMs`, and monotonic `expiresAtMs` match the sample without added emission grace. Stream audio uses the same deadline; the end cue is separately bounded by `endingMs`. Animation phases have finite safety lifetimes for handoff. Host ticks may observe a deadline on the following frame, so the adapter must enforce native emitter/audio expiry independently of that observation. It must also provide unload/watchdog cleanup. The portable core alone cannot control a stopped host.

Cancel, unsafe context, native interruption, scene/actor change, bad clock, or unload bypass the cosmetic end sequence and clean up immediately. A partial mandatory native failure also triggers cleanup; failed final cleanup blocks new starts and retries idempotently.

## Optional native audio

`nativeStreamSound` plus both `setStreamSoundPhase` and `stopStreamSound` enables the original logical request `native_stream`. Start/loop/end calls return true only when accepted. A declined or failed phase disables further stream-sound requests for that act and attempts a stop. End transitions must stop the old loop before playing a bounded tail. Final cleanup stops and releases all owned handles, including uncertain partial starts.

`nativeSplashSound` plus `playSplashSound` and contact cleanup enables `native_splash` at a validated impact, with a maximum 400 ms lifetime. These are semantic keys, not native sound names or banks. Use only legitimate in-game cues exposed by the verified target. If unavailable, remain silent. Do not substitute downloaded recordings, repurpose Rockstar dialogue, or bundle any audio. Bystander speech remains original authorized voice or captions.

## Contact validation and limits

`streamTracing` and `traceStreamImpact` may supply a completed contact along the **visible owned stream**, not a camera aim ray or arbitrary nearby-NPC selection. A request is made at most every 100 ms, with a 2.5 m safety envelope around the player root; the adapter must trace the actual emitter trajectory within that envelope. It must ignore the player, retain session/world generation tags, and discard pending or late results. No contact is accepted unless `complete`, `matchesVisibleStream`, session ID, world ID, finite position and surface normal are valid.

Ground contact additionally requires positive world-ground identity and a non-dynamic surface. Clothing contact requires a living human, non-player, unprotected NPC; finite matching target position; a visible **covered** garment; and a reviewed clothing slot. Skin, missing protection facts, other surfaces, self, stale generations, hidden clothing and distant/malformed results are rejected. Recheck native entity/surface identity before dispatching the effect.

Ground effects require `temporaryGroundContact`. Clothing wetness requires **both** `localizedClothingWetness` and `preservesExistingWetness`. `applyContactEffects` returns true only if the request is accepted. Each request is local and nonpersistent, with a 0.15 m radius, 0.15 intensity increment, 0.6 maximum accumulation and at most 1,200 ms lifetime. Reuse a bounded session-owned patch for a target rather than allocating an effect every frame. Local accretion may refresh that patch only within these bounds; it must not expand into whole-body or global wetness.

Effects/splash audio are limited to one batch per 250 ms, one update per target per 500 ms, 24 batches per act, and eight distinct effect targets. Target IDs and reaction memory are bounded. End-of-stream stops tracing; final cleanup removes remaining overlays. Unsupported wetness may be skipped while supported sound or target reaction continues. A failed optional trace disables further queries for the act. Failed effect kinds and splash audio are not retried each frame.

`clearContactEffects` is required before any contact subsystem work. It cancels pending probes and removes only owned overlays, splash-audio handles and temporary water-decal handles. Mandatory `endSession` is the final backstop if an optional cleanup hook fails. Independent finite native lifetimes still apply.

## Existing wetness and ownership

The adapter must preserve preexisting outfit wetness and other mods' contributions. Prefer a separately owned local overlay. A native setter affecting a broad clothing height does **not** by itself satisfy localized patch or restoration requirements. Do not globally clear a ped's wetness to remove this effect. If independent layers or safe restoration cannot be established, advertise no clothing-wetness support and skip it.

If a reviewed ground implementation uses temporary native water decals, retain every returned handle, apply finite timeouts, cap allocation, and remove only those handles. Do not change weather, rain, whole-scene wetness, global puddles, material definitions, NPC appearance assets or saved state. No permanent decals are allowed. Existing/independently changed native state must remain intact through expiry, cancel, death and unload.

## Contact-target response

`reactToContact` is separate from bystander witnessing. A validated clothing contact may request `startled_offended` once per target per act, subject to the 15-second cross-act NPC cooldown and bounded target memory. It explicitly disallows damage and wanted-level changes. Do not force aggression, combat, pain performances or violence. It can apply even when the target was not looking at Jason, provided the garment contact is visible and valid.

Contact targets are excluded from subsequent bystander phone/gesture assignments so those tasks do not overwrite their direct response. Retire only this mod's conflicting phone/task handles before a contact response. The existing police-witness rule remains separate: a cop who can actually see the act may request a wanted level of at least one star without lowering a higher rating. The master reaction switch disables contact reactions too.

## Primary-source research: GTA V, not GTA VI

The following public Cfx native-reference sources were opened on 2026-12-22. They document interface shapes for **GTA V**. They establish no GTA VI or RDR2 compatibility, and no audio/animation/effect asset identifier was adopted from them.

| Public source | Relevant evidence and limitation |
| --- | --- |
| [Raycast request](https://github.com/citizenfx/natives/blob/master/SHAPETEST/StartShapeTestLosProbe.md), [shape-test result](https://github.com/citizenfx/natives/blob/master/SHAPETEST/GetShapeTestResult.md) | Asynchronous handle/result lifecycle with hit position, normal and entity. Pending result data is not valid contact data. A native hit alone does not identify visible clothing or ownership. |
| [Clothing wetness height](https://github.com/citizenfx/natives/blob/master/PED/SetPedWetnessHeight.md) | A clothing/outfit wetness-height setter exists in the GTA V reference. It does not document a localized impact patch or safe preservation of concurrent/preexisting wetness. No direct mapping is shipped. |
| [Add decal](https://github.com/citizenfx/natives/blob/master/GRAPHICS/AddDecal.md), [remove decal](https://github.com/citizenfx/natives/blob/master/GRAPHICS/RemoveDecal.md) | A timed world decal can return a handle for targeted removal. No numeric water-decal type or GTA VI support is assumed. |
| [Sound ID](https://github.com/citizenfx/natives/blob/master/AUDIO/GetSoundId.md), [entity playback](https://github.com/citizenfx/natives/blob/master/AUDIO/PlaySoundFromEntity.md), [coordinate playback](https://github.com/citizenfx/natives/blob/master/AUDIO/PlaySoundFromCoord.md) | Public examples of controllable entity/position sound handles; they do not identify suitable urination or splash cues. |
| [Stop sound](https://github.com/citizenfx/natives/blob/master/AUDIO/StopSound.md), [release sound ID](https://github.com/citizenfx/natives/blob/master/AUDIO/ReleaseSoundId.md) | Stop playback and release owned IDs when finished. The adapter must own handles and enforce finite lifetimes rather than leaving an uncontrolled loop. |

All rendering, actual clip selection/blending, emitter alignment, native audio availability, garment-surface visibility and native state restoration remain untested in any game. Passing mocks verifies requests, state transitions and ownership behavior only.
