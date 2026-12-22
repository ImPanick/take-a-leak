import { InputMapper } from '../src/input-mapper.mjs';
import { safeWorld } from '../adapters/mock-game-api.mjs';

console.log('MOCK INPUTS ONLY: no hardware polling or verified gameplay binding.');
const mapper = new InputMapper(() => true);
const context = { enabled: true, world: safeWorld(), keyboardSupported: true,
  controllerSupported: true, keyboardCanConsume: true, controllerCanConsume: true };
const frames = [
  ['released', [], []],
  ['P press', ['KeyP'], []],
  ['P held', ['KeyP'], []],
  ['P release', [], []],
  ['LB/L1 held', [], ['leftShoulder']],
  ['R3 click with LB/L1 held', [], ['leftShoulder', 'rightStickPress']],
  ['chord held', [], ['leftShoulder', 'rightStickPress']],
  ['R3 release', [], ['leftShoulder']],
  ['LB/L1 release', [], []],
];
for (const [label, keys, pad] of frames) {
  const output = mapper.update({ keyboard: { available: true, down: keys },
    controller: { connected: true, down: pad } }, context);
  console.log(`${label}: ${JSON.stringify(output)}`);
}
