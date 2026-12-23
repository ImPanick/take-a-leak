# Civilian encounter reactions

Version 0.5.0 adds the same original seeded reaction policy to the JavaScript core and Lua gameplay engine. It is exercised offline through both entry points. Native hostility/fleeing mappings are not verified or enabled by the shipped SDK profile.

## Chances and limits

| Setting | Default | Allowed values |
| --- | --- | --- |
| `witnessHostilityProbability` | 0.30 | 0 through 1 |
| `victimHostilityProbability` | 0.60 | 0 through 1 |
| `maxHostileReactions` | 1 | Integer 0 through 3 |
| `reactionSeed` | 1337 | Integer 0 through 2147483646 |

Use these as portable controller configuration or Lua `profile.settings` keys. Zero probability never requests hostility; one always qualifies an eligible actor's roll, subject to capability, agency and the encounter cap. The cap covers the entire act, not just currently active tasks. A failed or declined hostile dispatch still consumes its reserved slot because the start may be uncertain. The actual rate of hostile actions can therefore be lower than the configured roll probability. This avoids automatic crowd fights.

Each actor gets one deterministic roll per encounter, keyed by seed, act sequence, world generation and stable actor identity. The two implementations produce matching UTF-8 test vectors. Scan order, duplicate entries and repeated frames cannot reroll it, and reaction decisions do not consume the separate stream-duration random source. This is ordinary non-security game randomness.

A direct victim uses the higher threshold against that same stored roll. For example, a roll of 0.49 does not qualify at 30%, but qualifies at 60% after verified direct contact. An already dispatched hostile outcome is never dispatched again, including after contact, expiry or a failed native call. A previous nonhostile task is not replayed; a later direct-contact upgrade can happen only after its 3-second lease window and a fresh positive task/context check. If the recording or another task is still active, escalation waits or is skipped. No task is forcibly replaced to satisfy the chance.

## Genuine events and NPC agency

Witnesses need the existing live, human, non-player, unprotected-actor checks, configured distance and NPC-to-player line of sight. Additionally, `witnessedAct=true` must positively identify perception of the current act, rather than merely seeing Jason nearby. Contact victims need a complete, matching visible-stream trace, visible clothing, bounded distance and valid session/world identity. They also need `perceivedContact=true`, plus sight of Jason or `canIdentifySource=true`. Unknown facts fail closed. Invalid proximity, a stale trace or an unperceived event creates no reaction roll.

All task-changing reactions require `taskAvailable=true` and `reactionAllowed=true`. These mean a scoped task can be acquired without interrupting an active task and the actor's current context permits a reaction. `hostilityAllowed=true` is a further positive context decision, and `fleeAllowed=true` permits a safe fleeing response. A future provider must recheck these facts on acquisition. Mission entities, active task owners, existing combat/hostility, protected scenes or unknown state must not be overridden. Already hostile actors are excluded from the random civilian-conversion policy.

Police never enter the civilian lottery. They retain the witnessed one-star minimum logic, which never lowers an existing rating and is attempted once per act. Civilians cannot change wanted level through a hostility/fleeing request.

## Distinct alternatives

When the reviewed agency capability is present, a nonhostile witness selects one supported primary task: recording, disgust or fleeing. Direct victims choose disgust or fleeing. Selection derives from the stored actor roll; it does not add another random draw. Unsupported choices are removed, and explicit context vetoes remain authoritative. Original speech or a caption can accompany the choice without replacing its task. Speech mappings must be audio-only with respect to the primary task.

Older adapters without the new agency capability keep the supported recording/disgust fallback order and cannot request hostility or fleeing. A recording exception is an uncertain partial start: the core does not overwrite it with another gesture. An explicit false decline can use the disgust fallback.

## Optional host mapping contract

The portable API adds `npcAgency`, `npcHostility` and `npcFlee` capability flags, plus `startNpcHostility(sessionId,npcId,spec)` and `startNpcFlee(sessionId,npcId,spec)`. The existing `endSession` must release their owned leases even after partial failures. Specs provide a finite 3-second deadline, an 8-metre limit, `respectExistingTasks=true`, `allowWeapons=false`, `forceDamage=false`, `changeWantedLevel=false`, and `scopedDisposition=true`.

A hostility request permits a contextual hostile disposition/confrontation. It does not force an attack or damage, grant weapons, modify global relationship groups, or permanently rewrite an NPC. The NPC scheduler can decline the request. Any temporary disposition must retain its baseline ownership and be restored only while still owned. If another task or disposition replaces it, cleanup must preserve the replacement. Fleeing uses a scoped finite task with the same ownership rules.

The Lua SDK backend requires `npcAgencyReviewed=true`, `npcTasksReviewed=true`, a live `sameNpc` validator, a `providers.clearAgency(sessionId)` scoped cleanup backstop, and separately `hostilityReviewed=true` or `fleeReviewed=true`. Provide `providers.hostile(session,npc,world,ttlMs,now,spec)` / `stopHostile(token)` or `providers.flee(...)` / `stopFlee(token)`. A start returns only an owned token; a decline returns nil/false. Native/provider lifetimes must expire without relying on another Lua frame. Stop callbacks are idempotent and must preserve a foreign replacement. The session backstop must also release partial starts that threw before returning a token, and is required before the agency capability can be enabled. These names are our provider interface, not claimed ViceHook native functions.

The public SDK documentation has not established a safe concrete native mapping for these operations. No native identifiers or undocumented bindings are guessed. The supplied flags remain false. Setting a reviewed flag is an integration responsibility, not proof of live compatibility. See [the Lua guide](LUA_GAMEPLAY.md) for the target-profile requirements and SDK source pin.

## Evidence

The fixed-seed sample of 10,000 distinct actor identities produces 3,005 witness qualifications (30.05%) and 5,991 direct-victim qualifications (59.91%) before context/cap filtering. Both languages assert those exact counts. Tests also cover 0%/100%, threshold equality, event eligibility, duplicate identities, witness-to-victim reuse, occupied tasks, optional capability failures, crowd limits, police separation, finite expiry, partial starts, cancellation and preserving foreign replacements. These are mock/domain results, not observed game behavior.
