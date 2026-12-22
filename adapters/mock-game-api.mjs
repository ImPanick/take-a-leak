// Diagnostic fake only: renders nothing, loads no game, touches no external process.
export function safeWorld() {
  return {
    mode: 'offline_single_player', worldId: 'mock-world-1', ready: true,
    paused: false, cutscene: false, missionLocked: false, controlsAvailable: true,
    player: {
      id: 'mock-jason', character: 'jason', position: { x: 0, y: 0, z: 0 },
      alive: true, onFoot: true, inVehicle: false, ragdoll: false,
      falling: false, swimming: false, climbing: false, inCombat: false,
      aiming: false, sprinting: false, arrested: false,
    },
  };
}

export function mockNpc(id, overrides = {}) {
  return {
    id, position: { x: 3, y: 0, z: 0 }, alive: true, human: true,
    isPlayer: false, missionProtected: false, canSeePlayer: true,
    role: 'bystander', ...overrides,
  };
}

export class MockGameApi {
  constructor() {
    this.input = { activate: false, cancel: false };
    this.world = safeWorld();
    this.capabilities = {
      nativeAnimation: true, localParticles: true, nonExplicitPresentation: true,
      npcReactions: ['offended', 'confront', 'police_warning'],
      npcRecording: true, npcSpeech: true, npcCaptions: true, wantedLevel: true,
    };
    this.npcs = [];
    this.sessions = new Map();
    this.calls = [];
    this.failures = new Map();
    this.ready = true;
    this.recordingAccepted = true;
    this.speechAccepted = true;
    this.wantedLevel = 0;
  }

  failNext(method, afterEffect = false) { this.failures.set(method, { afterEffect }); }

  _call(name, payload = {}, effect = () => undefined) {
    this.calls.push({ name, ...payload });
    const failure = this.failures.get(name);
    this.failures.delete(name);
    if (failure && !failure.afterEffect) throw new Error(`mock ${name} failed`);
    const result = effect();
    if (failure) throw new Error(`mock ${name} failed after effect`);
    return result;
  }

  events(name) { return this.calls.filter(call => call.name === name); }
  readInput() { return this._call('readInput', {}, () => ({ ...this.input })); }
  readWorld() { return this._call('readWorld', {}, () => structuredClone(this.world)); }
  getCapabilities() { return this._call('getCapabilities', {}, () => structuredClone(this.capabilities)); }
  prepareAnimation(id, playerId, spec) {
    return this._call('prepareAnimation', { id, playerId, spec }, () => {
      if (this.sessions.size) throw new Error('overlapping sessions');
      this.sessions.set(id, { playerId, animation: false, stream: false, npcs: new Set() });
    });
  }
  isAnimationReady(id) { return this._call('isAnimationReady', { id }, () => this.sessions.has(id) && this.ready); }
  startAnimation(id, playerId, spec) {
    return this._call('startAnimation', { id, playerId, spec }, () => {
      this.sessions.get(id).animation = true;
    });
  }
  isAnimationPlaying(id) {
    return this._call('isAnimationPlaying', { id }, () => this.sessions.get(id)?.animation === true);
  }
  startStream(id, playerId, spec) {
    return this._call('startStream', { id, playerId, spec }, () => {
      const session = this.sessions.get(id);
      if (!session?.animation) throw new Error('stream requires an owned playing animation');
      session.stream = true;
    });
  }
  endSession(id) {
    return this._call('endSession', { id }, () => { this.sessions.delete(id); });
  }
  nearbyNpcs(radiusMeters, limit) {
    // Deliberately unfiltered: the core must recheck safety, distance and witnesses.
    return this._call('nearbyNpcs', { radiusMeters, limit }, () => structuredClone(this.npcs));
  }
  reactToOffense(id, npcId, spec) {
    return this._call('reactToOffense', { id, npcId, spec }, () => { this.sessions.get(id).npcs.add(npcId); });
  }
  startNpcRecording(id, npcId, spec) {
    return this._call('startNpcRecording', { id, npcId, spec }, () => {
      if (this.recordingAccepted) this.sessions.get(id).npcs.add(npcId);
      return this.recordingAccepted;
    });
  }
  speakNpcLine(id, npcId, line) {
    return this._call('speakNpcLine', { id, npcId, line }, () => this.speechAccepted);
  }
  showNpcCaption(id, npcId, line) { return this._call('showNpcCaption', { id, npcId, line }); }
  ensureWantedLevelAtLeast(id, minimum) {
    return this._call('ensureWantedLevelAtLeast', { id, minimum }, () => {
      this.wantedLevel = Math.max(this.wantedLevel, minimum);
      return this.wantedLevel;
    });
  }
}
