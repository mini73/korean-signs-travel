import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,readFile,writeFile,mkdir} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {planAudio,generateAudio,validateWav,resolveNayun,inspectAccount,ATTRIBUTION} from './typecast-audio.mjs';
const signs=[{id:'sign-01',korean:'약국',sourceVersion:1},{id:'sign-02',korean:'약국',sourceVersion:2}];
const voice={voice_id:'tc_test',voice_name:{kor:'나윤'},models:[{version:'ssfm-v31'}]};
function wav(){const b=Buffer.alloc(48);b.write('RIFF');b.writeUInt32LE(40,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(44100,24);b.writeUInt32LE(88200,28);b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(4,40);return b;}
const setup=async()=>{const plan=planAudio(signs,voice.voice_id),directory=await mkdtemp(join(tmpdir(),'kst-tts-'));return {plan,directory,approval:{approved:true,planHash:plan.planHash,requestKeys:plan.requests.map(x=>x.key),voice}}};
test('dry-run stable ID, duplicate phrase, settings and attribution',()=>{const p=planAudio(signs,null);assert.equal(p.requests.length,1);assert.equal(p.characters,2);assert.equal(p.requests[0].signs.length,2);assert.equal(p.ready,false);assert.deepEqual(ATTRIBUTION,{source:'api-page',generatedBy:'codex'});assert.notEqual(planAudio(signs,'tc_other').planHash,p.planHash);assert.throws(()=>planAudio([...signs,signs[0]],null));});
test('only exact Nayun for model accepted',()=>{assert.equal(resolveNayun([voice]).voice_id,'tc_test');assert.throws(()=>resolveNayun([{...voice,voice_name:{kor:'다른 목소리'}}]));assert.throws(()=>resolveNayun([voice,voice]));});
test('requires exact approval before client call',async()=>{const s=await setup();let calls=0;await assert.rejects(generateAudio({...s,approval:{...s.approval,planHash:'wrong'},client:{textToSpeech(){calls++}}}));assert.equal(calls,0);});
test('generation reusable, playable hash manifest and no overwritten file',async()=>{const s=await setup();let calls=0;const client={async textToSpeech(){calls++;return {audioData:wav()}}};await generateAudio({...s,client});await generateAudio({...s,client});assert.equal(calls,1);const m=JSON.parse(await readFile(join(s.directory,s.plan.requests[0].key+'.json')));assert.equal(m.reviewed,false);assert.equal(m.approved,false);assert.equal(m.signs.length,2);validateWav(await readFile(join(s.directory,m.file)));});
test('uncertain response never retried and normal files preserved',async()=>{const s=await setup();await writeFile(join(s.directory,'good.wav'),wav());let calls=0;const client={async textToSpeech(){calls++;throw Error('secret-key-must-not-log')}};await assert.rejects(generateAudio({...s,client}),e=>!e.message.includes('secret-key'));await assert.rejects(generateAudio({...s,client}));assert.equal(calls,1);assert.deepEqual(await readFile(join(s.directory,'good.wav')),wav());});
test('invalid audio and truncated RIFF rejected',async()=>{assert.throws(()=>validateWav(Buffer.from('not audio')));assert.throws(()=>validateWav(wav().subarray(0,47)));const s=await setup();await assert.rejects(generateAudio({...s,client:{async textToSpeech(){return {audioData:Buffer.from('bad')}}}}));});
test('tampered successful file blocked without generation',async()=>{const s=await setup();let calls=0;const client={async textToSpeech(){calls++;return {audioData:wav()}}};await generateAudio({...s,client});await writeFile(join(s.directory,s.plan.requests[0].key+'.wav'),'broken');await assert.rejects(generateAudio({...s,client}));assert.equal(calls,1);});
test('in-progress journal blocks second process',async()=>{const s=await setup();await mkdir(join(s.directory,'.generation-lock'));let calls=0;await assert.rejects(generateAudio({...s,client:{async textToSpeech(){calls++}}}));assert.equal(calls,0);});
test('official SDK sends attribution only through supported user agent, no retry',async()=>{
 const {TypecastClient}=await import('../../../korean-signs/node_modules/@neosapience/typecast-js/lib/index.js');
 const original=globalThis.fetch;let calls=0;
 globalThis.fetch=async(url,options)=>{calls++;const headers=new Headers(options.headers);assert.match(headers.get('user-agent'),/source=api-page; generated_by=codex/);const body=JSON.parse(options.body);assert.equal(body.model,'ssfm-v31');assert.equal(body.language,'kor');assert.equal(body.source,undefined);assert.equal(body.generated_by,undefined);return new Response(wav(),{headers:{'content-type':'audio/wav'}})};
 try {const client=new TypecastClient({apiKey:'test-not-a-key',...ATTRIBUTION});validateWav(Buffer.from((await client.textToSpeech(planAudio(signs,voice.voice_id).requests[0].body)).audioData));assert.equal(calls,1)}finally{globalThis.fetch=original}
});
test('WAV partial trailing chunk cannot be accepted as playable',()=>{
 const b=Buffer.concat([wav(),Buffer.from([1,2,3])]);b.writeUInt32LE(b.length-8,4);assert.throws(()=>validateWav(b));
});
test('same sound linked to later stable ID and version without another request',async()=>{
 const s=await setup();let calls=0;const client={async textToSpeech(){calls++;return {audioData:wav()}}};await generateAudio({...s,client});
 const plan=planAudio([...signs,{id:'sign-03',korean:'약국',sourceVersion:3}],voice.voice_id);
 await generateAudio({...s,plan,approval:{...s.approval,planHash:plan.planHash,requestKeys:plan.requests.map(r=>r.key)},client});
 assert.equal(calls,1);const m=JSON.parse(await readFile(join(s.directory,plan.requests[0].key+'.json')));assert.equal(m.signs.length,3);assert.equal(m.approved,false);
});

test('exact requested voice inspection reports mismatch without synthesis or substitution',async()=>{
 const id='tc_6aab6f4f07622ec83b7ec21a';let calls=[];
 const client={async getVoiceV3(requested){calls.push(requested);return {...voice,voice_id:id,voice_name:{kor:'다른 음성'}}},async getMySubscription(){calls.push('subscription');return {plan:'free',credits:{plan_credits:15000,used_credits:25},limits:{concurrency_limit:1}}}};
 const result=await inspectAccount(client,id);assert.deepEqual(calls,[id,'subscription']);assert.equal(result.matchesNayun,false);assert.equal(result.supportsRequestedModel,true);assert.equal(result.ttsRequested,false);assert.equal(result.voice.voice_id,id);
 client.getVoiceV3=async()=>({...voice,voice_id:id,models:[{version:'ssfm-v30'}]});
 const unsupported=await inspectAccount(client,id);assert.equal(unsupported.matchesNayun,true);assert.equal(unsupported.supportsRequestedModel,false);
 client.getVoiceV3=async()=>({...voice,voice_id:'tc_wrong'});await assert.rejects(inspectAccount(client,id));
 await assert.rejects(inspectAccount(client,'../invalid'));
});
test('official exact voice and subscription inspection uses GET with required attribution',async()=>{
 const {TypecastClient}=await import('../../../korean-signs/node_modules/@neosapience/typecast-js/lib/index.js');
 const original=globalThis.fetch,id='tc_6aab6f4f07622ec83b7ec21a',paths=[];
 globalThis.fetch=async(url,options)=>{const path=new URL(url).pathname;paths.push(path);assert.equal(new Request(url,options).method,'GET');assert.match(new Headers(options.headers).get('user-agent'),/source=api-page; generated_by=codex/);assert.equal(options.body,undefined);assert.ok(path===`/v3/voices/${id}`||path==='/v1/users/me/subscription');return new Response(JSON.stringify(path.startsWith('/v3/')?{...voice,voice_id:id}:{plan:'free',credits:{plan_credits:15000,used_credits:0},limits:{concurrency_limit:1}}),{headers:{'content-type':'application/json'}})};
 try{const result=await inspectAccount(new TypecastClient({apiKey:'test-not-a-key',...ATTRIBUTION}),id);assert.equal(result.matchesNayun,true);assert.deepEqual(paths,[`/v3/voices/${id}`,'/v1/users/me/subscription']);}finally{globalThis.fetch=original}
});

test('Nayoon v31 preparation rejects obsolete model approval',async()=>{const s=await setup();assert.equal(s.plan.requests[0].body.model,'ssfm-v31');let calls=0;await assert.rejects(generateAudio({...s,approval:{...s.approval,voice:{...voice,models:[{version:'ssfm-v30'}]}},client:{textToSpeech(){calls++}}}));assert.equal(calls,0);});


test('free-only generation checks live plan and remaining credits before each billable request',async()=>{
 const base=await setup();const s={...base,freeOnly:true};let calls=0;
 const client={async getMySubscription(){return {plan:'free',credits:{plan_credits:2,used_credits:0}}},async textToSpeech(){calls++;return {audioData:wav()}}};
 for(const subscription of [{plan:'pro',credits:{plan_credits:15000,used_credits:0}},{plan:'free',credits:{plan_credits:2,used_credits:1}},{plan:'free',credits:{plan_credits:15000}},{plan:'free',credits:{plan_credits:NaN,used_credits:0}}]) {
  await assert.rejects(generateAudio({...s,client:{...client,async getMySubscription(){return subscription}}}));
  assert.equal(calls,0);
 }
 await generateAudio({...s,client});assert.equal(calls,1);
 await generateAudio({...s,client:{...client,async getMySubscription(){throw Error('Offline reuse must not inspect')}}});assert.equal(calls,1);
});
test('free budget rechecked between requests without losing first successful asset',async()=>{
 const plan=planAudio([{id:'a',korean:'약국',sourceVersion:1},{id:'b',korean:'서점',sourceVersion:1}],voice.voice_id);
 const s=await setup();let calls=0;
 await assert.rejects(generateAudio({...s,plan,freeOnly:true,approval:{...s.approval,planHash:plan.planHash,requestKeys:plan.requests.map(r=>r.key)},client:{async getMySubscription(){return {plan:'free',credits:{plan_credits:2,used_credits:calls*2}}},async textToSpeech(){calls++;return {audioData:wav()}}}}));
 assert.equal(calls,1);validateWav(await readFile(join(s.directory,plan.requests[0].key+'.wav')));
});

test('attach candidate audio preserves release gates and refuses stale text or damaged assets',async()=>{
 const {attachCandidateAudio}=await import('./typecast-audio.mjs');
 const s=await setup();await generateAudio({...s,client:{async textToSpeech(){return {audioData:wav()}}}});
 const root=await mkdtemp(join(tmpdir(),'kst-audio-pack-')),manifestPath=join(root,'manifest.json');
 const manifest={testOnly:true,signs:signs.map(s=>({...s,reviewed:false})),questions:[]};
 await writeFile(manifestPath,JSON.stringify(manifest));
 await attachCandidateAudio({manifestPath,directory:s.directory,voiceID:voice.voice_id});
 const linked=JSON.parse(await readFile(manifestPath));
 assert.equal(linked.signs.length,2);assert.equal(linked.signs[0].pronunciation.path,linked.signs[1].pronunciation.path);
 assert.equal(linked.signs[0].pronunciation.approved,false);assert.equal(linked.signs[0].reviewed,false);
 assert.equal(linked.signs[1].pronunciation.sourceVersion,2);
 await attachCandidateAudio({manifestPath,directory:s.directory,voiceID:voice.voice_id});
 const saved=await readFile(manifestPath);assert.deepEqual(JSON.parse(saved),linked);
 const bad={...linked,testOnly:false};await writeFile(manifestPath,JSON.stringify(bad));
 await assert.rejects(attachCandidateAudio({manifestPath,directory:s.directory,voiceID:voice.voice_id}));
 await writeFile(manifestPath,saved);await writeFile(join(s.directory,s.plan.requests[0].key+'.wav'),'bad');
 await assert.rejects(attachCandidateAudio({manifestPath,directory:s.directory,voiceID:voice.voice_id}));assert.deepEqual(await readFile(manifestPath),saved);
 const stale=structuredClone(manifest);stale.signs[0].korean='new text';await writeFile(manifestPath,JSON.stringify(stale));
 await assert.rejects(attachCandidateAudio({manifestPath,directory:s.directory,voiceID:voice.voice_id}));
});
