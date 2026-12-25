import { registerAuthoredMock } from '../src/execution-authority.mjs';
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
    role: 'bystander', taskAvailable: true, reactionAllowed: true, hostilityAllowed: true,
    fleeAllowed: true, canIdentifySource: true, witnessedAct: true, perceivedContact: true, ...overrides,
  };
}

export function mockGroundImpact(overrides = {}) {
  return { kind: 'ground', complete: true, matchesVisibleStream: true, worldId: 'mock-world-1',
    position: { x: 1, y: 0, z: 0 }, normal: { x: 0, y: 0, z: 1 },
    worldGround: true, dynamicEntity: false, ...overrides };
}

export function mockClothingImpact(npc = mockNpc('contact-npc', { position: { x: 1, y: 0, z: 0 } }), overrides = {}) {
  return { kind: 'npc_clothing', complete: true, matchesVisibleStream: true, worldId: 'mock-world-1',
    position: { ...npc.position }, normal: { x: -1, y: 0, z: 0 }, npc,
    clothingVisible: true, clothingCovered: true, clothingSlot: 'mock_jacket_front', ...overrides };
}

export class MockGameApi {
  constructor() {
    this.input = { activate: false, cancel: false };
    this.world = safeWorld();
    this.authorization = { authorized: true, storyMode: true, capability: true, transitioning: false, cleanup: true };
    registerAuthoredMock(this, () => ({ ...this.authorization, mock: true,
      mode: this.world?.mode, worldId: this.world?.worldId }));
    this.capabilities = {
      nativeAnimation: true, stagedAnimation: true, localParticles: true, nonExplicitPresentation: true,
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
    this.impact = null;
    this.soundAccepted = true;
    this.contactAccepted = true;
    this.existingWetness = new Map();
    this._soundSequence = 0;
    this.npcTasks = new Map();
    this.npcDispositions = new Map();
    this.npcDispositionOwners = new Map();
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
      this.sessions.set(id, { playerId, animation: false, stream: false, npcs: new Set(),
        sounds: new Map(), contacts: new Map(), agency: new Map() });
    });
  }
  isAnimationReady(id) { return this._call('isAnimationReady', { id }, () => this.sessions.has(id) && this.ready); }
  startAnimation(id, playerId, spec) {
    return this._call('startAnimation', { id, playerId, spec }, () => {
      this.sessions.get(id).animation = true;
      this.sessions.get(id).animationPhase = spec.phase;
      this.sessions.get(id).animationDeadline = spec.expiresAtMs;
    });
  }
  stopStream(id) {
    return this._call('stopStream', { id }, () => {
      const session = this.sessions.get(id);
      if (session) session.stream = false;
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
      session.streamDeadline = spec.expiresAtMs;
    });
  }
  endSession(id) {
    return this._call('endSession', { id }, () => {
      for (const [npcId, lease] of this.sessions.get(id)?.agency ?? []) this._releaseAgency(npcId, lease);
      this.sessions.delete(id);
    });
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
  startNpcHostility(id, npcId, spec) {
    return this._call('startNpcHostility', { id, npcId, spec }, () => this._startAgency(id, npcId, spec, 'hostile'));
  }
  startNpcFlee(id, npcId, spec) {
    return this._call('startNpcFlee', { id, npcId, spec }, () => this._startAgency(id, npcId, spec, 'flee'));
  }
  _startAgency(id, npcId, spec, kind) {
    if (this.npcTasks.has(npcId)) return false;
    const lease = { kind, expiresAtMs: spec.expiresAtMs, previous: this.npcDispositions.get(npcId) };
    this.npcTasks.set(npcId, lease); this.sessions.get(id).agency.set(npcId, lease);
    if (kind === 'hostile') { this.npcDispositions.set(npcId, 'hostile'); this.npcDispositionOwners.set(npcId, lease); }
    return true;
  }
  _releaseAgency(npcId, lease) {
    if (this.npcTasks.get(npcId) === lease) this.npcTasks.delete(npcId);
    if (this.npcDispositionOwners.get(npcId) === lease) {
      if (this.npcDispositions.get(npcId) === 'hostile') {
        if (lease.previous === undefined) this.npcDispositions.delete(npcId);
        else this.npcDispositions.set(npcId, lease.previous);
      }
      this.npcDispositionOwners.delete(npcId);
    }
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
  setStreamSoundPhase(id, playerId, spec) {
    return this._call('setStreamSoundPhase', { id, playerId, spec }, () => {
      if (this.soundAccepted) this.sessions.get(id).sounds.set('stream', spec);
      return this.soundAccepted;
    });
  }
  stopStreamSound(id) {
    return this._call('stopStreamSound', { id }, () => { this.sessions.get(id)?.sounds.delete('stream'); });
  }
  traceStreamImpact(id, playerId, spec) {
    return this._call('traceStreamImpact', { id, playerId, spec }, () => {
      const result = structuredClone(this.impact);
      if (result && result.sessionId === undefined) result.sessionId = id;
      return result;
    });
  }
  applyContactEffects(id, impact, spec) {
    return this._call('applyContactEffects', { id, impact, spec }, () => {
      if (this.contactAccepted) this.sessions.get(id).contacts.set(spec.targetKey, { impact, ...spec });
      return this.contactAccepted;
    });
  }
  playSplashSound(id, impact, spec) {
    return this._call('playSplashSound', { id, impact, spec }, () => {
      if (this.soundAccepted) this.sessions.get(id).sounds.set(`splash-${++this._soundSequence}`, spec);
      return this.soundAccepted;
    });
  }
  clearContactEffects(id) {
    return this._call('clearContactEffects', { id }, () => {
      const session = this.sessions.get(id);
      session?.contacts.clear();
      if (session) for (const key of session.sounds.keys()) if (key.startsWith('splash-')) session.sounds.delete(key);
    });
  }
  reactToContact(id, npcId, spec) {
    return this._call('reactToContact', { id, npcId, spec }, () => { this.sessions.get(id).npcs.add(npcId); });
  }
  sweep(nowMs) {
    for (const session of this.sessions.values()) {
      for (const [npcId, lease] of session.agency) if (nowMs >= lease.expiresAtMs) {
        this._releaseAgency(npcId, lease); session.agency.delete(npcId);
      }
      if (nowMs >= session.streamDeadline) session.stream = false;
      if (nowMs >= session.animationDeadline) session.animation = false;
      for (const collection of [session.contacts, session.sounds]) {
        for (const [key, value] of collection) if (nowMs >= value.expiresAtMs) collection.delete(key);
      }
    }
  }
}
