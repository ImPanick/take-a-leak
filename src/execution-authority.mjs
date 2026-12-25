// Original offline execution boundary. No production authorizer is approved yet.
// Mock registration is for authored in-memory harnesses, never an ownership attestation.
const mockObservers = new WeakMap();
export function registerAuthoredMock(host, observe) {
  if (!host || typeof observe !== 'function') throw new TypeError('Authored mock observer required');
  mockObservers.set(host, observe);
}
export function executionStatus(host) {
  const observe = mockObservers.get(host);
  if (!observe) return { allowed: false, cleanup: false, reason: 'execution_authorization_unavailable' };
  let proof;
  try { proof = observe(); } catch { return { allowed: false, cleanup: false, reason: 'execution_authorization_unavailable' }; }
  const worldId = typeof proof?.worldId === 'string' && proof.worldId.length > 0 ? proof.worldId : null;
  const offline = proof?.mode === 'offline_single_player';
  const allowed = proof?.mock === true && offline && proof.authorized === true && proof.storyMode === true &&
    proof.capability === true && proof.transitioning === false && worldId !== null;
  return { allowed, worldId, cleanup: proof?.mock === true && proof.cleanup === true,
    reason: !offline ? 'offline_single_player_required' : worldId === null ? 'world_unavailable' : 'execution_authorization_unavailable' };
}
const cleanupMethods = new Set(['endSession', 'stopStream', 'stopStreamSound', 'clearContactEffects']);
export function guardGameApi(host, scope) {
  const cache = new Map();
  return new Proxy(host, { get(target, key) {
    const value = Reflect.get(target, key);
    if (typeof value !== 'function') return value;
    if (!cache.has(key)) cache.set(key, (...args) => {
      const proof = executionStatus(target);
      const permitted = cleanupMethods.has(key) ? proof.cleanup : proof.allowed && (!scope() || scope() === proof.worldId);
      if (!permitted) throw new Error('Execution authorization denied: ' + String(key));
      return value.apply(target, args);
    });
    return cache.get(key);
  } });
}
