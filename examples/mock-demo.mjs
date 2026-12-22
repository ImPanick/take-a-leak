import { UrinationController } from '../src/core.mjs';
import { MockGameApi, mockNpc, mockClothingImpact } from '../adapters/mock-game-api.mjs';

const api = new MockGameApi();
api.npcs = [mockNpc('civilian-1'), mockNpc('cop-1', { role: 'police' })];
Object.assign(api.capabilities, { nativeStreamSound: true, nativeSplashSound: true,
  streamTracing: true, temporaryGroundContact: true, localizedClothingWetness: true,
  preservesExistingWetness: true, contactReaction: true });
api.impact = mockClothingImpact();
const controller = new UrinationController(api, {}, { random: () => 0.5 });
console.log('MOCK ONLY: native animation/audio/contact calls are recorded; no media is rendered or played.');
controller.tick(0); // Observe a released key before accepting an activation.
let lastState = controller.status().state;
for (let now = 50; now <= 11000; now += 50) {
  api.sweep(now);
  api.input.activate = now === 50;
  const status = controller.tick(now);
  if (status.state !== lastState) {
    console.log(`${String(now).padStart(4)}ms  ${status.state}: ${status.reason}`);
    lastState = status.state;
  }
}
for (const call of api.calls.filter(call => [
  'ensureWantedLevelAtLeast', 'startNpcRecording', 'speakNpcLine', 'startAnimation',
  'setStreamSoundPhase', 'stopStream', 'reactToContact',
].includes(call.name))) console.log(JSON.stringify(call));
controller.dispose(11000);
console.log(`Sampled stream duration: ${controller.status().streamDurationMs}ms`);
console.log(`Mock wanted level: ${api.wantedLevel}; resources remaining: ${api.sessions.size}`);
