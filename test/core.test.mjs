import test from 'node:test';
import assert from 'node:assert/strict';
import { UrinationController, blockingReason, validateConfig, isActiveState } from '../src/core.mjs';
import { MockGameApi, mockNpc, safeWorld } from '../adapters/mock-game-api.mjs';
import { connectDocumentedRuntime } from '../adapters/runtime-adapter-template.mjs';

function fixture(config = {}, options = { random: () => 0 }) {
  const api = new MockGameApi();
  const core = new UrinationController(api, config, options);
  let now = 0;
  core.tick(now);
  const f = {
    api, core,
    get now() { return now; },
    tick(delta = 50) { now += delta; return core.tick(now); },
    advance(duration) {
      for (let left = duration; left > 0;) {
        const step = Math.min(50, left);
        f.tick(step);
        left -= step;
      }
      return core.status();
    },
    begin() { api.input.activate = true; return f.tick(); },
    start() {
      f.begin();
      api.input.activate = false;
      for (let i = 0; i < 100 && core.status().state !== 'streaming'; i++) f.tick();
      assert.equal(core.status().state, 'streaming');
      return f;
    },
  };
  return f;
}

test('native animation, short warmup, stream, cleanup and cooldown form a complete cycle', () => {
  const f = fixture().start();
  assert.equal(f.now, 250);
  const animation = f.api.events('startAnimation')[0].spec;
  const stream = f.api.events('startStream')[0].spec;
  assert.equal(animation.nativeOnly, true);
  assert.equal(animation.preserveOutfit, true);
  assert.equal(animation.interruptible, true);
  assert.equal(stream.localOnly, true);
  assert.equal(stream.anatomicalGeometry, false);
  assert.equal(stream.persistentDecals, false);
  assert.equal(stream.maxLifetimeMs, 5500);
  f.advance(5499);
  assert.equal(f.core.status().state, 'streaming');
  f.tick(1);
  assert.equal(f.core.status().state, 'ending');
  assert.equal(f.api.sessions.get(f.core.status().sessionId).stream, false);
  f.advance(f.core.config.endingMs);
  assert.equal(f.core.status().reason, 'completed');
  assert.equal(f.api.sessions.size, 0);
  assert.equal(f.core.status().cooldownRemainingMs, 2000);
  f.advance(2000);
  assert.equal(f.core.status().state, 'idle');
});

test('stream cannot begin before animation readiness and the full warmup', () => {
  const f = fixture();
  f.api.ready = false;
  f.begin();
  f.api.input.activate = false;
  f.advance(300);
  assert.equal(f.api.events('startAnimation').length, 0);
  f.api.ready = true;
  f.tick();
  f.advance(149);
  assert.equal(f.api.events('startStream').length, 0);
  f.tick(1);
  assert.equal(f.core.status().state, 'streaming');
});

for (const phase of ['preparing', 'warmup', 'streaming', 'ending']) {
  test(`cancel cleans owned resources in ${phase}`, () => {
    const f = fixture();
    if (phase === 'streaming' || phase === 'ending') {
      f.start();
      if (phase === 'ending') f.advance(f.core.status().streamDurationMs);
    }
    else {
      f.begin();
      if (phase === 'warmup') { f.api.input.activate = false; f.tick(); }
    }
    assert.equal(f.core.status().state, phase);
    f.api.input.cancel = true;
    f.tick();
    assert.equal(f.core.status().reason, 'cancelled');
    assert.equal(f.api.sessions.size, 0);
  });
}

test('activation toggles cancel immediately, even inside the activation debounce window', () => {
  const f = fixture();
  f.begin();
  f.api.input.activate = false;
  f.tick(1);
  f.api.input.activate = true;
  f.tick(1);
  assert.equal(f.core.status().reason, 'cancelled');
});

test('a held startup key and simultaneous cancel cannot activate', () => {
  const api = new MockGameApi();
  api.input.activate = true;
  const core = new UrinationController(api);
  for (let time = 0; time <= 1000; time += 50) core.tick(time);
  assert.equal(api.events('prepareAnimation').length, 0);
  api.input.activate = false;
  core.tick(1050);
  api.input = { activate: true, cancel: true };
  core.tick(1100);
  assert.equal(api.events('prepareAnimation').length, 0);
});

test('blocked input bounce is consumed and a fresh release/press is required', () => {
  const f = fixture();
  f.api.world.player.character = 'other';
  f.begin();
  f.api.input.activate = false;
  f.tick();
  f.api.world.player.character = 'jason';
  f.begin(); // 100ms after prior edge, below debounce.
  assert.equal(f.core.status().state, 'idle');
  f.advance(500); // Holding does not retrigger after the debounce expires.
  assert.equal(f.api.sessions.size, 0);
  f.api.input.activate = false;
  f.tick();
  f.begin();
  assert.equal(f.core.status().state, 'preparing');
});

test('cooldown consumes presses and does not restart a held key', () => {
  const f = fixture().start();
  f.api.input.cancel = true;
  f.tick();
  f.api.input = { activate: true, cancel: false };
  f.advance(2500);
  assert.equal(f.api.events('prepareAnimation').length, 1);
  f.api.input.activate = false;
  f.tick();
  f.begin();
  assert.equal(f.api.events('prepareAnimation').length, 2);
});

const unsafeWorlds = [
  ['online', w => { w.mode = 'online'; }],
  ['unknown mode', w => { delete w.mode; }],
  ['world not ready', w => { w.ready = false; }],
  ['missing world identity', w => { delete w.worldId; }],
  ['pause', w => { w.paused = true; }],
  ['cutscene', w => { w.cutscene = true; }],
  ['mission', w => { w.missionLocked = true; }],
  ['controls captured', w => { w.controlsAvailable = false; }],
  ['no player', w => { w.player = null; }],
  ['wrong character', w => { w.player.character = 'lucia'; }],
  ['dead', w => { w.player.alive = false; }],
  ['not on foot', w => { w.player.onFoot = false; }],
  ['invalid position', w => { w.player.position.x = NaN; }],
  ...['inVehicle', 'ragdoll', 'falling', 'swimming', 'climbing', 'inCombat', 'aiming', 'sprinting', 'arrested']
    .map(flag => [flag, w => { w.player[flag] = true; }]),
  ['unknown safety fact', w => { delete w.player.inCombat; }],
];
for (const [name, mutate] of unsafeWorlds) {
  test(`${name} blocks starts and interrupts an existing stream`, () => {
    const blocked = fixture();
    mutate(blocked.api.world);
    blocked.begin();
    assert.equal(blocked.api.events('prepareAnimation').length, 0);
    const running = fixture().start();
    mutate(running.api.world);
    running.tick();
    assert.equal(running.api.sessions.size, 0);
    assert.equal(running.core.status().state, 'cooldown');
  });
}

test('no spatial whitelist: a safe on-foot location can be anywhere', () => {
  const f = fixture();
  f.api.world.player.position = { x: -50000, y: 87000, z: 1400 };
  f.start();
  assert.equal(f.api.events('startStream').length, 1);
});

for (const capability of ['nativeAnimation', 'stagedAnimation', 'localParticles', 'nonExplicitPresentation']) {
  test(`missing ${capability} capability prevents resource acquisition`, () => {
    const f = fixture();
    delete f.api.capabilities[capability];
    f.begin();
    assert.equal(f.core.status().reason, 'required_capability_unavailable');
    assert.equal(f.api.sessions.size, 0);
  });
}

test('asset loading is bounded, and readiness at the timeout boundary does not start', () => {
  const f = fixture();
  f.api.ready = false;
  f.begin();
  f.api.input.activate = false;
  f.advance(2450);
  f.api.ready = true;
  f.tick(50);
  assert.equal(f.core.status().reason, 'animation_load_timeout');
  assert.equal(f.api.events('startAnimation').length, 0);
  assert.equal(f.api.sessions.size, 0);
});

test('a late asset completion after cancellation cannot start an animation', () => {
  const f = fixture();
  f.api.ready = false;
  f.begin();
  f.api.input = { activate: false, cancel: true };
  f.tick();
  f.api.ready = true;
  f.api.input.cancel = false;
  f.advance(3000);
  assert.equal(f.api.events('startAnimation').length, 0);
});

test('native animation interruption immediately removes its stream', () => {
  const f = fixture().start();
  f.api.sessions.get(f.core.status().sessionId).animation = false;
  f.tick();
  assert.equal(f.core.status().reason, 'animation_interrupted');
  assert.equal(f.api.sessions.size, 0);
});

for (const field of ['player', 'world']) {
  test(`${field} identity replacement ends ownership of old resources`, () => {
    const f = fixture().start();
    if (field === 'player') f.api.world.player.id = 'replacement';
    else f.api.world.worldId = 'replacement';
    f.tick();
    assert.equal(f.core.status().reason, 'player_or_world_changed');
    assert.equal(f.api.sessions.size, 0);
  });
}

test('long frame gaps stop the effect instead of advancing stale gameplay', () => {
  const f = fixture().start();
  f.tick(501);
  assert.equal(f.core.status().reason, 'tick_gap');
  assert.equal(f.api.sessions.size, 0);
});

for (const time of [NaN, Infinity, -1, 0]) {
  test(`invalid/regressing clock ${String(time)} cleans up and latches a fault`, () => {
    const f = fixture().start();
    f.core.tick(time);
    assert.equal(f.core.status().reason, 'invalid_clock');
    assert.equal(f.core.status().state, 'faulted');
    assert.equal(f.api.sessions.size, 0);
    f.tick();
    assert.equal(f.core.status().state, 'faulted');
  });
}

for (const method of ['readInput', 'readWorld', 'getCapabilities', 'prepareAnimation',
  'isAnimationReady', 'startAnimation', 'isAnimationPlaying', 'startStream']) {
  test(`${method} failure, including partial resource starts, cleans the session`, () => {
    const f = fixture();
    if (['isAnimationReady', 'startAnimation'].includes(method)) {
      f.begin(); f.api.input.activate = false;
    } else if (['isAnimationPlaying', 'startStream'].includes(method)) {
      f.begin(); f.api.input.activate = false; f.tick();
      f.advance(100);
    }
    f.api.failNext(method, ['prepareAnimation', 'startAnimation', 'startStream'].includes(method));
    if (['readInput', 'readWorld', 'getCapabilities', 'prepareAnimation'].includes(method)) f.begin();
    else f.tick();
    assert.equal(f.core.status().reason, 'api_error');
    assert.equal(f.api.sessions.size, 0);
  });
}

for (const afterEffect of [false, true]) {
  test(`cleanup failure (afterEffect=${afterEffect}) blocks new sessions and retries idempotently`, () => {
    const f = fixture().start();
    f.api.failNext('endSession', afterEffect);
    f.api.input.cancel = true;
    f.tick();
    assert.equal(f.core.status().state, 'faulted');
    const prepareCount = f.api.events('prepareAnimation').length;
    f.api.input = { activate: true, cancel: false };
    f.tick();
    assert.equal(f.core.status().state, 'cooldown');
    f.tick(2500); // No release was observed during cleanup/cooldown.
    assert.equal(f.api.events('prepareAnimation').length, prepareCount);
    assert.equal(f.api.sessions.size, 0);
    assert.equal(f.api.events('endSession').length, 2);
  });
}

test('malformed input fails closed while an effect is active', () => {
  const f = fixture().start();
  f.api.input.activate = undefined;
  f.tick();
  assert.equal(f.core.status().reason, 'api_error');
  assert.equal(f.api.sessions.size, 0);
});

for (const phase of ['idle', 'preparing', 'warmup', 'streaming', 'ending']) {
  test(`dispose is idempotent in ${phase} and no later input can restart`, () => {
    const f = fixture();
    if (phase === 'streaming' || phase === 'ending') {
      f.start();
      if (phase === 'ending') f.advance(f.core.status().streamDurationMs);
    }
    else if (phase !== 'idle') {
      f.begin();
      if (phase === 'warmup') { f.api.input.activate = false; f.tick(); }
    }
    f.core.dispose(f.now);
    const count = f.api.calls.length;
    f.core.dispose(f.now);
    f.api.input.activate = true;
    f.tick();
    assert.equal(f.core.status().state, 'disposed');
    assert.equal(f.api.sessions.size, 0);
    assert.equal(f.api.calls.length, count);
  });
}

test('failed unload cleanup remains retryable and then becomes disposed', () => {
  const f = fixture().start();
  f.api.failNext('endSession');
  f.core.dispose(f.now);
  assert.equal(f.core.status().state, 'faulted');
  f.tick();
  assert.equal(f.core.status().state, 'disposed');
  assert.equal(f.api.sessions.size, 0);
});

test('civilians record and exclaim on the first stream scan, once per witness', () => {
  const f = fixture();
  f.api.npcs = [mockNpc('alice'), mockNpc('bob'), mockNpc('alice')];
  f.start();
  assert.deepEqual(f.api.events('startNpcRecording').map(c => c.npcId), ['alice', 'bob']);
  assert.equal(f.api.events('speakNpcLine')[0].line.text, 'What the fuck!?');
  assert.equal(f.api.events('speakNpcLine')[0].line.originalVoiceOnly, true);
  f.advance(2000);
  assert.equal(f.api.events('startNpcRecording').length, 2);
  assert.equal(f.api.events('speakNpcLine').length, 2);
  assert.equal(f.api.events('reactToOffense').length, 0); // Do not overwrite a phone task with a gesture.
});

for (const existing of [0, 1, 2, 3, 4, 5]) {
  test(`visible cops ensure one star once without lowering existing wanted level ${existing}`, () => {
    const f = fixture();
    f.api.wantedLevel = existing;
    f.api.npcs = [mockNpc('cop-a', { role: 'police' }), mockNpc('cop-b', { role: 'police' })];
    f.start();
    assert.equal(f.api.wantedLevel, Math.max(1, existing));
    assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 1);
    f.advance(1500);
    assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 1);
    assert.equal(f.api.events('startNpcRecording').length, 0);
    f.core.dispose(f.now);
    assert.equal(f.api.wantedLevel, Math.max(1, existing));
  });
}

test('a newly arriving cop bypasses civilian reaction cooldown and the per-scan civilian limit', () => {
  const f = fixture({ maxNpcsPerScan: 1, reactionCooldownMs: 5000 });
  f.api.npcs = Array.from({ length: 10 }, (_, n) => mockNpc(`civilian-${n}`));
  f.start();
  assert.equal(f.api.events('startNpcRecording').length, 1);
  f.api.npcs.push(mockNpc('new-cop', { role: 'police' }));
  f.advance(100);
  assert.equal(f.api.wantedLevel, 1);
});

test('NPC-to-player line of sight and 3D radius are required for civilians and cops', () => {
  const f = fixture({ reactionRadiusMeters: 5 });
  f.api.npcs = [
    mockNpc('hidden', { canSeePlayer: false }),
    mockNpc('hidden-cop', { role: 'police', canSeePlayer: false }),
    mockNpc('far', { position: { x: 5.01, y: 0, z: 0 } }),
    mockNpc('upstairs-cop', { role: 'police', position: { x: 0, y: 0, z: 6 } }),
    mockNpc('boundary', { position: { x: 3, y: 4, z: 0 } }),
  ];
  f.start();
  assert.deepEqual(f.api.events('startNpcRecording').map(c => c.npcId), ['boundary']);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 0);
});

test('dead, protected, nonhuman, player and malformed NPCs cannot become witnesses', () => {
  const f = fixture();
  f.api.npcs = [
    mockNpc('dead', { alive: false }), mockNpc('animal', { human: false }),
    mockNpc('player', { isPlayer: true }), mockNpc('mission', { missionProtected: true }),
    mockNpc('mock-jason'), mockNpc('invalid', { position: { x: Infinity, y: 0, z: 0 } }),
    mockNpc('unknown', { canSeePlayer: undefined }), mockNpc('role', { role: 'unknown' }), null,
  ];
  f.start();
  assert.equal(f.api.events('startNpcRecording').length, 0);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 0);
});

test('unsupported recording and speech gracefully fall back to an offended gesture and caption', () => {
  const f = fixture();
  f.api.capabilities.npcRecording = false;
  f.api.capabilities.npcSpeech = false;
  f.api.npcs = [mockNpc('civilian')];
  f.start();
  assert.equal(f.api.events('startNpcRecording').length, 0);
  assert.equal(f.api.events('speakNpcLine').length, 0);
  assert.equal(f.api.events('reactToOffense')[0].spec.kind, 'offended');
  assert.equal(f.api.events('showNpcCaption').length, 1);
});

for (const throws of [false, true]) {
  test(`declined/failed recording and speech (throws=${throws}) preserve safe task ownership`, () => {
    const f = fixture();
    f.api.npcs = [mockNpc('civilian')];
    if (throws) {
      f.api.failNext('startNpcRecording');
      f.api.failNext('speakNpcLine');
    } else {
      f.api.recordingAccepted = false;
      f.api.speechAccepted = false;
    }
    f.start();
    assert.equal(f.api.events('reactToOffense').length, throws ? 0 : 1); // An uncertain start cannot be overwritten.
    assert.equal(f.api.events('showNpcCaption').length, 1);
    f.advance(1000);
    assert.equal(f.api.events('speakNpcLine').length, 1);
    assert.equal(f.core.status().state, 'streaming');
  });
}

test('no optional witness methods is a supported degradation', () => {
  const f = fixture();
  f.api.npcs = [mockNpc('civilian'), mockNpc('cop', { role: 'police' })];
  for (const name of ['startNpcRecording', 'speakNpcLine', 'showNpcCaption', 'ensureWantedLevelAtLeast', 'reactToOffense']) {
    f.api[name] = undefined;
  }
  f.start();
  assert.equal(f.core.status().lastError, null);
  assert.equal(f.api.wantedLevel, 0);
});

test('uncertain wanted request is attempted only once, even if it throws after applying', () => {
  const f = fixture();
  f.api.npcs = [mockNpc('cop', { role: 'police' })];
  f.api.failNext('ensureWantedLevelAtLeast', true);
  f.start();
  f.advance(1000);
  assert.equal(f.api.wantedLevel, 1);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 1);
  assert.equal(f.core.status().state, 'streaming');
});

test('witness cooldown spans sessions, while each new act can trigger a cop consequence', () => {
  const f = fixture();
  f.api.npcs = [mockNpc('civilian'), mockNpc('cop', { role: 'police' })];
  f.start();
  f.advance(f.core.status().streamDurationMs + f.core.config.endingMs + f.core.config.cooldownMs);
  f.start();
  assert.equal(f.api.events('startNpcRecording').length, 1);
  assert.equal(f.api.events('speakNpcLine').length, 1);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 2);
});

test('bounded witness memory cannot evict a recent witness and replay chatter', () => {
  const f = fixture({ npcMemoryLimit: 1, npcCooldownMs: 100 });
  f.api.npcs = [mockNpc('a'), mockNpc('b')];
  f.start();
  f.advance(1000);
  assert.equal(f.api.events('startNpcRecording').length, 1);
});

test('confrontation and police warnings are explicit optional capabilities', () => {
  const f = fixture({ allowConfrontation: true, allowPoliceWarning: true });
  f.api.npcs = [mockNpc('angry', { role: 'hostile' }), mockNpc('cop', { role: 'police' })];
  f.start();
  assert.deepEqual(f.api.events('reactToOffense').map(c => c.spec.kind), ['confront', 'police_warning']);
  assert.ok(f.api.events('reactToOffense').every(c => !c.spec.damageAllowed && !c.spec.changeWantedLevel));
});

test('disabled reactions do not scan, speak, record or change wanted level', () => {
  const f = fixture({ reactionsEnabled: false });
  f.api.npcs = [mockNpc('cop', { role: 'police' }), mockNpc('civilian')];
  f.start();
  f.advance(1000);
  assert.equal(f.api.events('nearbyNpcs').length, 0);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length, 0);
});

test('NPC query failure disables only optional reactions for this session', () => {
  const f = fixture();
  f.api.failNext('nearbyNpcs');
  f.start();
  f.advance(1000);
  assert.equal(f.api.events('nearbyNpcs').length, 1);
  assert.equal(f.core.status().state, 'streaming');
  assert.match(f.core.status().reactionError, /nearbyNpcs/);
});

test('configuration rejects typos, nonfinite numbers, unsafe ranges and wrong types', () => {
  for (const config of [{ cooldown: 3 }, { streamMinMs: Infinity }, { streamMinMs: 8000, streamMaxMs: 5500 }, { cooldownMs: -1 },
    { reactionRadiusMeters: 101 }, { maxNpcsPerScan: 1.5 }, { reactionsEnabled: 'yes' }, null]) {
    assert.throws(() => validateConfig(config));
  }
  assert.equal(validateConfig({ reactionRadiusMeters: 4.5 }).reactionRadiusMeters, 4.5);
  assert.throws(() => new UrinationController({}));
});

test('runtime seam uses the same portable API and unloads the session', () => {
  const api = new MockGameApi();
  const host = connectDocumentedRuntime(api);
  host.onTick(0);
  api.input.activate = true;
  host.onTick(50);
  assert.equal(host.status().state, 'preparing');
  host.onUnload(50);
  assert.equal(host.status().state, 'disposed');
  assert.equal(api.sessions.size, 0);
});

test('2000 deterministic mixed frames preserve state, safety and ownership invariants', () => {
  const f = fixture();
  let seed = 71823;
  const random = () => { seed = (1664525 * seed + 1013904223) >>> 0; return seed / 2 ** 32; };
  for (let n = 0; n < 2000; n++) {
    f.api.world = safeWorld();
    if (random() < 0.06) f.api.world.player.ragdoll = true;
    if (random() < 0.03) f.api.world.mode = 'online';
    if (random() < 0.01) f.api.world.cutscene = true;
    f.api.input = { activate: random() < 0.12, cancel: random() < 0.02 };
    f.tick(25);
    const active = isActiveState(f.core.status().state);
    assert.equal(f.api.sessions.size, active ? 1 : 0);
    if (active) assert.equal(blockingReason(f.api.world), null);
    for (const session of f.api.sessions.values()) {
      if (session.stream) {
        assert.equal(session.animation, true);
        assert.equal(f.core.status().state, 'streaming');
      }
    }
  }
  f.core.dispose(f.now);
  assert.equal(f.api.sessions.size, 0);
});
