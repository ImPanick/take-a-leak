import test from 'node:test';
import assert from 'node:assert/strict';
import { EncounterReactions, actorRoll } from '../src/encounter-reactions.mjs';
import { UrinationController, DEFAULT_CONFIG, validateConfig } from '../src/core.mjs';
import { MockGameApi, mockNpc, mockClothingImpact } from '../adapters/mock-game-api.mjs';

const support = {hostile:true,flee:true,record:true,disgust:true};
const policy = overrides => new EncounterReactions({seed:1337,encounterId:1,worldId:'mock-world-1',playerId:'player',...overrides});
function fixture(config={}) {
  const api=new MockGameApi();
  Object.assign(api.capabilities,{npcAgency:true,npcHostility:true,npcFlee:true,streamTracing:true,contactReaction:true});
  const core=new UrinationController(api,config,{random:()=>0}); let now=0;
  core.tick(0);
  return {api,core,get now(){return now;},tick(ms=50){now+=ms;api.sweep(now);return core.tick(now);},
    start(){api.input.activate=true;this.tick();api.input.activate=false;while(core.status().state!=='streaming')this.tick();},
    advance(ms){while(ms>0){const step=Math.min(50,ms);this.tick(step);ms-=step;}}};
}

test('defaults are 30% witnesses, 60% victims, one hostile lease per encounter',()=>{
  assert.equal(DEFAULT_CONFIG.witnessHostilityProbability,.3);assert.equal(DEFAULT_CONFIG.victimHostilityProbability,.6);
  assert.equal(DEFAULT_CONFIG.maxHostileReactions,1);
});
for(const probability of [0,1]) for(const event of ['witness','contact']) test(`${event} probability ${probability} is exact`,()=>{
  for(let i=0;i<100;i++){
    const p=policy({witnessProbability:probability,victimProbability:probability});
    const out=p.resolve(mockNpc('npc-'+i),event,0,support,true,true);
    assert.equal(out.action==='hostile',probability===1);
  }
});
test('seeded frequencies match defaults across 10,000 distinct actors',()=>{
  let witnesses=0,victims=0;
  for(let i=0;i<10000;i++) {const r=actorRoll(1337,1,'mock-world-1','civilian-'+i);witnesses+=r<.3;victims+=r<.6;}
  assert.ok(Math.abs(witnesses/10000-.3)<.02);assert.ok(Math.abs(victims/10000-.6)<.02);
  assert.deepEqual([witnesses,victims],[3005,5991]);
});
test('fixed vectors include UTF-8 identities and order-independent actor rolls',()=>{
  assert.equal(actorRoll(1337,1,'mock-world-1','a'),0.013587058521807194);
  assert.equal(actorRoll(1337,1,'mock-world-1','Unicode-å'),0.21351745421998203);
  const a=policy(),b=policy();
  for(const id of ['a','b']) a.resolve(mockNpc(id),'witness',0,support,true,true);
  for(const id of ['b','a']) b.resolve(mockNpc(id),'witness',0,support,true,true);
  for(const id of ['a','b']) assert.equal(a.snapshot(id).roll,b.snapshot(id).roll);
});
test('contact upgrades using the first roll and waits for the active task lease',()=>{
  const p=policy();const n=mockNpc('victim-1'); // fixed roll .48858: witness loses, direct victim wins
  const first=p.resolve(n,'witness',0,{...support,record:true,flee:false,disgust:false},true,true);
  assert.equal(first.action,'record');
  assert.equal(p.resolve(n,'contact',100,support,true,true).action,null);
  const next=p.resolve(n,'contact',3000,support,true,true);
  assert.equal(next.action,'hostile');assert.equal(next.roll,first.roll);
  for(let i=0;i<10;i++) assert.equal(p.resolve(n,'contact',6000+i,support,true,true).action,null);
});
test('a resolved or failed hostile attempt can never reroll/restart on direct contact',()=>{
  const p=policy({witnessProbability:1});const n=mockNpc('a');
  assert.equal(p.resolve(n,'witness',0,support,true,true).action,'hostile');
  for(let i=0;i<100;i++) assert.equal(p.resolve(n,'contact',5000+i,support,true,true).action,null);
  assert.equal(p.hostileCount,1);
});
test('threshold equality loses and probabilities do not consume duration randomness',()=>{
  const n=mockNpc('a'),r=actorRoll(1337,1,'mock-world-1','a');
  const p=policy({witnessProbability:r});assert.notEqual(p.resolve(n,'witness',0,support,true,true).action,'hostile');
});
for(const change of [{canSeePlayer:false},{witnessedAct:false},{missionProtected:true},{missionProtected:null},
  {alive:false},{human:false},{isPlayer:true},{role:'police'},{role:'hostile'}]) test(`non-witness is not rolled: ${JSON.stringify(change)}`,()=>{
  const p=policy();assert.equal(p.resolve(mockNpc('a',change),'witness',0,support,true,true),null);assert.equal(p.records.size,0);
});
test('no verified event, unperceived contact or unidentified source cannot create a roll',()=>{
  for(const [n,event,verified] of [[mockNpc('a'),'witness',false],[mockNpc('a'),'witness',1],[mockNpc('a',{perceivedContact:false}),'contact',true],
    [mockNpc('a',{canSeePlayer:false,canIdentifySource:false}),'contact',true]]){
    const p=policy();assert.equal(p.resolve(n,event,0,support,true,verified),null);assert.equal(p.records.size,0);
  }
});
for(const change of [{taskAvailable:false},{reactionAllowed:false},{taskAvailable:null}]) test(`context veto preserves active tasks: ${JSON.stringify(change)}`,()=>{
  const p=policy({witnessProbability:1});const out=p.resolve(mockNpc('a',change),'witness',0,support,true,true);
  assert.equal(out.action,null);assert.equal(p.hostileCount,0);
});
test('context can veto hostility and fleeing without forcing another task',()=>{
  const p=policy({witnessProbability:1});const out=p.resolve(mockNpc('a',{hostilityAllowed:false,fleeAllowed:false}),'witness',0,support,true,true);
  assert.notEqual(out.action,'hostile');assert.notEqual(out.action,'flee');
});
test('hostile budget limits the whole encounter, including expired or declined dispatches',()=>{
  const p=policy({witnessProbability:1});
  const results=Array.from({length:30},(_,i)=>p.resolve(mockNpc('a'+i),'witness',i*4000,support,true,true));
  assert.equal(results.filter(x=>x.action==='hostile').length,1);assert.equal(p.hostileCount,1);
  const q=policy({witnessProbability:1,maxHostile:0});assert.notEqual(q.resolve(mockNpc('a'),'witness',0,support,true,true).action,'hostile');
});
test('nonhostile choices are distinct, supported and never replayed',()=>{
  const actions=new Set();
  for(let i=0;i<100;i++) {const p=policy({witnessProbability:0});const n=mockNpc('a'+i);
    actions.add(p.resolve(n,'witness',0,support,true,true).action);
    assert.equal(p.resolve(n,'witness',5000,support,true,true).action,null);
  }
  assert.deepEqual([...actions].sort(),['disgust','flee','record']);
  const p=policy({witnessProbability:1});assert.equal(p.resolve(mockNpc('a'),'witness',0,{record:true},true,true).action,'record');
});
test('memory bound and encounter/world seed scopes prevent unbounded or reused decisions',()=>{
  const p=policy({limit:1});p.resolve(mockNpc('a'),'witness',0,support,true,true);
  assert.equal(p.resolve(mockNpc('b'),'witness',0,support,true,true),null);
  assert.notEqual(actorRoll(1337,1,'mock-world-1','a'),actorRoll(1337,2,'mock-world-1','a'));
  assert.notEqual(actorRoll(1337,1,'mock-world-1','a'),actorRoll(1337,1,'world-2','a'));
});
for(const config of [{witnessHostilityProbability:-.1},{victimHostilityProbability:1.1},{witnessHostilityProbability:NaN},
  {maxHostileReactions:4},{maxHostileReactions:.5},{reactionSeed:-1},{reactionSeed:2147483647}]) test(`invalid configuration ${Object.keys(config)[0]} rejected`,()=>assert.throws(()=>validateConfig(config)));

test('portable entry point caps a witnessed crowd and preserves police floor',()=>{
  const f=fixture({witnessHostilityProbability:1});f.api.npcs=Array.from({length:12},(_,i)=>mockNpc('crowd-'+i));
  f.api.npcs.push(mockNpc('cop',{role:'police'}));f.start();f.advance(1500);
  assert.equal(f.api.events('startNpcHostility').length,1);assert.equal(f.api.wantedLevel,1);
  assert.equal(f.api.events('ensureWantedLevelAtLeast').length,1);
  const spec=f.api.events('startNpcHostility')[0].spec;
  assert.equal(spec.respectExistingTasks,true);assert.equal(spec.forceDamage,false);assert.equal(spec.allowWeapons,false);
  f.api.input.cancel=true;f.tick();assert.equal(f.api.npcTasks.size,0);assert.equal(f.api.npcDispositions.size,0);
});
test('direct victim entry point uses 60% and source identity, not proximity',()=>{
  const f=fixture();const n=mockNpc('victim-1',{position:{x:1,y:0,z:0}});f.api.impact=mockClothingImpact(n);f.start();
  assert.equal(f.api.events('startNpcHostility').length,1);f.advance(600);assert.equal(f.api.events('startNpcHostility').length,1);
  f.core.dispose(f.now);assert.equal(f.api.npcTasks.size,0);
  const g=fixture({witnessHostilityProbability:1});g.api.npcs=[mockNpc('a',{canSeePlayer:false}),mockNpc('b',{witnessedAct:false})];
  g.start();assert.equal(g.api.events('startNpcHostility').length,0);
});
test('contact escalation never overwrites an owned recording task',()=>{
  const f=fixture();const n=mockNpc('victim-1',{position:{x:1,y:0,z:0}});f.api.npcs=[n];
  f.api.capabilities.npcReactions=[];f.api.capabilities.npcFlee=false;
  f.start();assert.equal(f.api.events('startNpcRecording').length,1);
  f.api.impact=mockClothingImpact(n);f.advance(1500);assert.equal(f.api.events('startNpcHostility').length,0);
  f.advance(1700);assert.equal(f.api.events('startNpcHostility').length,1);
});
test('foreign active tasks, unknown agency and missing capability cannot be overwritten',()=>{
  for(const patch of [{taskAvailable:false},{reactionAllowed:false}]){
    const f=fixture({witnessHostilityProbability:1});f.api.npcs=[mockNpc('a',patch)];f.start();
    for(const method of ['startNpcHostility','startNpcFlee','startNpcRecording','reactToOffense'])assert.equal(f.api.events(method).length,0);
  }
  const f=fixture({witnessHostilityProbability:1});f.api.npcs=[mockNpc('a')];f.api.capabilities.npcHostility=false;f.start();
  assert.equal(f.api.events('startNpcHostility').length,0);
});
test('partial hostile start is not retried and cleanup preserves foreign replacements',()=>{
  const f=fixture({witnessHostilityProbability:1});f.api.npcs=[mockNpc('a')];f.api.npcDispositions.set('a','calm');
  f.api.failNext('startNpcHostility',true);f.start();f.advance(800);assert.equal(f.api.events('startNpcHostility').length,1);
  f.core.dispose(f.now);assert.equal(f.api.npcDispositions.get('a'),'calm');assert.equal(f.api.npcTasks.size,0);
  const g=fixture({witnessHostilityProbability:1});g.api.npcs=[mockNpc('a')];g.start();
  const foreign={owner:'another-mod'};g.api.npcTasks.set('a',foreign);g.api.npcDispositions.set('a','foreign');
  g.core.dispose(g.now);assert.equal(g.api.npcTasks.get('a'),foreign);assert.equal(g.api.npcDispositions.get('a'),'foreign');
  const h=fixture({witnessHostilityProbability:1});h.api.npcs=[mockNpc('a')];h.start();h.api.npcTasks.set('a',foreign);
  h.core.dispose(h.now);assert.equal(h.api.npcTasks.get('a'),foreign);assert.equal(h.api.npcDispositions.has('a'),false);
});
test('native watchdog expires hostility lease without another core frame',()=>{
  const f=fixture({witnessHostilityProbability:1});f.api.npcs=[mockNpc('a')];f.start();f.api.sweep(f.now+3001);
  assert.equal(f.api.npcTasks.size,0);assert.equal(f.api.npcDispositions.size,0);
});
