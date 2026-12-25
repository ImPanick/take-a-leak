import { UrinationController } from '../src/core.mjs';
import { InputMapper } from '../src/input-mapper.mjs';

// Integration seam. No production host authorizer is approved; arbitrary/profile-confirmed APIs stay inert.
// Authored in-memory mocks register their isolated authority in execution-authority.mjs.
// Implement GameApi on an existing legitimate, documented offline runtime.
// The host owns key bindings, native identifiers, effect handles and watchdogs.
export function connectDocumentedRuntime(gameApi, config = {}, options = {}) {
  const controller = new UrinationController(gameApi, config, options);
  return Object.freeze({
    // Call every host script tick, with monotonic elapsed milliseconds.
    onTick: nowMs => controller.tick(nowMs),
    // Call before unload/reload, and on native host shutdown hooks.
    // If faulted, retain this object and retry cleanup; do not create a new controller.
    onUnload: nowMs => controller.dispose(nowMs),
    status: () => controller.status(),
  });
}

// Optional input seam for an existing verified host. No hardware polling is supplied.
// Implement InputProvider from game-api.d.ts, then use this as GameApi.readInput.
export function createMappedInputReader(inputProvider, bindings = {}) {
  if (typeof inputProvider?.readRawInput !== 'function' ||
      typeof inputProvider?.readInputContext !== 'function') {
    throw new TypeError('A documented raw input and context provider is required');
  }
  const mapper = new InputMapper(request => inputProvider.consumeBindings?.(request), bindings);
  return () => mapper.update(inputProvider.readRawInput(), inputProvider.readInputContext());
}
