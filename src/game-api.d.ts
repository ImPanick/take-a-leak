/** Engine-neutral contract. Synchronous methods run on the game's script thread. */
export type EntityId = string;
export interface Position { x: number; y: number; z: number }
export interface InputFrame { activate: boolean; cancel: boolean }
export interface PlayerState {
  id: EntityId;
  character: string; // Semantic 'jason'; adapter resolves a lawful runtime's identity.
  position: Position;
  alive: boolean;
  onFoot: boolean;
  inVehicle: boolean;
  ragdoll: boolean;
  falling: boolean;
  swimming: boolean;
  climbing: boolean;
  inCombat: boolean;
  aiming: boolean;
  sprinting: boolean;
  arrested: boolean;
}
export interface WorldState {
  mode: 'offline_single_player' | 'online' | 'unknown';
  worldId: string; // New value on save load, restart, or world replacement.
  ready: boolean;
  paused: boolean;
  cutscene: boolean;
  missionLocked: boolean;
  controlsAvailable: boolean;
  player: PlayerState | null;
}
export type ReactionKind = 'offended' | 'confront' | 'police_warning';
export interface Capabilities {
  nativeAnimation: boolean;
  stagedAnimation: boolean; // Reviewed start, animated loop and end segments; no static-pose substitute.
  localParticles: boolean;
  nonExplicitPresentation: boolean; // Positive review of the mapped native clip and effect.
  npcReactions?: readonly ReactionKind[];
  npcRecording?: boolean;
  npcSpeech?: boolean;
  npcCaptions?: boolean;
  npcAgency?: boolean; // Verified scoped task/disposition leases and context checks.
  npcHostility?: boolean;
  npcFlee?: boolean;
  wantedLevel?: boolean;
  nativeStreamSound?: boolean;
  nativeSplashSound?: boolean;
  streamTracing?: boolean;
  temporaryGroundContact?: boolean;
  localizedClothingWetness?: boolean;
  preservesExistingWetness?: boolean;
  contactReaction?: boolean;
}
export interface NpcState {
  id: EntityId;
  position: Position;
  alive: boolean;
  human: boolean;
  isPlayer: boolean;
  missionProtected: boolean;
  canSeePlayer: boolean; // NPC-to-player line of sight, not camera visibility.
  witnessedAct?: boolean; // Positively perceived this act, not just a nearby ped.
  perceivedContact?: boolean;
  canIdentifySource?: boolean;
  taskAvailable?: boolean; // No competing active task; recheck when acquiring the lease.
  reactionAllowed?: boolean;
  hostilityAllowed?: boolean; // Context/agency veto remains authoritative.
  fleeAllowed?: boolean;
  role: 'bystander' | 'hostile' | 'police';
}
export interface AnimationSpec {
  key: 'non_explicit_relief'; // Logical key, NOT a verified native animation identifier.
  nativeOnly: true;
  preserveOutfit: true;
  timeoutMs?: number;
  phases?: readonly ('start' | 'loop' | 'end')[];
  plannedStreamDurationMs?: number;
  phase?: 'start' | 'loop' | 'end';
  phaseDurationMs?: number;
  interruptible?: true;
  maxLifetimeMs?: number;
  expiresAtMs?: number;
}
export interface StreamSpec {
  key: 'cartoon_arc'; // Logical key, NOT an engine particle identifier.
  anchor: 'clothed_front'; // Logical attachment, NOT an anatomical bone name.
  localOnly: true;
  rgba: readonly number[];
  maxDistanceMeters: number;
  widthMeters: number;
  durationMs: number;
  maxLifetimeMs: number;
  expiresAtMs: number;
  anatomicalGeometry: false;
  persistentDecals: false;
}
export interface NpcActionSpec { targetPlayerId: EntityId; maxDurationMs: number }
export interface NpcAgencySpec extends NpcActionSpec {
  expiresAtMs: number; respectExistingTasks: true; allowWeapons: false; forceDamage: false;
  changeWantedLevel: false; maxDistanceMeters: number; scopedDisposition: true;
}
export interface NpcLine {
  text: string;
  style: 'disbelief';
  originalVoiceOnly: true; // Original/authorized independent voice or caption; no Rockstar clips.
  maxDurationMs: number;
}
export interface GameApi {
  readInput(): InputFrame;
  readWorld(): WorldState;
  getCapabilities(): Capabilities;
  prepareAnimation(sessionId: string, playerId: EntityId, spec: Readonly<AnimationSpec>): void;
  isAnimationReady(sessionId: string): boolean;
  startAnimation(sessionId: string, playerId: EntityId, spec: Readonly<AnimationSpec>): void;
  isAnimationPlaying(sessionId: string): boolean;
  startStream(sessionId: string, playerId: EntityId, spec: Readonly<StreamSpec>): void;
  stopStream(sessionId: string): void; // Idempotently stop only the owned emitter before the end animation.
  /** Idempotently remove only this session's owned resources, even after partial starts. */
  endSession(sessionId: string): void;
  nearbyNpcs?(radiusMeters: number, limit: number): readonly NpcState[];
  reactToOffense?(sessionId: string, npcId: EntityId,
    spec: Readonly<NpcActionSpec & { kind: ReactionKind; damageAllowed: false; changeWantedLevel: false }>): void;
  /** Return true only when recording has actually been accepted by the runtime. */
  startNpcRecording?(sessionId: string, npcId: EntityId, spec: Readonly<NpcActionSpec>): boolean;
  /** Optional context-respecting hostility request; never force attacks or broad relationships. */
  startNpcHostility?(sessionId: string, npcId: EntityId, spec: Readonly<NpcAgencySpec>): boolean;
  startNpcFlee?(sessionId: string, npcId: EntityId, spec: Readonly<NpcAgencySpec>): boolean;
  speakNpcLine?(sessionId: string, npcId: EntityId, line: Readonly<NpcLine>): boolean;
  showNpcCaption?(sessionId: string, npcId: EntityId, line: Readonly<NpcLine>): void;
  /** Atomically apply max(currentWantedLevel, minimum); never lower an existing rating. */
  ensureWantedLevelAtLeast?(sessionId: string, minimum: 1): number;
  setStreamSoundPhase?(sessionId: string, playerId: EntityId, spec: Readonly<NativeSoundSpec>): boolean;
  stopStreamSound?(sessionId: string): void;
  traceStreamImpact?(sessionId: string, playerId: EntityId, spec: Readonly<{
    maxDistanceMeters: number; worldId: string; ignorePlayerId: EntityId;
    requireVisibleStream: true; localOnly: true;
  }>): StreamImpact | null;
  applyContactEffects?(sessionId: string, impact: Readonly<ValidatedImpact>, spec: Readonly<ContactEffectSpec>): boolean;
  playSplashSound?(sessionId: string, impact: Readonly<ValidatedImpact>, spec: Readonly<NativeSoundSpec>): boolean;
  /** Cancel pending traces and clear only owned overlays, splash audio and temporary decals. */
  clearContactEffects?(sessionId: string): void;
  reactToContact?(sessionId: string, npcId: EntityId, spec: Readonly<{
    kind: 'startled_offended'; sourcePlayerId: EntityId; maxDurationMs: number;
    damageAllowed: false; changeWantedLevel: false;
  }>): void;
}

export interface NativeSoundSpec {
  key: 'native_stream' | 'native_splash'; // Logical requests, not verified native audio names/sets.
  phase?: 'start' | 'loop' | 'end';
  nativeOnly: true;
  localOnly: true;
  maxLifetimeMs: number;
  expiresAtMs: number;
}
export type StreamImpact = {
  complete: boolean; sessionId: string; worldId: string; matchesVisibleStream: boolean;
  position: Position; normal: Position;
} & ({ kind: 'ground'; worldGround: boolean; dynamicEntity: boolean } | {
  kind: 'npc_clothing'; npc: NpcState; clothingVisible: boolean;
  clothingCovered: boolean; clothingSlot: string;
});
export interface ValidatedImpact {
  kind: 'ground' | 'npc_clothing'; sessionId: string; worldId: string; position: Position; normal: Position;
  targetKey: string; targetNpcId: EntityId | null; clothingSlot: string | null;
  npc?: Readonly<NpcState> | null;
}
export interface ContactEffectSpec {
  targetKey: string; radiusMeters: number; intensityIncrement: number; maxAccumulation: number;
  maxLifetimeMs: number; expiresAtMs: number; localOnly: true; persistent: false;
  preserveExistingWetness: true; damageAllowed: false;
}

/** Logical hardware snapshots supplied by a future verified native input adapter. */
export interface RawInputState {
  keyboard: { available: boolean; down: readonly string[] };
  controller: { connected: boolean; down: readonly string[] };
}
export interface InputMappingContext {
  enabled: boolean;
  world: WorldState | null;
  keyboardSupported: boolean;
  controllerSupported: boolean;
  keyboardCanConsume: boolean;
  controllerCanConsume: boolean;
}
export interface InputConsumeRequest {
  source: 'keyboard' | 'controller';
  kind: 'activate' | 'cancel';
  controls: readonly string[];
}
export interface InputBindings {
  keyboardActivate: string;
  keyboardCancel: string;
  controllerModifier: string;
  controllerActivate: string;
  controllerCancel: string | null;
}
export interface InputProvider {
  readRawInput(): RawInputState;
  readInputContext(): InputMappingContext;
  /** Synchronously confirm safe consumption of the whole conflicting input set. */
  consumeBindings?(request: Readonly<InputConsumeRequest>): boolean;
}
