import { UrinationController } from '../src/core.mjs';
import { MockGameApi, mockNpc } from '../adapters/mock-game-api.mjs';

const api = new MockGameApi();
api.npcs = [mockNpc('civilian-1'), mockNpc('cop-1', { role: 'police' })];
const controller = new UrinationController(api);
console.log('MOCK ONLY: no game, animation, graphics or audio is loaded.');
controller.tick(0); // Observe a released key before accepting an activation.
let lastState = controller.status().state;
for (let now = 50; now <= 5000; now += 50) {
  api.input.activate = now === 50;
  const status = controller.tick(now);
  if (status.state !== lastState) {
    console.log(`${String(now).padStart(4)}ms  ${status.state}: ${status.reason}`);
    lastState = status.state;
  }
}
for (const call of api.calls.filter(call => [
  'ensureWantedLevelAtLeast', 'startNpcRecording', 'speakNpcLine',
].includes(call.name))) console.log(JSON.stringify(call));
controller.dispose(5000);
console.log(`Mock wanted level: ${api.wantedLevel}; resources remaining: ${api.sessions.size}`);
