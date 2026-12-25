// Original portable logic. No engine imports, native hashes, game files or assets.
// See game-api.d.ts and docs/ADAPTER_CONTRACT.md before writing a real adapter.
import { SessionPresentation } from './session-presentation.mjs';
import { executionStatus, guardGameApi } from './execution-authority.mjs';
import { EncounterReactions } from './encounter-reactions.mjs';

export const DEFAULT_CONFIG = Object.freeze({
  warmupMs: 150,
  streamMinMs: 5500,
  streamMaxMs: 8000,
  endingMs: 300,
  cooldownMs: 2000,
  inputDebounceMs: 200,
  loadTimeoutMs: 2500,
  maxTickGapMs: 500,
  reactionsEnabled: true,
  reactionRadiusMeters: 10,
  reactionScanMs: 100,
  reactionCooldownMs: 300,
  npcCooldownMs: 15000,
  maxNpcsPerScan: 6,
  npcMemoryLimit: 512,
  witnessHostilityProbability: 0.30,
  victimHostilityProbability: 0.60,
  maxHostileReactions: 1,
  reactionSeed: 1337,
  allowConfrontation: false,
  allowPoliceWarning: false,
  policeWitnessWantedEnabled: true,
  civilianRecordingEnabled: true,
  civilianSpeechEnabled: true,
  streamSoundEnabled: true,
  splashSoundEnabled: true,
  contactEffectsEnabled: true,
  contactReactionsEnabled: true,
  soundLeadInMs: 100,
  contactTraceMs: 100,
  contactEffectCooldownMs: 250,
  contactTargetCooldownMs: 500,
  contactLifetimeMs: 1200,
  contactBatchLimit: 24,
  contactTargetLimit: 8,
});

const RANGES = {
  warmupMs: [0, 5000], streamMinMs: [100, 10000], streamMaxMs: [100, 10000],
  endingMs: [1, 2000], cooldownMs: [1, 60000],
  inputDebounceMs: [1, 2000], loadTimeoutMs: [1, 10000], maxTickGapMs: [1, 2000],
  reactionRadiusMeters: [0.1, 100], reactionScanMs: [100, 10000],
  reactionCooldownMs: [1, 60000], npcCooldownMs: [1, 120000],
  maxNpcsPerScan: [1, 16], npcMemoryLimit: [1, 4096],
  witnessHostilityProbability: [0, 1], victimHostilityProbability: [0, 1],
  maxHostileReactions: [0, 3], reactionSeed: [0, 2147483646],
  soundLeadInMs: [0, 1000], contactTraceMs: [50, 2000],
  contactEffectCooldownMs: [100, 5000], contactTargetCooldownMs: [100, 10000],
  contactLifetimeMs: [100, 3000], contactBatchLimit: [1, 64], contactTargetLimit: [1, 32],
};
const REQUIRED_API = [
  'readInput', 'readWorld', 'getCapabilities', 'prepareAnimation',
  'isAnimationReady', 'startAnimation', 'isAnimationPlaying',
  'startStream', 'stopStream', 'endSession',
];
const ACTIVE = new Set(['preparing', 'warmup', 'streaming', 'ending']);
let controllerSequence = 0;

export function validateConfig(overrides = {}) {
  if (!overrides || typeof overrides !== 'object' || Array.isArray(overrides)) {
    throw new TypeError('Configuration must be an object');
  }
  for (const key of Object.keys(overrides)) {
    if (!Object.hasOwn(DEFAULT_CONFIG, key)) throw new TypeError(`Unknown configuration: ${key}`);
  }
  const config = { ...DEFAULT_CONFIG, ...overrides };
  for (const [key, value] of Object.entries(config)) {
    if (typeof DEFAULT_CONFIG[key] === 'boolean') {
      if (typeof value !== 'boolean') throw new TypeError(`${key} must be boolean`);
    } else {
      const [min, max] = RANGES[key];
      if (!Number.isFinite(value) || value < min || value > max ||
          (!['reactionRadiusMeters', 'witnessHostilityProbability', 'victimHostilityProbability'].includes(key) && !Number.isInteger(value))) {
        throw new RangeError(`${key} must be ${min}..${max}${['reactionRadiusMeters', 'witnessHostilityProbability', 'victimHostilityProbability'].includes(key) ? '' : ' (integer)'}`);
      }
    }
  }
  if (config.streamMinMs > config.streamMaxMs) throw new RangeError('streamMinMs must not exceed streamMaxMs');
  return Object.freeze(config);
}

function validId(value) {
  return typeof value === 'string' && value.length > 0 && value.length <= 128;
}

function validPosition(p) {
  return p != null && [p.x, p.y, p.z].every(Number.isFinite);
}

// Missing/unknown safety facts always block activation and end an active session.
export function blockingReason(world) {
  if (world?.mode !== 'offline_single_player') return 'offline_single_player_required';
  if (world.ready !== true || !validId(world.worldId)) return 'world_unavailable';
  if (world.paused !== false) return 'paused_or_unknown';
  if (world.cutscene !== false) return 'cutscene_or_unknown';
  if (world.missionLocked !== false) return 'mission_locked_or_unknown';
  if (world.controlsAvailable !== true) return 'controls_unavailable';
  const player = world.player;
  if (!player || !validId(player.id) || !validPosition(player.position)) return 'player_unavailable';
  if (player.character !== 'jason') return 'jason_required';
  if (player.alive !== true) return 'not_alive';
  if (player.onFoot !== true) return 'not_on_foot';
  for (const flag of ['inVehicle', 'ragdoll', 'falling', 'swimming', 'climbing',
    'inCombat', 'aiming', 'sprinting', 'arrested']) {
    if (player[flag] !== false) return `${flag}_or_unknown`;
  }
  return null;
}

export class UrinationController {
  constructor(api, overrides = {}, { random = Math.random } = {}) {
    for (const method of REQUIRED_API) {
      if (typeof api?.[method] !== 'function') throw new TypeError(`GameApi.${method} is required`);
    }
    this._hostApi = api;
    this.api = guardGameApi(api, () => this._session?.worldId);
    this.config = validateConfig(overrides);
    if (typeof random !== 'function') throw new TypeError('random must be a function');
    this._random = random;
    this._prefix = `gtu-${++controllerSequence}`;
    this._sequence = 0;
    this._state = 'idle';
    this._reason = 'ready';
    this._session = null;
    this._lastNow = null;
    this._phaseAt = 0;
    this._cooldownUntil = 0;
    this._previousActivate = false;
    this._inputArmed = false;
    this._lastEdgeAt = -Infinity;
    this._lastReactionAt = -Infinity;
    this._npcHistory = new Map();
    this._disposeRequested = false;
    this._clockFault = false;
    this._lastError = null;
    this._reactionError = null;
    this._effectsError = null;
    this._sampledDurationMs = null;
    this._contactHistory = new Map();
  }

  status() {
    return Object.freeze({
      state: this._state,
      reason: this._reason,
      sessionId: this._session?.id ?? null,
      cooldownRemainingMs: Math.max(0, this._cooldownUntil - (this._lastNow ?? 0)),
      lastError: this._lastError,
      reactionError: this._reactionError,
      effectsError: this._session?.presentation?.error ?? this._effectsError,
      streamDurationMs: this._sampledDurationMs,
      hostileReactions: this._session?.encounter?.hostileCount ?? 0,
    });
  }

  _acceptClock(nowMs) {
    if (!Number.isFinite(nowMs) || nowMs < 0 || (this._lastNow !== null && nowMs < this._lastNow)) {
      this._clockFault = true;
      this._finish('invalid_clock', this._lastNow ?? 0);
      return false;
    }
    return true;
  }

  _finish(reason, nowMs) {
    this._reason = reason;
    this._inputArmed = false; // Require a release after stop/fault before another activation.
    if (this._session) {
      try {
        this._session.presentation?.cleanup();
        this._effectsError = this._session.presentation?.error ?? this._effectsError;
        // Session is retained if cleanup throws; new starts remain blocked.
        this.api.endSession(this._session.id);
        this._session = null;
      } catch (error) {
        this._lastError = String(error?.message ?? error);
        this._state = 'faulted';
        return;
      }
    }
    if (this._disposeRequested) this._state = 'disposed';
    else if (this._clockFault) this._state = 'faulted';
    else {
      this._state = 'cooldown';
      this._cooldownUntil = nowMs + this.config.cooldownMs;
    }
  }

  tick(nowMs) {
    if (this._state === 'disposed') return this.status();
    if (!this._acceptClock(nowMs)) return this.status();
    const gap = this._lastNow === null ? 0 : nowMs - this._lastNow;
    this._lastNow = nowMs;
    if (this._state === 'faulted') {
      if (this._session) this._finish(this._reason, nowMs);
      return this.status();
    }
    try {
      const authorization = executionStatus(this._hostApi);
      if (!authorization.allowed) {
        if (this._session) this._finish(authorization.reason, nowMs);
        else this._reason = authorization.reason;
        this._inputArmed = false;
        this._previousActivate = false;
        return this.status();
      }
      if (this._session && authorization.worldId !== this._session.worldId) {
        this._finish('player_or_world_changed', nowMs);
        return this.status();
      }
      const input = this.api.readInput();
      if (typeof input?.activate !== 'boolean' || typeof input?.cancel !== 'boolean') {
        throw new TypeError('readInput must return explicit activate/cancel booleans');
      }
      const rising = input.activate && !this._previousActivate;
      this._previousActivate = input.activate;
      if (!input.activate) this._inputArmed = true;
      const trigger = this._inputArmed && rising && nowMs - this._lastEdgeAt >= this.config.inputDebounceMs;
      if (rising) this._lastEdgeAt = nowMs;

      if (this._state === 'cooldown') {
        if (nowMs < this._cooldownUntil) return this.status();
        this._state = 'idle';
        this._reason = 'ready';
      }

      const world = this.api.readWorld();
      const blocked = blockingReason(world);
      if (this._session) {
        if (blocked) this._finish(blocked, nowMs);
        else if (world.worldId !== this._session.worldId || world.player.id !== this._session.playerId) {
          this._finish('player_or_world_changed', nowMs);
        } else if (input.cancel || rising) this._finish('cancelled', nowMs);
        else if (gap > this.config.maxTickGapMs) this._finish('tick_gap', nowMs);
        else this._advance(world, nowMs);
      } else if (trigger && !input.cancel) {
        if (blocked) this._reason = blocked;
        else this._begin(world, nowMs);
      }
    } catch (error) {
      this._lastError = String(error?.message ?? error);
      this._finish('api_error', nowMs);
    }
    return this.status();
  }

  _begin(world, nowMs) {
    const capabilities = this.api.getCapabilities();
    if (capabilities?.nativeAnimation !== true || capabilities?.localParticles !== true ||
        capabilities?.nonExplicitPresentation !== true || capabilities?.stagedAnimation !== true) {
      this._reason = 'required_capability_unavailable';
      return;
    }
    const sample = this._random();
    if (!Number.isFinite(sample) || sample < 0 || sample >= 1) {
      throw new RangeError('random must return a finite value in [0, 1)');
    }
    this._sampledDurationMs = this.config.streamMinMs +
      Math.floor(sample * (this.config.streamMaxMs - this.config.streamMinMs + 1));
    this._session = {
      id: `${this._prefix}-${++this._sequence}`,
      playerId: world.player.id,
      worldId: world.worldId,
      capabilities,
      nextScanAt: nowMs,
      reactionsDisabled: false,
      wantedAttempted: false,
      witnesses: new Set(),
      streamDurationMs: this._sampledDurationMs,
    };
    this._session.encounter = new EncounterReactions({ seed: this.config.reactionSeed,
      encounterId: this._sequence, worldId: world.worldId, playerId: world.player.id,
      witnessProbability: this.config.witnessHostilityProbability, victimProbability: this.config.victimHostilityProbability,
      maxHostile: this.config.maxHostileReactions, limit: this.config.npcMemoryLimit });
    this._session.chatter = new Set();
    this._session.presentation = new SessionPresentation(this.api, this._session, this.config, this._contactHistory,
      (npc, context, now) => this._contactReaction(npc, context, now));
    this._effectsError = null;
    this._reactionError = null;
    this._phaseAt = nowMs;
    this._state = 'preparing';
    this._reason = 'loading_native_animation';
    this.api.prepareAnimation(this._session.id, world.player.id, Object.freeze({
      key: 'non_explicit_relief',
      nativeOnly: true,
      preserveOutfit: true,
      timeoutMs: this.config.loadTimeoutMs,
      phases: Object.freeze(['start', 'loop', 'end']),
      plannedStreamDurationMs: this._session.streamDurationMs,
    }));
  }

  _advance(world, nowMs) {
    const session = this._session;
    if (this._state === 'preparing') {
      if (nowMs - this._phaseAt >= this.config.loadTimeoutMs) {
        this._finish('animation_load_timeout', nowMs);
      } else if (this.api.isAnimationReady(session.id) === true) {
        this._animationPhase('start', this.config.warmupMs, nowMs);
        this._state = 'warmup';
        this._reason = 'native_animation';
        this._phaseAt = nowMs;
      }
      return;
    }
    if (this._state === 'ending' && nowMs - this._phaseAt >= this.config.endingMs) {
      this._finish('completed', nowMs);
      return;
    }
    if (this.api.isAnimationPlaying(session.id) !== true) {
      this._finish('animation_interrupted', nowMs);
      return;
    }
    if (this._state === 'warmup' && nowMs - this._phaseAt >= this.config.warmupMs) {
      this._animationPhase('loop', session.streamDurationMs, nowMs);
      this.api.startStream(session.id, session.playerId, Object.freeze({
        key: 'cartoon_arc', anchor: 'clothed_front', localOnly: true,
        rgba: Object.freeze([1, 0.82, 0.16, 0.7]),
        maxDistanceMeters: 1.5, widthMeters: 0.025,
        durationMs: session.streamDurationMs,
        maxLifetimeMs: session.streamDurationMs,
        expiresAtMs: nowMs + session.streamDurationMs,
        anatomicalGeometry: false, persistentDecals: false,
      }));
      this._state = 'streaming';
      this._reason = 'stylized_stream';
      this._phaseAt = nowMs;
      session.presentation.start(nowMs);
    }
    if (this._state === 'streaming') {
      const remaining = session.streamDurationMs - (nowMs - this._phaseAt);
      if (remaining <= 0) {
        this.api.stopStream(session.id);
        session.presentation.end(nowMs);
        this._animationPhase('end', this.config.endingMs, nowMs);
        this._state = 'ending';
        this._reason = 'native_animation_end';
        this._phaseAt = nowMs;
      } else {
        session.presentation.tick(world, nowMs, remaining);
        this._react(world, nowMs);
      }
    }
  }

  _animationPhase(phase, phaseDurationMs, nowMs) {
    const session = this._session;
    this.api.startAnimation(session.id, session.playerId, Object.freeze({
      key: 'non_explicit_relief', phase, phaseDurationMs, nativeOnly: true,
      preserveOutfit: true, interruptible: true,
      maxLifetimeMs: phaseDurationMs + this.config.maxTickGapMs * 2,
      expiresAtMs: nowMs + phaseDurationMs + this.config.maxTickGapMs * 2,
    }));
  }

  _reactionFor(npc, supported) {
    if (npc.role === 'hostile' && this.config.allowConfrontation && supported.has('confront')) return 'confront';
    if (npc.role === 'police' && this.config.allowPoliceWarning && supported.has('police_warning')) return 'police_warning';
    return supported.has('offended') ? 'offended' : null;
  }

  _react(world, nowMs) {
    const session = this._session;
    if (!this.config.reactionsEnabled || session.reactionsDisabled || nowMs < session.nextScanAt) return;
    session.nextScanAt = nowMs + this.config.reactionScanMs;
    const supported = new Set(Array.isArray(session.capabilities.npcReactions)
      ? session.capabilities.npcReactions.filter(k => ['offended', 'confront', 'police_warning'].includes(k)) : []);
    const caps = session.capabilities;
    if (typeof this.api.nearbyNpcs !== 'function') return;
    try {
      for (const [id, at] of this._npcHistory) {
        if (nowMs - at >= this.config.npcCooldownMs) this._npcHistory.delete(id);
      }
      for (const [id, at] of this._contactHistory) {
        if (nowMs - at >= this.config.npcCooldownMs) this._contactHistory.delete(id);
      }
      const candidates = this.api.nearbyNpcs(this.config.reactionRadiusMeters, 64);
      if (!Array.isArray(candidates)) throw new TypeError('nearbyNpcs must return an array');
      const eligible = [];
      const seen = new Set();
      for (const npc of candidates.slice(0, 64)) {
        if (!validId(npc?.id) || seen.has(npc.id) || npc.id === world.player.id ||
            npc.alive !== true || npc.human !== true || npc.isPlayer !== false ||
            npc.missionProtected !== false || npc.canSeePlayer !== true || npc.witnessedAct !== true ||
            !['bystander', 'hostile', 'police'].includes(npc.role) || !validPosition(npc.position)) continue;
        seen.add(npc.id);
        const distance = Math.hypot(npc.position.x - world.player.position.x,
          npc.position.y - world.player.position.y, npc.position.z - world.player.position.z);
        if (distance <= this.config.reactionRadiusMeters) eligible.push({ npc, distance });
      }
      eligible.sort((a, b) => a.distance - b.distance || a.npc.id.localeCompare(b.npc.id));
      // Cops are checked before civilian throttling, even in a crowded scene.
      if (this.config.policeWitnessWantedEnabled && !session.wantedAttempted &&
          caps.wantedLevel === true && typeof this.api.ensureWantedLevelAtLeast === 'function' &&
          eligible.some(({ npc }) => npc.role === 'police')) {
        session.wantedAttempted = true;
        this._optional(() => this.api.ensureWantedLevelAtLeast(session.id, 1));
      }
      if (nowMs - this._lastReactionAt < this.config.reactionCooldownMs) return;
      let reacted = 0;
      for (const { npc } of eligible) {
        const key = JSON.stringify([world.worldId, npc.id]);
        if (this._npcHistory.has(key) || this._contactHistory.has(key) || session.witnesses.has(npc.id) ||
            session.presentation.contactTargets.has(npc.id)) continue;
        if (this._npcHistory.size >= this.config.npcMemoryLimit ||
            session.witnesses.size >= this.config.npcMemoryLimit) break;
        const kind = this._reactionFor(npc, supported);
        // Mark before dispatch: a partially failed optional call must not be replayed.
        this._npcHistory.set(key, nowMs);
        session.witnesses.add(npc.id);
        this._lastReactionAt = nowMs;
        if (npc.role === 'bystander') this._civilian(npc, world, nowMs, 'witness', supported);
        else if (npc.taskAvailable === true && npc.reactionAllowed === true) {
          if (npc.role !== 'police') this._dialogue(npc);
          if (kind && typeof this.api.reactToOffense === 'function') {
            this._optional(() => this.api.reactToOffense(session.id, npc.id, Object.freeze({
              kind, targetPlayerId: session.playerId, maxDurationMs: 3000,
              damageAllowed: false, changeWantedLevel: false,
            })));
          }
        }
        if (++reacted >= this.config.maxNpcsPerScan) break;
      }
    } catch (error) {
      this._reactionError = String(error?.message ?? error);
      session.reactionsDisabled = true;
    }
  }

  _dialogue(npc) {
    const s = this._session;
    if (!this.config.civilianSpeechEnabled || s.chatter.has(npc.id) || s.chatter.size >= this.config.npcMemoryLimit) return;
    s.chatter.add(npc.id);
    const line = Object.freeze({ text: 'What the fuck!?', style: 'disbelief', originalVoiceOnly: true, maxDurationMs: 2000 });
    const spoken = npc.taskAvailable === true && npc.reactionAllowed === true && s.capabilities.npcSpeech === true &&
      typeof this.api.speakNpcLine === 'function' && this._optional(() => this.api.speakNpcLine(s.id, npc.id, line)) === true;
    if (!spoken && s.capabilities.npcCaptions === true && typeof this.api.showNpcCaption === 'function') {
      this._optional(() => this.api.showNpcCaption(s.id, npc.id, line));
    }
  }

  _civilian(npc, world, nowMs, event, supported = new Set()) {
    const s = this._session, caps = s.capabilities;
    const advanced = caps.npcAgency === true;
    const choices = {
      hostile: advanced && caps.npcHostility === true && typeof this.api.startNpcHostility === 'function',
      flee: advanced && caps.npcFlee === true && typeof this.api.startNpcFlee === 'function',
      record: event === 'witness' && this.config.civilianRecordingEnabled && caps.npcRecording === true &&
        typeof this.api.startNpcRecording === 'function',
      disgust: event === 'contact' ? caps.contactReaction === true && typeof this.api.reactToContact === 'function' :
        supported.has('offended') && typeof this.api.reactToOffense === 'function',
    };
    const plan = s.encounter.resolve(npc, event, nowMs, choices, advanced, true);
    if (!plan) return;
    this._dialogue(npc);
    const spec = Object.freeze({ targetPlayerId: s.playerId, maxDurationMs: 3000, expiresAtMs: nowMs + 3000,
      respectExistingTasks: true, allowWeapons: false, forceDamage: false, changeWantedLevel: false,
      maxDistanceMeters: 8, scopedDisposition: true });
    if (plan.action === 'hostile') this._optional(() => this.api.startNpcHostility(s.id, npc.id, spec));
    else if (plan.action === 'flee') this._optional(() => this.api.startNpcFlee(s.id, npc.id, spec));
    else if (plan.action === 'record') {
      // An exception may mean a partial start: never overwrite that uncertain task.
      let accepted;
      try { accepted = this.api.startNpcRecording(s.id, npc.id, spec); }
      catch (error) { this._reactionError = String(error?.message ?? error); }
      if (accepted === false && choices.disgust) this._offended(npc, event);
    } else if (plan.action === 'disgust') this._offended(npc, event);
  }

  _offended(npc, event) {
    const s = this._session;
    if (event === 'contact') this._optional(() => this.api.reactToContact(s.id, npc.id, Object.freeze({
      kind: 'startled_offended', sourcePlayerId: s.playerId, maxDurationMs: 1500,
      damageAllowed: false, changeWantedLevel: false,
    })));
    else this._optional(() => this.api.reactToOffense(s.id, npc.id, Object.freeze({
      kind: 'offended', targetPlayerId: s.playerId, maxDurationMs: 3000,
      damageAllowed: false, changeWantedLevel: false,
    })));
  }

  _contactReaction(npc, world, nowMs) {
    const s = this._session;
    if (!npc || npc.role !== 'bystander' || npc.perceivedContact !== true ||
        (npc.canSeePlayer !== true && npc.canIdentifySource !== true)) return;
    for (const [key, at] of this._contactHistory) if (nowMs - at >= this.config.npcCooldownMs) this._contactHistory.delete(key);
    const key = JSON.stringify([s.worldId, npc.id]);
    if (!s.encounter.has(npc.id) && (this._npcHistory.has(key) || this._contactHistory.has(key) ||
        this._contactHistory.size >= this.config.npcMemoryLimit)) return;
    if (!s.presentation.contactTargets.has(npc.id) && s.presentation.contactTargets.size >= this.config.contactTargetLimit) return;
    if (!s.presentation.contactTargets.has(npc.id)) {
      this._contactHistory.set(key, nowMs); s.presentation.contactTargets.add(npc.id);
    }
    this._civilian(npc, world, nowMs, 'contact');
  }

  _optional(action) {
    try { return action(); }
    catch (error) {
      this._reactionError = String(error?.message ?? error);
      return false;
    }
  }

  dispose(nowMs = this._lastNow ?? 0) {
    if (this._state === 'disposed') return this.status();
    this._disposeRequested = true;
    const valid = this._acceptClock(nowMs);
    if (valid) {
      this._lastNow = nowMs;
      this._finish('disposed', nowMs);
    }
    return this.status();
  }
}

export function isActiveState(state) { return ACTIVE.has(state); }
