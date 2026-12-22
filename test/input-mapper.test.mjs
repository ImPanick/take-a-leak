import test from 'node:test';
import assert from 'node:assert/strict';
import { DEFAULT_BINDINGS, InputMapper, validateBindings } from '../src/input-mapper.mjs';
import { UrinationController } from '../src/core.mjs';
import { MockGameApi, safeWorld } from '../adapters/mock-game-api.mjs';
import { createMappedInputReader } from '../adapters/runtime-adapter-template.mjs';

const NONE = { activate: false, cancel: false };
const ACTIVATE = { activate: true, cancel: false };
const CANCEL = { activate: false, cancel: true };

function fixture(consume = () => true, bindings = {}) {
  const requests = [];
  const mapper = new InputMapper(request => { requests.push(request); return consume(request); }, bindings);
  const raw = { keyboard: { available: true, down: [] }, controller: { connected: true, down: [] } };
  const context = { enabled: true, world: safeWorld(), keyboardSupported: true,
    controllerSupported: true, keyboardCanConsume: true, controllerCanConsume: true };
  const f = { mapper, raw, context, requests,
    tick: () => mapper.update(raw, context),
    keys: (...down) => { raw.keyboard.down = down; return f.tick(); },
    pad: (...down) => { raw.controller.down = down; return f.tick(); },
  };
  f.tick();
  return f;
}

test('proposed defaults are P, Escape and LB/L1 then right-stick click; bindings are immutable', () => {
  assert.deepEqual(DEFAULT_BINDINGS, { keyboardActivate: 'KeyP', keyboardCancel: 'Escape',
    controllerModifier: 'leftShoulder', controllerActivate: 'rightStickPress', controllerCancel: null });
  assert.ok(Object.isFrozen(validateBindings()));
});

test('P emits only a fresh press; hold and release never auto-repeat', () => {
  const f = fixture();
  assert.deepEqual(f.keys('KeyP'), ACTIVATE);
  for (let i = 0; i < 100; i++) assert.deepEqual(f.tick(), NONE);
  assert.deepEqual(f.keys(), NONE);
  assert.deepEqual(f.keys('KeyP'), ACTIVATE);
  assert.equal(f.requests.length, 2);
});

test('Escape is a fresh cancel and wins over P in the same frame', () => {
  const f = fixture();
  assert.deepEqual(f.keys('KeyP', 'Escape'), CANCEL);
  assert.equal(f.requests.length, 1);
  assert.equal(f.requests[0].kind, 'cancel');
  assert.deepEqual(f.tick(), NONE);
  assert.deepEqual(f.keys(), NONE);
});

test('held modifier alone, modifier release and stick release cannot activate', () => {
  const f = fixture();
  assert.deepEqual(f.pad('leftShoulder'), NONE);
  for (let i = 0; i < 100; i++) assert.deepEqual(f.tick(), NONE);
  assert.deepEqual(f.pad(), NONE);
  assert.equal(f.requests.length, 0);
});

test('R3 alone and adding LB after R3 is already held cannot activate', () => {
  const f = fixture();
  assert.deepEqual(f.pad('rightStickPress'), NONE);
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
  assert.deepEqual(f.pad('leftShoulder'), NONE);
  assert.deepEqual(f.pad(), NONE);
  assert.equal(f.requests.length, 0);
});

test('simultaneous modifier/stick press is ignored until a fresh stick click after modifier hold', () => {
  const f = fixture();
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
  assert.deepEqual(f.pad('leftShoulder'), NONE);
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), ACTIVATE);
});

test('LB/L1 hold followed by R3 emits one pulse and consumes the complete chord', () => {
  const f = fixture();
  f.pad('leftShoulder');
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), ACTIVATE);
  const request = f.requests[0];
  assert.deepEqual(request, { source: 'controller', kind: 'activate',
    controls: ['leftShoulder', 'rightStickPress'] });
  assert.ok(Object.isFrozen(request) && Object.isFrozen(request.controls));
  for (let i = 0; i < 100; i++) assert.deepEqual(f.tick(), NONE);
  assert.deepEqual(f.pad('leftShoulder'), NONE);
  assert.deepEqual(f.pad(), NONE);
  assert.equal(f.requests.length, 1);
});

test('LB+Y / L1+Triangle is not the default activation chord', () => {
  const f = fixture();
  f.pad('leftShoulder');
  assert.deepEqual(f.pad('leftShoulder', 'faceNorth'), NONE);
  assert.equal(f.requests.length, 0);
});

test('a keyboard key held at startup must be released before activation', () => {
  const f = fixture();
  const mapper = new InputMapper(() => true);
  f.raw.keyboard.down = ['KeyP'];
  assert.deepEqual(mapper.update(f.raw, f.context), NONE);
  f.raw.keyboard.down = [];
  mapper.update(f.raw, f.context);
  f.raw.keyboard.down = ['KeyP'];
  assert.deepEqual(mapper.update(f.raw, f.context), ACTIVATE);
});

test('a chord held at startup or reconnect must be released before a fresh click', () => {
  const f = fixture();
  f.raw.controller.connected = false;
  f.tick();
  f.raw.controller.connected = true;
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
  assert.deepEqual(f.tick(), NONE);
  f.pad('leftShoulder');
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), ACTIVATE);
});

test('keyboard availability changes cannot turn a held key into a fresh activation', () => {
  const f = fixture();
  f.raw.keyboard.available = false;
  f.keys('KeyP');
  f.raw.keyboard.available = true;
  assert.deepEqual(f.tick(), NONE);
  f.keys();
  assert.deepEqual(f.keys('KeyP'), ACTIVATE);
});

for (const [name, mutate] of [
  ['online', c => { c.world.mode = 'online'; }],
  ['unknown world', c => { c.world = null; }],
  ['cutscene', c => { c.world.cutscene = true; }],
  ['mission lock', c => { c.world.missionLocked = true; }],
  ['captured controls', c => { c.world.controlsAvailable = false; }],
  ['disabled context', c => { c.enabled = false; }],
]) {
  test(`${name} suppresses both input sources without consuming game controls`, () => {
    const f = fixture();
    mutate(f.context);
    assert.deepEqual(f.keys('KeyP'), NONE);
    f.pad('leftShoulder');
    assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
    assert.equal(f.requests.length, 0);
  });
}

for (const field of ['keyboardSupported', 'keyboardCanConsume', 'controllerSupported', 'controllerCanConsume']) {
  test(`missing positive ${field} capability prevents activation from that source`, () => {
    const f = fixture();
    delete f.context[field];
    if (field.startsWith('keyboard')) assert.deepEqual(f.keys('KeyP'), NONE);
    else {
      f.pad('leftShoulder');
      assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
    }
    assert.equal(f.requests.length, 0);
  });
}

test('reenabling a context while a key/chord is held never creates a deferred activation', () => {
  const f = fixture();
  f.context.enabled = false;
  f.keys('KeyP');
  f.pad('leftShoulder', 'rightStickPress');
  f.context.enabled = true;
  assert.deepEqual(f.tick(), NONE);
  f.keys();
  f.pad('leftShoulder');
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), ACTIVATE);
});

for (const [name, consume] of [
  ['false', () => false], ['undefined', () => undefined],
  ['throw', () => { throw new Error('unsafe conflict'); }], ['asynchronous result', () => Promise.resolve(true)],
]) {
  test(`consumption ${name} cannot activate and is not retried on hold`, () => {
    const f = fixture(consume);
    assert.deepEqual(f.keys('KeyP'), NONE);
    assert.equal(f.mapper.status().reason, 'input_not_safely_consumed');
    for (let i = 0; i < 10; i++) assert.deepEqual(f.tick(), NONE);
    assert.equal(f.requests.length, 1);
  });
}

test('bindings support a different key and configurable controller chord/cancel', () => {
  const f = fixture(() => true, { keyboardActivate: 'KeyU', keyboardCancel: 'Tab',
    controllerModifier: 'rightShoulder', controllerActivate: 'leftStickPress', controllerCancel: 'faceEast' });
  assert.deepEqual(f.keys('KeyP'), NONE);
  f.keys();
  assert.deepEqual(f.keys('KeyU'), ACTIVATE);
  f.keys();
  f.pad('rightShoulder');
  assert.deepEqual(f.pad('rightShoulder', 'leftStickPress'), ACTIVATE);
  assert.deepEqual(f.pad('faceEast'), CANCEL);
});

test('simultaneous sources emit and consume only one activation', () => {
  const f = fixture();
  f.pad('leftShoulder');
  f.raw.keyboard.down = ['KeyP'];
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), ACTIVATE);
  assert.equal(f.requests.length, 1);
});

test('an unconsumable cancel still suppresses activation from another source', () => {
  const f = fixture(request => request.kind === 'activate');
  f.pad('leftShoulder');
  f.raw.keyboard.down = ['Escape'];
  assert.deepEqual(f.pad('leftShoulder', 'rightStickPress'), NONE);
  assert.equal(f.requests.length, 1);
  assert.equal(f.requests[0].kind, 'cancel');
});

test('malformed snapshots fail closed and require a fresh release', () => {
  const f = fixture();
  f.raw.keyboard.down = ['UnknownNativeKey'];
  f.raw.controller.down = 'not-an-array';
  assert.deepEqual(f.tick(), NONE);
  assert.deepEqual(f.keys('KeyP'), NONE);
  f.raw.controller.down = [];
  f.keys();
  assert.deepEqual(f.keys('KeyP'), ACTIVATE);
});

test('missing consumption callback never produces a logical activation', () => {
  const f = fixture();
  const mapper = new InputMapper(undefined);
  mapper.update(f.raw, f.context);
  f.raw.keyboard.down = ['KeyP'];
  assert.deepEqual(mapper.update(f.raw, f.context), NONE);
});

test('configuration rejects unknown keys, invalid controls and binding collisions', () => {
  for (const bindings of [null, [], { unknown: 'x' }, { keyboardActivate: 'p' },
    { keyboardActivate: 'Escape' }, { controllerActivate: 'leftShoulder' },
    { controllerCancel: 'leftShoulder' }, { controllerModifier: 'invented' }]) {
    assert.throws(() => validateBindings(bindings));
  }
});

test('input provider integrates with the core without repeats or held-key restart after cooldown', () => {
  const f = fixture();
  const api = new MockGameApi();
  f.context.world = api.world;
  api.readInput = createMappedInputReader({ readRawInput: () => f.raw,
    readInputContext: () => f.context, consumeBindings: request => { f.requests.push(request); return true; } });
  const core = new UrinationController(api, {}, { random: () => 0 });
  core.tick(0);
  f.raw.keyboard.down = ['KeyP'];
  core.tick(50);
  for (let now = 100; now <= 11000; now += 50) core.tick(now);
  assert.equal(api.events('prepareAnimation').length, 1);
  assert.equal(core.status().state, 'idle');
  f.raw.keyboard.down = [];
  core.tick(11050);
  f.raw.keyboard.down = ['KeyP'];
  core.tick(11100);
  assert.equal(api.events('prepareAnimation').length, 2);
  f.raw.keyboard.down = [];
  f.raw.controller.down = ['leftShoulder'];
  core.tick(11150);
  f.raw.controller.down = ['leftShoulder', 'rightStickPress'];
  core.tick(11200);
  assert.equal(core.status().reason, 'cancelled');
  assert.equal(api.sessions.size, 0);
});

test('mapped input reader requires raw snapshots and a safety context', () => {
  assert.throws(() => createMappedInputReader({}));
  const f = fixture();
  const reader = createMappedInputReader({ readRawInput: () => f.raw, readInputContext: () => f.context });
  reader();
  f.raw.keyboard.down = ['KeyP'];
  assert.deepEqual(reader(), NONE);
});
