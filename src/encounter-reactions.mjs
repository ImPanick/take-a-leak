// Original non-security seeded game randomness, shared behavior with tal/reactions.lua.
const MOD = 2147483647;
const bytes = text => new TextEncoder().encode(text);
export function actorRoll(seed, encounterId, worldId, actorId) {
  let state = (seed + 2166136261) >>> 0;
  for (const value of [String(encounterId), worldId, actorId]) {
    const data = bytes(value);
    for (const byte of [...bytes(`${data.length}:`), ...data, 255]) state = Math.imul(state ^ byte, 16777619) >>> 0;
  }
  state = (state ^ (state << 13)) >>> 0;
  state = (state ^ (state >>> 17)) >>> 0;
  state = (state ^ (state << 5)) >>> 0;
  return state / 4294967296;
}

export class EncounterReactions {
  constructor({ seed = 1337, encounterId, worldId, playerId, witnessProbability = 0.30,
    victimProbability = 0.60, maxHostile = 1, limit = 512 }) {
    if (!Number.isInteger(seed) || seed < 0 || seed >= MOD ||
        ![witnessProbability, victimProbability].every(p => Number.isFinite(p) && p >= 0 && p <= 1) ||
        !Number.isInteger(maxHostile) || maxHostile < 0 || maxHostile > 3 ||
        !Number.isInteger(limit) || limit < 1 || limit > 4096) throw new RangeError('Invalid encounter policy');
    Object.assign(this, { seed, encounterId, worldId, playerId, witnessProbability,
      victimProbability, maxHostile, limit });
    this.records = new Map(); this.hostileCount = 0;
  }
  has(id) { return this.records.has(id); }
  snapshot(id) { const r = this.records.get(id); return r && Object.freeze({ ...r }); }
  resolve(npc, event, nowMs, supported, varied = true, verifiedEvent = false) {
    if (verifiedEvent !== true || !['witness', 'contact'].includes(event) || !Number.isFinite(nowMs) || nowMs < 0 ||
        typeof npc?.id !== 'string' || !npc.id || npc.id.length > 128 || npc.id === this.playerId ||
        npc.alive !== true || npc.human !== true || npc.isPlayer !== false ||
        npc.missionProtected !== false || npc.role !== 'bystander' ||
        (event === 'witness' ? npc.canSeePlayer !== true || npc.witnessedAct !== true :
          npc.perceivedContact !== true || (npc.canSeePlayer !== true && npc.canIdentifySource !== true))) return null;
    let record = this.records.get(npc.id);
    const first = !record;
    if (!record) {
      if (this.records.size >= this.limit) return null;
      record = { roll: actorRoll(this.seed, this.encounterId, this.worldId, npc.id), direct: false,
        primaryAttempted: false, hostileAttempted: false, resolvedRevision: -1, busyUntil: 0 };
      this.records.set(npc.id, record);
    }
    record.direct ||= event === 'contact';
    const result = { action: null, first, roll: record.roll, direct: record.direct };
    if (record.hostileAttempted || nowMs < record.busyUntil || npc.taskAvailable !== true ||
        npc.reactionAllowed !== true) return result;
    const revision = record.direct ? 1 : 0;
    if (record.resolvedRevision >= revision) return result;
    record.resolvedRevision = revision;
    const probability = record.direct ? this.victimProbability : this.witnessProbability;
    if (record.roll < probability && supported.hostile === true && npc.hostilityAllowed === true &&
        this.hostileCount < this.maxHostile) {
      record.hostileAttempted = true; record.primaryAttempted = true;
      record.busyUntil = nowMs + 3000; this.hostileCount++;
      result.action = 'hostile'; // Reserve before dispatch, including uncertain/declined starts.
      return result;
    }
    if (record.primaryAttempted) return result; // Contact can upgrade, never replay a fallback task.
    record.primaryAttempted = true;
    let choices = record.direct ? ['disgust', 'flee'] : ['record', 'disgust', 'flee'];
    choices = choices.filter(k => supported[k] === true && (k !== 'flee' || npc.fleeAllowed === true));
    if (choices.length) {
      const u = record.roll < probability ? record.roll / probability : (record.roll - probability) / (1 - probability);
      result.action = choices[varied ? Math.min(choices.length - 1, Math.floor(u * choices.length)) : 0];
      record.busyUntil = nowMs + 3000;
    }
    return result;
  }
}
