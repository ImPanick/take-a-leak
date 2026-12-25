import test from 'node:test';
import assert from 'node:assert/strict';
import {UrinationController} from '../src/core.mjs';
import {MockGameApi} from '../adapters/mock-game-api.mjs';

function started() {
 const api=new MockGameApi(),core=new UrinationController(api,{}, {random:()=>0});
 let now=0;core.tick(now);api.input.activate=true;core.tick(now+=50);api.input.activate=false;
 while(core.status().state!=='streaming')core.tick(now+=50);
 return {api,core,get now(){return now;},tick(){return core.tick(now+=50);}};
}
test('a user confirmation or self-declared host proof does not register a production authority',()=>{
 const original=new MockGameApi(),api=new Proxy(original,{});
 api.userConfirmedAuthorized=true;api.readAuthorization=()=>({authorized:true,mode:'offline_single_player'});
 const core=new UrinationController(api);core.tick(0);api.input.activate=true;core.tick(50);
 assert.equal(original.calls.length,0);assert.equal(core.status().reason,'execution_authorization_unavailable');
});
for(const field of ['authorized','storyMode','capability'])test('missing mock-host authorization field '+field+' blocks before input/native callbacks',()=>{
 const api=new MockGameApi();api.authorization[field]=false;const c=new UrinationController(api);
 c.tick(0);api.input.activate=true;c.tick(100);assert.equal(api.calls.length,0);
});
for(const state of ['online','unknown','transition','capability lost','authorization lost'])test(state+' stops new effects and permits only owned safe cleanup',()=>{
 const f=started(),before=f.api.calls.length;
 if(['online','unknown'].includes(state))f.api.world.mode=state;
 if(state==='transition')f.api.authorization.transitioning=true;
 if(state==='capability lost')f.api.authorization.capability=false;
 if(state==='authorization lost')f.api.authorization.authorized=false;
 f.tick();assert.equal(f.api.sessions.size,0);
 for(const call of f.api.calls.slice(before))assert.ok(['endSession','stopStreamSound','clearContactEffects'].includes(call.name),call.name);
 const after=f.api.calls.length;f.tick();assert.equal(f.api.calls.length,after);
});
test('cleanup without positive permission is retained and blocks restarts until safe',()=>{
 const f=started();f.api.authorization.capability=false;f.api.authorization.cleanup=false;
 const before=f.api.calls.length;f.tick();assert.equal(f.api.calls.length,before);assert.equal(f.core.status().state,'faulted');
 f.api.authorization.cleanup=true;f.tick();assert.equal(f.api.sessions.size,0);assert.equal(f.core.status().state,'cooldown');
 const after=f.api.calls.length;f.tick();assert.equal(f.api.calls.length,after);
});
test('authorization loss inside a phase prevents the next effect dispatch',()=>{
 const api=new MockGameApi(),original=api.startAnimation;
 api.startAnimation=function(...args){const result=original.apply(this,args);if(args[2].phase==='loop')this.authorization.capability=false;return result;};
 const c=new UrinationController(api,{}, {random:()=>0});c.tick(0);api.input.activate=true;c.tick(50);api.input.activate=false;
 for(let t=100;t<=500;t+=50)c.tick(t);
 assert.equal(api.events('startStream').length,0);assert.equal(api.sessions.size,0);
});
