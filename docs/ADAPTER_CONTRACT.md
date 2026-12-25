# Game API adapter contract

The executable contract is described by `src/game-api.d.ts`, the integration seam is `adapters/runtime-adapter-template.mjs`, and the reference fake is `adapters/mock-game-api.mjs`. None is a GTA VI adapter. API calls must stay on the existing host's script thread, use its public supported interface, and avoid process injection, executable modification, signature scanning, or access-control workarounds.

## State and input

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> preparing: fresh activate + safe world + capabilities
    preparing --> warmup: native asset ready
    warmup --> streaming: short warmup elapsed
    streaming --> ending: sampled duration elapsed / stop stream
    ending --> cooldown: native end phase elapsed
    preparing --> cooldown: cancel / unsafe / timeout / API error
    warmup --> cooldown: cancel / unsafe / interruption
    streaming --> cooldown: cancel / unsafe / interruption
    ending --> cooldown: cancel / unsafe / interruption
    cooldown --> idle: cooldown elapsed
    cooldown --> faulted: cleanup failure
    faulted --> cooldown: cleanup succeeds
    idle --> disposed: unload
```

Cleanup failure can enter `faulted` from any active phase. An invalid or regressing clock also latches `faulted`; recreate the controller only after successful cleanup. `disposed` is terminal. A failed dispose remains retryable by keeping the same controller and calling `tick` or `dispose` again with a valid clock.

Pass monotonic elapsed milliseconds into each host tick. No wall clock, timers, DOM, Node imports, filesystem, or network are used by the core. The maximum accepted active tick gap defaults to 500 ms. A stalled host needs its own watchdog; core cleanup happens only when code runs again.

`readInput` returns current **levels**, not repeated key events: explicit `activate` and `cancel` booleans. A released activation must be observed before the first start and after cleanup. Rising activation toggles cancellation while active; dedicated cancel has no debounce delay. Cancel wins if both inputs are down. Cooldown consumes input edges so holding a key cannot restart automatically. Do not capture input while typing in menus or chat; report unavailable controls instead.

`readWorld` must provide fresh explicit safety facts. Unknown mode is not offline mode. `worldId` changes on save/load/restart; entity IDs include a generation so a reused native handle cannot identify a different actor. Convert native positions to meters. Map the real Jason identity to semantic `character: 'jason'` only after verification. Recheck entity identity and current safety immediately before each native side effect, since the world can change between calls.

### Keyboard and controller input mapper

`src/input-mapper.mjs` and `createMappedInputReader` provide an optional input seam. The host implements `InputProvider` from the type contract and uses the returned reader as `GameApi.readInput`. Proposed defaults are physical key code `KeyP`, cancel key `Escape`, controller modifier `leftShoulder`, and activation `rightStickPress`. These logical controller names mean LB + right-stick click or L1 + R3 after a real adapter maps them. The controller candidate remains unverified; LB+Y / L1+Triangle is not the default. A controller cancel button is configurable and defaults to null, with the activation chord serving as the stop toggle.

Return level snapshots in `RawInputState`, using the documented logical names; poll only supported controls. The mapper emits one-frame pulses on fresh presses. For the controller, the modifier must have been down on the prior frame and still be down when the stick is freshly clicked. Modifier-only, simultaneous modifier/click, release, held-repeat, reconnect-held, and reenable-held frames cannot activate. Fresh-press detection combines with the core's existing debounce/cooldown.

`InputMappingContext` must positively state `enabled`, source support, and that source's `CanConsume` capability, alongside a fresh safe `world`. Unknown facts disable that source. Before emitting a pulse the mapper calls `consumeBindings` with the source, action kind, and every conflicting control in that binding. The host must synchronously return true only after it can safely consume that complete input set. Missing methods, false/undefined/async returns, or exceptions yield no activation and require a fresh release. Do not advertise consumption merely because buttons can be read. Verify the loadout wheel, menu transitions, and native input conflicts in the legitimate runtime first. If that cannot be done, leave the mapping disabled.

Cancellation takes priority across sources, including when its game input could not be safely consumed; a competing activation is suppressed that frame. No hardware libraries, OS hooks, key injection, or runner-specific controls are supplied. The raw-input mock demo is entirely synthetic.

## Mandatory capabilities and resources

Advertise `nativeAnimation`, `stagedAnimation`, `localParticles`, and `nonExplicitPresentation` only after verifying the real runtime interface, lawful game access, mapped start/animated-loop/end segments, and their presentation. A static pose with an emitter does not meet the staged-animation requirement. There are no native identifiers in the core. `non_explicit_relief`, `cartoon_arc`, and `clothed_front` are semantic keys, not strings to pass to an engine native.

`prepareAnimation` queues native asset loading under a session ID and returns immediately. `isAnimationReady` returns true only for that live session. Preparation has a 2.5-second timeout. Async loading must check cancellation/generation tokens before completion; late work must not attach to a dead session.

`startAnimation` receives start, loop, and end phases on normal completion, each with an intended phase duration, finite native lifetime, and preserved outfit. Preparation must load all reviewed segments. Keep the owned entry task alive through handoff, animate the loop throughout the sampled duration, and use the bounded end segment. `isAnimationPlaying` reports ownership of this exact task. Interruptions end the stream on the next tick. Report failure rather than substituting an unreviewed clip or static pose. [Presentation details](PRESENTATION.md) cover timing, native sound, and contact effects.

`startStream` creates the local clothed-front cartoon emitter with a hard sampled duration/deadline. `stopStream` idempotently stops the owned emitter before the ending animation. It must not expose anatomy, alter clothing, create network effects, or persist decals. Coordinate transforms and collision tracing along the visible stream belong in the adapter. No emitter asset or native bone ID is assumed. Optional contact overlays are separately owned, localized and finite.

`endSession` is mandatory and idempotent, including after partial starts. It invalidates pending requests, stops owned animation and emitter handles, cancels owned NPC tasks/captions, removes any owned phone props, and releases only this mod's asset references and temporary control changes. Stop only the animation/task still owned by the session. Avoid global task clearing, deleting existing NPC props, or resetting unrelated controls. Do not revert the wanted rating: it is the requested gameplay consequence.

Version 0.2 cleanup must also cancel pending traces, stop/release owned audio handles, remove owned temporary decal/contact handles, and restore only this mod's wetness contributions while preserving preexisting wetness. `stopStreamSound` and `clearContactEffects` are optional explicit cleanup hooks, with mandatory `endSession` as the final backstop even if an optional hook throws. The default production adapter list remains empty.

If any mandatory API call throws, the core attempts cleanup. If cleanup throws, the core retains the session and blocks new starts while retrying cleanup. Optional calls expose `reactionError` and degrade without stopping the main gag. An adapter should keep an independent registry for host unload, entity deletion, and watchdog cleanup; every effect also receives a finite maximum lifetime. No portable library can guarantee cleanup after its host process has stopped executing.

## Witness behavior

`nearbyNpcs(radius, 64)` returns at most 64 nearby candidate snapshots. Prefer a stable nearest-first selection that includes in-range police. The core rechecks finite 3D distance, native NPC-to-player line of sight, living human status, non-player identity, mission protection, and known role. Camera visibility is not a witness check. Newly eligible witnesses are processed only while streaming.

Scans default to 100 ms and the first scan is on the first stream frame. The core checks visible cops before civilian batch throttling. If supported, `ensureWantedLevelAtLeast(sessionId, 1)` atomically applies `max(currentWantedLevel, 1)` using the runtime's supported API. Never implement this as “add one star” or an unconditional set-to-one. The core issues one request per act, even with multiple cops. A failed or uncertain request is not replayed every frame. Lack of this capability means there is no wanted change; do not invent a native binding.

Each civilian attempts phone recording and the original text “What the fuck!?”. `startNpcRecording` returns true only if accepted. It may use an existing supported native phone/scenario task without distributing a phone model. Successful recording suppresses the fallback gesture so the phone task is not immediately overwritten. `speakNpcLine` uses an original independently authorized voice; it must never repurpose Rockstar recordings. Return false when unavailable. `showNpcCaption` supplies the text fallback when supported. If both speech and captions are absent, an available offended gesture is the visual fallback when recording is unavailable. Missing optional methods or capabilities do not stop the stream.

Hostile confrontation and police warnings are abstract optional `reactToOffense` kinds. They are opt-in and bounded, with `damageAllowed: false`; this prototype does not request attacks or modify global NPC relationships. Wanted changes occur only through the distinct monotonic wanted API.

Witness identity is deduplicated per act and across acts using world/entity IDs. A global batch cooldown defaults to 300 ms and an NPC cooldown to 15 seconds. Memory is bounded at 512 witnesses; when full, new civilian actions are skipped rather than evicting a recent witness and replaying chatter. At most six NPC actions occur per batch. A query failure disables further witness queries for that act, while individual optional call failures permit other fallbacks. Already played speech and applied wanted consequences are not undone on cancel.

## Before enabling a real adapter

Record the public runtime documentation, supported game/runtime versions, entrypoint and mods path, license/access requirements, actual native animation dictionary and clip, emitter mapping, task ownership strategy, and each supported optional capability. Visually verify no nudity and no outfit changes. Exercise cancellation, death, vehicle entry, animation interruption, scene changes, NPC visibility, existing wanted levels, and unload in the legitimate offline runtime. Run the portable tests against the adapter's own harness. Only then add a reviewed production installer manifest. The current prototype has not completed these runtime checks.


## Civilian encounter decisions (0.5)

[The NPC reaction contract](NPC_REACTIONS.md) specifies 30% witness / 60% victim defaults, a single seeded actor roll, one hostile request per act by default, live event/agency facts, optional capability flags, scoped task/disposition ownership, finite expiry and cancellation. Unknown event/context facts must suppress NPC mutations. Native hostility and fleeing remain disabled without a verified legitimate mapping.


## Approved execution authority

No production authorizer is approved. `src/execution-authority.mjs` admits only explicitly registered authored in-memory mocks; an arbitrary API object, self-reported proof or user confirmation stays inert. The runtime adapter seam cannot approve a production runtime through configuration. Before adding one, implement/review a genuinely documented host query for authorized offline story-mode and safe scoped cleanup. Authorization is checked before input/host callbacks and again at effect dispatch, with world-generation matching. See [permanent release policy](RELEASE_POLICY.md).
