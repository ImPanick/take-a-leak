import test from 'node:test';
import assert from 'node:assert/strict';
import { UrinationController, validateConfig } from '../src/core.mjs';
import { MockGameApi, mockNpc, mockGroundImpact, mockClothingImpact } from '../adapters/mock-game-api.mjs';

function fixture({ random = () => 0, config = {}, effects = true } = {}) {
  const api = new MockGameApi();
  if (effects) Object.assign(api.capabilities, { nativeStreamSound: true, nativeSplashSound: true,
    streamTracing: true, temporaryGroundContact: true, localizedClothingWetness: true,
    preservesExistingWetness: true, contactReaction: true });
  const core = new UrinationController(api, config, { random });
  let now = 0;
  const f = { api, core, get now() { return now; },
    tick(delta = 50) { now += delta; api.sweep(now); return core.tick(now); },
    advance(duration) { for (let left = duration; left > 0;) { const step = Math.min(50, left); f.tick(step); left -= step; } },
    begin() { api.input.activate = true; f.tick(); api.input.activate = false; },
    start() { f.begin(); while (core.status().state !== 'streaming') f.tick(); return f; },
    complete() { f.advance(core.status().streamDurationMs); assert.equal(core.status().state, 'ending');
      f.advance(core.config.endingMs); return f; },
  };
  core.tick(0);
  return f;
}

test('every one of 2501 equal random buckets maps to one inclusive millisecond duration', () => {
  const seen = new Set();
  for (let bucket = 0; bucket <= 2500; bucket++) {
    const api = new MockGameApi();
    const core = new UrinationController(api, {}, { random: () => (bucket + 0.5) / 2501 });
    core.tick(0); api.input.activate = true; core.tick(1);
    assert.equal(core.status().streamDurationMs, 5500 + bucket);
    seen.add(core.status().streamDurationMs);
    core.dispose(1);
  }
  assert.equal(seen.size, 2501);
});

for (const [sample, expected] of [[0, 5500], [0.5, 6750], [1 - Number.EPSILON, 8000]]) {
  test(`random ${sample} selects ${expected}ms once and sets finite native deadlines`, () => {
    let draws = 0;
    const f = fixture({ random: () => { draws++; return sample; } }).start();
    assert.equal(draws, 1);
    assert.equal(f.core.status().streamDurationMs, expected);
    assert.equal(f.api.events('prepareAnimation')[0].spec.plannedStreamDurationMs, expected);
    const stream = f.api.events('startStream')[0].spec;
    assert.equal(stream.durationMs, expected);
    assert.equal(stream.maxLifetimeMs, expected);
    assert.equal(stream.expiresAtMs, f.now + expected);
    assert.equal(f.api.events('startAnimation')[1].spec.phaseDurationMs, expected);
    f.advance(1000);
    assert.equal(draws, 1);
    const audio = f.api.events('setStreamSoundPhase');
    assert.deepEqual(audio.map(x => x.spec.phase), ['start', 'loop']);
    assert.equal(audio[0].spec.expiresAtMs, audio[1].spec.expiresAtMs);
    assert.equal(audio[0].spec.expiresAtMs, stream.expiresAtMs);
    f.core.dispose(f.now);
  });
}

test('each accepted act draws again; blocked requests do not consume randomness', () => {
  const values = [0, 1 - Number.EPSILON];
  let draws = 0;
  const f = fixture({ random: () => values[draws++] });
  f.api.world.paused = true;
  f.begin();
  assert.equal(draws, 0);
  f.tick(250); f.api.world.paused = false;
  f.start().complete(); f.advance(f.core.config.cooldownMs);
  f.start();
  assert.equal(draws, 2);
  assert.equal(f.core.status().streamDurationMs, 8000);
});

for (const value of [-0.1, 1, Infinity, NaN, '0.5', undefined]) {
  test(`invalid injected randomness ${String(value)} fails before acquiring native resources`, () => {
    const f = fixture({ random: () => value });
    f.begin();
    assert.equal(f.core.status().state, 'cooldown');
    assert.equal(f.api.events('prepareAnimation').length, 0);
    assert.equal(f.api.sessions.size, 0);
  });
}

test('duration range validation supports a fixed test duration and rejects inverted bounds', () => {
  assert.throws(() => validateConfig({ streamMinMs: 8000, streamMaxMs: 5500 }));
  assert.throws(() => new UrinationController(new MockGameApi(), {}, { random: 4 }));
  const f = fixture({ config: { streamMinMs: 6000, streamMaxMs: 6000 } }).start();
  assert.equal(f.core.status().streamDurationMs, 6000);
});

test('native animation and audio run start/loop/end before complete scoped cleanup', () => {
  const f = fixture();
  f.api.impact = mockGroundImpact();
  f.start().complete();
  assert.deepEqual(f.api.events('startAnimation').map(c => c.spec.phase), ['start', 'loop', 'end']);
  assert.ok(f.api.events('startAnimation').every(c => c.spec.nativeOnly && c.spec.preserveOutfit && c.spec.interruptible));
  assert.deepEqual(f.api.events('prepareAnimation')[0].spec.phases, ['start', 'loop', 'end']);
  assert.deepEqual(f.api.events('setStreamSoundPhase').map(c => c.spec.phase), ['start', 'loop', 'end']);
  const stop = f.api.calls.findIndex(c => c.name === 'stopStream');
  const exit = f.api.calls.findIndex(c => c.name === 'startAnimation' && c.spec.phase === 'end');
  const cleanup = f.api.calls.findIndex(c => c.name === 'endSession');
  assert.ok(stop < exit && exit < cleanup);
  assert.equal(f.api.events('stopStreamSound').length, 1);
  assert.equal(f.api.events('clearContactEffects').length, 1);
  assert.equal(f.api.sessions.size, 0);
  assert.equal(f.core.status().reason, 'completed');
});

test('missing staged native animation support blocks the act, never a static-pose substitute', () => {
  const f = fixture();
  f.api.capabilities.stagedAnimation = false;
  f.begin();
  assert.equal(f.core.status().reason, 'required_capability_unavailable');
  assert.equal(f.api.sessions.size, 0);
});

for (const reason of ['cancel', 'death', 'scene', 'unload']) {
  test(`${reason} immediately stops owned audio/contact work and skips a cosmetic end sequence`, () => {
    const f = fixture(); f.api.impact = mockGroundImpact(); f.start();
    if (reason === 'cancel') f.api.input.cancel = true;
    if (reason === 'death') f.api.world.player.alive = false;
    if (reason === 'scene') f.api.world.worldId = 'other-world';
    if (reason === 'unload') f.core.dispose(f.now); else f.tick();
    assert.equal(f.api.sessions.size, 0);
    assert.equal(f.api.events('stopStreamSound').length, 1);
    assert.equal(f.api.events('clearContactEffects').length, 1);
    assert.equal(f.api.events('startAnimation').filter(c => c.spec.phase === 'end').length, 0);
    const count = f.api.events('applyContactEffects').length;
    f.api.impact = mockGroundImpact(); f.advance(1000);
    assert.equal(f.api.events('applyContactEffects').length, count);
  });
}

test('no optional capabilities safely preserves the animated interaction without wetness or sound', () => {
  const f = fixture({ effects: false }); f.api.impact = mockGroundImpact(); f.start().complete();
  assert.deepEqual(f.api.events('startAnimation').map(c => c.spec.phase), ['start', 'loop', 'end']);
  for (const name of ['setStreamSoundPhase', 'traceStreamImpact', 'applyContactEffects', 'playSplashSound']) {
    assert.equal(f.api.events(name).length, 0);
  }
});

test('native sound/contact cleanup methods are required before starting optional resources', () => {
  const f = fixture();
  f.api.stopStreamSound = undefined; f.api.clearContactEffects = undefined;
  f.api.impact = mockGroundImpact(); f.start();
  assert.equal(f.api.events('setStreamSoundPhase').length, 0);
  assert.equal(f.api.events('traceStreamImpact').length, 0);
});

for (const phase of ['start', 'loop', 'end']) {
  test(`partial native sound ${phase} failure is stopped and does not block animation cleanup`, () => {
    const f = fixture();
    if (phase === 'start') f.api.failNext('setStreamSoundPhase', true);
    f.start();
    if (phase === 'loop') { f.api.failNext('setStreamSoundPhase', true); f.advance(100); }
    if (phase === 'end') { f.advance(100); f.api.failNext('setStreamSoundPhase', true); f.advance(5400); }
    assert.match(f.core.status().effectsError, /setStreamSoundPhase/);
    assert.equal(f.api.sessions.get(f.core.status().sessionId).sounds.size, 0);
    f.core.dispose(f.now);
    assert.equal(f.api.sessions.size, 0);
  });
}

test('a declined sound is not replayed every tick', () => {
  const f = fixture(); f.api.soundAccepted = false; f.start(); f.advance(1000);
  assert.equal(f.api.events('setStreamSoundPhase').length, 1);
  assert.equal(f.core.status().state, 'streaming');
});

test('ground contact produces a small bounded local overlay and finite native splash audio', () => {
  const f = fixture(); f.api.impact = mockGroundImpact(); f.start();
  const effect = f.api.events('applyContactEffects')[0];
  assert.equal(effect.impact.kind, 'ground');
  assert.equal(effect.spec.radiusMeters, 0.15);
  assert.equal(effect.spec.maxAccumulation, 0.6);
  assert.equal(effect.spec.maxLifetimeMs, 1200);
  assert.equal(effect.spec.expiresAtMs, f.now + 1200);
  assert.equal(effect.spec.localOnly, true);
  assert.equal(effect.spec.persistent, false);
  assert.equal(effect.spec.preserveExistingWetness, true);
  assert.equal(f.api.events('playSplashSound')[0].spec.maxLifetimeMs, 400);
  f.api.sweep(f.now + 1200);
  const owned = f.api.sessions.get(f.core.status().sessionId);
  assert.equal(owned.contacts.size, 0);
  assert.equal([...owned.sounds.keys()].filter(k => k.startsWith('splash-')).length, 0);
});

test('valid visible clothing receives a localized overlay while existing wetness stays untouched', () => {
  const f = fixture(); f.api.impact = mockClothingImpact();
  f.api.existingWetness.set('contact-npc', 0.35);
  const baseline = [...f.api.existingWetness];
  f.start();
  const effect = f.api.events('applyContactEffects')[0];
  assert.equal(effect.impact.targetNpcId, 'contact-npc');
  assert.equal(effect.impact.clothingSlot, 'mock_jacket_front');
  assert.deepEqual([...f.api.existingWetness], baseline);
  f.core.dispose(f.now);
  assert.deepEqual([...f.api.existingWetness], baseline);
});

const invalidImpacts = [
  ['incomplete', () => mockGroundImpact({ complete: false })],
  ['stale world', () => mockGroundImpact({ worldId: 'old' })],
  ['stale session', () => mockGroundImpact({ sessionId: 'old-act' })],
  ['unmatched visible stream', () => mockGroundImpact({ matchesVisibleStream: false })],
  ['unknown surface', () => mockGroundImpact({ kind: 'vehicle' })],
  ['dynamic ground', () => mockGroundImpact({ dynamicEntity: true })],
  ['unverified ground', () => mockGroundImpact({ worldGround: undefined })],
  ['far impact', () => mockGroundImpact({ position: { x: 10, y: 0, z: 0 } })],
  ['nonfinite point', () => mockGroundImpact({ position: { x: NaN, y: 0, z: 0 } })],
  ['zero normal', () => mockGroundImpact({ normal: { x: 0, y: 0, z: 0 } })],
  ['hidden clothing', () => mockClothingImpact(undefined, { clothingVisible: false })],
  ['uncovered skin', () => mockClothingImpact(undefined, { clothingCovered: false })],
  ['missing clothing slot', () => mockClothingImpact(undefined, { clothingSlot: '' })],
  ...[['protected NPC', { missionProtected: true }], ['dead NPC', { alive: false }],
    ['player NPC', { isPlayer: true }], ['nonhuman', { human: false }], ['self', { id: 'mock-jason' }],
    ['unknown protection', { missionProtected: undefined }], ['wrong target location', { position: { x: 9, y: 0, z: 0 } }]]
    .map(([name, changes]) => [name, () => mockClothingImpact(mockNpc('target',
      { position: { x: 1, y: 0, z: 0 }, ...changes }), { position: { x: 1, y: 0, z: 0 } })]),
];
for (const [name, makeImpact] of invalidImpacts) {
  test(`${name} cannot receive wetness, splash audio or a contact reaction`, () => {
    const f = fixture(); f.api.impact = makeImpact(); f.start();
    for (const event of ['applyContactEffects', 'playSplashSound', 'reactToContact']) {
      assert.equal(f.api.events(event).length, 0);
    }
  });
}

test('clothing wetness is skipped unless preservation and localized capabilities are both positive', () => {
  for (const field of ['localizedClothingWetness', 'preservesExistingWetness']) {
    const f = fixture(); delete f.api.capabilities[field]; f.api.impact = mockClothingImpact(); f.start();
    assert.equal(f.api.events('applyContactEffects').length, 0);
    assert.equal(f.api.events('playSplashSound').length, 1);
  }
});

test('trace sampling and same-target effects are throttled, bounded and not emitted during ending', () => {
  const f = fixture(); f.api.impact = mockGroundImpact(); f.start(); f.advance(1000);
  assert.equal(f.api.events('traceStreamImpact').length, 11);
  assert.equal(f.api.events('applyContactEffects').length, 3);
  assert.equal(f.api.sessions.get(f.core.status().sessionId).contacts.size, 1);
  f.advance(4500);
  assert.equal(f.core.status().state, 'ending');
  const before = f.api.events('traceStreamImpact').length;
  f.advance(300);
  assert.equal(f.api.events('traceStreamImpact').length, before);
});

test('contact batch budget and distinct target budget cannot be exceeded', () => {
  const f = fixture({ config: { contactBatchLimit: 3, contactEffectCooldownMs: 100, contactTargetCooldownMs: 100 } });
  f.api.impact = mockGroundImpact(); f.start(); f.advance(1000);
  assert.equal(f.api.events('applyContactEffects').length, 3);
  const g = fixture({ config: { contactTargetLimit: 2, contactEffectCooldownMs: 100 } });
  for (let i = 0; i < 4; i++) {
    g.api.impact = mockClothingImpact(mockNpc(`npc-${i}`, { position: { x: 1, y: 0, z: 0 } }));
    if (i === 0) g.start(); else g.advance(100);
  }
  assert.equal(g.api.events('applyContactEffects').length, 2);
  assert.equal(g.api.events('reactToContact').length, 2);
});

test('contact-target reaction is distinct from witnessing, deduplicated, and causes no damage or wanted change', () => {
  const f = fixture();
  const npc = mockNpc('contact-npc', { position: { x: 1, y: 0, z: 0 }, canSeePlayer: false });
  f.api.npcs = [npc]; f.api.impact = mockClothingImpact(npc); f.start();
  npc.canSeePlayer = true; f.advance(1000);
  const reactions = f.api.events('reactToContact');
  assert.equal(reactions.length, 1);
  assert.equal(reactions[0].spec.kind, 'startled_offended');
  assert.equal(reactions[0].spec.damageAllowed, false);
  assert.equal(reactions[0].spec.changeWantedLevel, false);
  assert.equal(f.api.events('startNpcRecording').length, 0);
  assert.equal(f.api.wantedLevel, 0);
});

test('a later failed or declined contact hook does not stop the animated stream', () => {
  const f = fixture(); f.api.failNext('applyContactEffects', true); f.api.impact = mockGroundImpact(); f.start();
  f.advance(1000);
  assert.equal(f.api.events('applyContactEffects').length, 1);
  assert.ok(f.api.events('playSplashSound').length > 1);
  assert.equal(f.core.status().state, 'streaming');
  f.core.dispose(f.now); assert.equal(f.api.sessions.size, 0);
});

test('a failed trace disables further queries and pending/missing results create no effects', () => {
  const f = fixture(); f.api.failNext('traceStreamImpact'); f.start(); f.advance(1000);
  assert.equal(f.api.events('traceStreamImpact').length, 1);
  assert.equal(f.core.status().state, 'streaming');
  const g = fixture(); g.start(); g.advance(500);
  assert.equal(g.api.events('applyContactEffects').length, 0);
  g.core.dispose(g.now);
  assert.equal(g.api.events('clearContactEffects').length, 1);
});

test('optional cleanup failure falls back to endSession; failed final cleanup blocks restart and retries', () => {
  const f = fixture(); f.api.impact = mockGroundImpact(); f.start();
  f.api.failNext('clearContactEffects', true); f.api.failNext('endSession');
  f.api.input.cancel = true; f.tick();
  assert.equal(f.core.status().state, 'faulted');
  f.api.input = { activate: true, cancel: false }; f.tick();
  assert.equal(f.core.status().state, 'cooldown');
  assert.equal(f.api.sessions.size, 0);
  assert.equal(f.api.events('prepareAnimation').length, 1);
});

test('stream stopping failure during normal ending cleans every owned resource immediately', () => {
  const f = fixture(); f.api.impact = mockGroundImpact(); f.start(); f.api.failNext('stopStream', true);
  f.advance(5500);
  assert.equal(f.core.status().reason, 'api_error');
  assert.equal(f.api.sessions.size, 0);
});

for (const phase of ['loop', 'end']) {
  test(`partial native animation ${phase} failure cleans every resource`, () => {
    const f = fixture(); f.api.impact = mockGroundImpact();
    if (phase === 'loop') {
      f.begin(); f.tick(); f.advance(100);
      f.api.failNext('startAnimation', true); f.tick();
    } else {
      f.start(); f.api.failNext('startAnimation', true); f.advance(5500);
    }
    assert.equal(f.core.status().reason, 'api_error');
    assert.equal(f.api.sessions.size, 0);
  });
}

test('a contact reaction that partially fails is not repeated each frame or next act inside cooldown', () => {
  const f = fixture(); f.api.impact = mockClothingImpact(); f.api.failNext('reactToContact', true);
  f.start().complete(); f.advance(f.core.config.cooldownMs); f.start(); f.advance(500);
  assert.equal(f.api.events('reactToContact').length, 1);
  assert.equal(f.core.status().state, 'streaming');
});

test('master reaction switch suppresses contact reactions while allowing contact visuals', () => {
  const f = fixture({ config: { reactionsEnabled: false } }); f.api.impact = mockClothingImpact(); f.start();
  assert.equal(f.api.events('reactToContact').length, 0);
  assert.equal(f.api.events('nearbyNpcs').length, 0);
  assert.equal(f.api.events('applyContactEffects').length, 1);
});

test('disabled optional presentation never starts audio or trace work', () => {
  const f = fixture({ config: { streamSoundEnabled: false, splashSoundEnabled: false,
    contactEffectsEnabled: false, contactReactionsEnabled: false } });
  f.api.impact = mockGroundImpact(); f.start(); f.advance(500);
  assert.equal(f.api.events('setStreamSoundPhase').length, 0);
  assert.equal(f.api.events('traceStreamImpact').length, 0);
});

test('mock native watchdog expires animation, fluid, audio and contact layers even without another core tick', () => {
  const f = fixture(); f.api.impact = mockGroundImpact(); f.start(); f.advance(100);
  const owned = f.api.sessions.get(f.core.status().sessionId);
  assert.equal(owned.stream, true);
  f.api.sweep(f.now + 10000);
  assert.equal(owned.stream, false);
  assert.equal(owned.animation, false);
  assert.equal(owned.contacts.size, 0);
  assert.equal(owned.sounds.size, 0);
  f.core.dispose(f.now);
  assert.equal(f.api.sessions.size, 0);
});
