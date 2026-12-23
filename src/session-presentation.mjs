// Optional engine-neutral native sound/contact orchestration. No assets or native IDs.
const point = p => p != null && [p.x, p.y, p.z].every(Number.isFinite);
const id = x => typeof x === 'string' && x.length > 0 && x.length <= 128;
const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);

export class SessionPresentation {
  constructor(api, session, config, contactHistory, onContact = null) {
    this.api = api;
    this.session = session;
    this.config = config;
    this.history = contactHistory;
    this.onContact = onContact;
    this.error = null;
    this.soundAttempted = false;
    this.soundDisabled = false;
    this.soundPhase = null;
    this.traceAttempted = false;
    this.traceDisabled = false;
    this.nextTraceAt = 0;
    this.lastEffectAt = -Infinity;
    this.effectTargets = new Map();
    this.contactTargets = new Set();
    this.disabledKinds = new Set();
    this.splashDisabled = false;
    this.batches = 0;
  }

  _call(action) {
    try { return action(); }
    catch (error) { this.error = String(error?.message ?? error); return false; }
  }

  _sound(phase, nowMs, lifetimeMs) {
    const { api, session: s } = this;
    if (!this.config.streamSoundEnabled || this.soundDisabled || s.capabilities.nativeStreamSound !== true ||
        typeof api.setStreamSoundPhase !== 'function' || typeof api.stopStreamSound !== 'function') return;
    this.soundAttempted = true; // Includes uncertain/partial native starts.
    const accepted = this._call(() => api.setStreamSoundPhase(s.id, s.playerId, Object.freeze({
      key: 'native_stream', phase, nativeOnly: true, localOnly: true,
      maxLifetimeMs: lifetimeMs, expiresAtMs: nowMs + lifetimeMs,
    }))) === true;
    if (accepted) this.soundPhase = phase;
    else {
      this.soundDisabled = true;
      this._call(() => api.stopStreamSound(s.id));
    }
  }

  start(nowMs) {
    this.streamAt = nowMs;
    this._sound('start', nowMs, this.session.streamDurationMs);
  }

  end(nowMs) {
    this._sound('end', nowMs, this.config.endingMs);
  }

  tick(world, nowMs, remainingMs) {
    if (this.soundPhase === 'start' && nowMs - this.streamAt >= this.config.soundLeadInMs) {
      this._sound('loop', nowMs, remainingMs);
    }
    const { api, session: s, config: c } = this;
    const caps = s.capabilities;
    const canWetGround = c.contactEffectsEnabled && caps.temporaryGroundContact === true;
    const canWetClothing = c.contactEffectsEnabled && caps.localizedClothingWetness === true &&
      caps.preservesExistingWetness === true;
    const canSplash = c.splashSoundEnabled && caps.nativeSplashSound === true;
    const canReact = c.reactionsEnabled && c.contactReactionsEnabled && (caps.contactReaction === true ||
      (caps.npcAgency === true && (caps.npcHostility === true || caps.npcFlee === true)));
    if (this.traceDisabled || nowMs < this.nextTraceAt || caps.streamTracing !== true ||
        typeof api.traceStreamImpact !== 'function' || typeof api.clearContactEffects !== 'function' ||
        !(canWetGround || canWetClothing || canSplash || canReact)) return;
    this.nextTraceAt = nowMs + c.contactTraceMs;
    this.traceAttempted = true;
    let raw;
    try {
      raw = api.traceStreamImpact(s.id, s.playerId, Object.freeze({ maxDistanceMeters: 2.5,
        worldId: s.worldId, ignorePlayerId: s.playerId, requireVisibleStream: true, localOnly: true }));
    } catch (error) {
      this.error = String(error?.message ?? error);
      this.traceDisabled = true;
      return;
    }
    const impact = this._impact(raw, world);
    if (!impact) return;
    if (impact.targetNpcId && canReact) {
      if (this.onContact) this._call(() => this.onContact(impact.npc, world, nowMs));
      else this._react(impact, nowMs);
    }
    if (nowMs - this.lastEffectAt < c.contactEffectCooldownMs || this.batches >= c.contactBatchLimit) return;
    const key = impact.targetKey;
    if (this.effectTargets.has(key) && nowMs - this.effectTargets.get(key) < c.contactTargetCooldownMs) return;
    if (!this.effectTargets.has(key) && this.effectTargets.size >= c.contactTargetLimit) return;
    const canWet = (impact.kind === 'ground' ? canWetGround : canWetClothing) &&
      !this.disabledKinds.has(impact.kind) && typeof api.applyContactEffects === 'function';
    const splash = canSplash && !this.splashDisabled && typeof api.playSplashSound === 'function';
    if (!canWet && !splash) return;
    this.batches++;
    this.lastEffectAt = nowMs;
    this.effectTargets.set(key, nowMs);
    const lifetime = Math.min(c.contactLifetimeMs, remainingMs + c.endingMs);
    if (canWet && this._call(() => api.applyContactEffects(s.id, impact, Object.freeze({
      targetKey: key, radiusMeters: 0.15, intensityIncrement: 0.15, maxAccumulation: 0.6,
      maxLifetimeMs: lifetime, expiresAtMs: nowMs + lifetime, localOnly: true,
      persistent: false, preserveExistingWetness: true, damageAllowed: false,
    }))) !== true) this.disabledKinds.add(impact.kind);
    if (splash && this._call(() => api.playSplashSound(s.id, impact, Object.freeze({
      key: 'native_splash', nativeOnly: true, localOnly: true,
      maxLifetimeMs: Math.min(400, lifetime), expiresAtMs: nowMs + Math.min(400, lifetime),
    }))) !== true) this.splashDisabled = true;
  }

  _impact(raw, world) {
    const s = this.session;
    if (!raw || raw.sessionId !== s.id || raw.worldId !== s.worldId || raw.matchesVisibleStream !== true ||
        raw.complete !== true || !point(raw.position) ||
        !point(raw.normal) || distance(raw.position, world.player.position) > 2.5) return null;
    const length = Math.hypot(raw.normal.x, raw.normal.y, raw.normal.z);
    if (length < 0.5 || length > 1.5) return null;
    let targetNpcId = null;
    let clothingSlot = null;
    if (raw.kind === 'ground') {
      if (raw.worldGround !== true || raw.dynamicEntity !== false) return null;
    } else if (raw.kind === 'npc_clothing') {
      const npc = raw.npc;
      if (!id(npc?.id) || npc.id === s.playerId || npc.alive !== true || npc.human !== true ||
          npc.isPlayer !== false || npc.missionProtected !== false || !point(npc.position) ||
          distance(raw.position, npc.position) > 1.5 || raw.clothingVisible !== true ||
          raw.clothingCovered !== true || !id(raw.clothingSlot)) return null;
      targetNpcId = npc.id;
      clothingSlot = raw.clothingSlot;
    } else return null;
    return Object.freeze({ kind: raw.kind, sessionId: s.id, worldId: s.worldId, targetNpcId, clothingSlot,
      npc: targetNpcId ? Object.freeze({ ...raw.npc }) : null,
      targetKey: targetNpcId ? `npc:${targetNpcId}` : 'ground',
      position: Object.freeze({ x: raw.position.x, y: raw.position.y, z: raw.position.z }),
      normal: Object.freeze({ x: raw.normal.x / length, y: raw.normal.y / length, z: raw.normal.z / length }),
    });
  }

  _react(impact, nowMs) {
    const { session: s, config: c } = this;
    if (typeof this.api.reactToContact !== 'function' || this.contactTargets.has(impact.targetNpcId) ||
        this.contactTargets.size >= c.contactTargetLimit) return;
    for (const [key, at] of this.history) if (nowMs - at >= c.npcCooldownMs) this.history.delete(key);
    const key = JSON.stringify([s.worldId, impact.targetNpcId]);
    if (this.history.has(key) || this.history.size >= c.npcMemoryLimit) return;
    this.history.set(key, nowMs);
    this.contactTargets.add(impact.targetNpcId);
    this._call(() => this.api.reactToContact(s.id, impact.targetNpcId, Object.freeze({
      kind: 'startled_offended', sourcePlayerId: s.playerId, maxDurationMs: 1500,
      damageAllowed: false, changeWantedLevel: false,
    })));
  }

  cleanup() {
    if (this.soundAttempted && typeof this.api.stopStreamSound === 'function') {
      this._call(() => this.api.stopStreamSound(this.session.id));
    }
    if (this.traceAttempted && typeof this.api.clearContactEffects === 'function') {
      this._call(() => this.api.clearContactEffects(this.session.id));
    }
    // Mandatory endSession remains the final cleanup backstop, including after partial failures.
  }
}
