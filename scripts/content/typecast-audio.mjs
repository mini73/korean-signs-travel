// Offline asset tooling only. Default is a dry-run; no key or SDK import is needed.
import {createHash} from 'node:crypto';
import {readFile,writeFile,mkdir,rename,rmdir,lstat} from 'node:fs/promises';
import {resolve,join,dirname} from 'node:path';
import {pathToFileURL} from 'node:url';
export const ATTRIBUTION={source:'api-page',generatedBy:'codex'};
export const SETTINGS={model:'ssfm-v31',language:'kor',prompt:{emotion_type:'preset',emotion_preset:'normal',emotion_intensity:1},output:{audio_format:'wav',target_lufs:-14}};
const hash=x=>createHash('sha256').update(x).digest('hex');
const read=async p=>JSON.parse(await readFile(p,'utf8'));
async function exists(p){try{await lstat(p);return true}catch(e){if(e.code==='ENOENT')return false;throw e}}
export function resolveNayun(voices){
 const matches=voices.filter(v=>v.voice_name?.kor?.trim()==='나윤'&&v.models?.some(m=>(m.version??m)===SETTINGS.model));
 if(matches.length!==1)throw Error('Nayun voice/model is unverified or ambiguous');return matches[0];
}
export async function inspectAccount(client,voiceID){
 if(!/^tc_[a-zA-Z0-9]+$/.test(voiceID??''))throw Error('Exact voice ID required');
 const voice=await client.getVoiceV3(voiceID);
 if(voice.voice_id!==voiceID)throw Error('Unexpected voice identity');
 const subscription=await client.getMySubscription();
 return {voice,matchesNayun:voice.voice_name?.kor?.trim()==='나윤',supportsRequestedModel:voice.models?.some(m=>(m.version??m)===SETTINGS.model)===true,subscription:{plan:subscription.plan,credits:subscription.credits,limits:subscription.limits},ttsRequested:false};
}
export function planAudio(signs,voiceID){
 const ids=new Set(),requests=new Map();
 for(const s of signs){
  if(!/^[a-zA-Z0-9_-]+$/.test(s.id)||ids.has(s.id)||typeof s.korean!=='string'||!s.korean.trim()||[...s.korean].length>2000||!Number.isSafeInteger(s.sourceVersion)||s.sourceVersion<1)throw Error('Invalid sign ID, text or version');
  ids.add(s.id);const body={text:s.korean,voice_id:voiceID,...SETTINGS},key=hash(JSON.stringify(body));
  if(!requests.has(key))requests.set(key,{key,body,signs:[]});requests.get(key).signs.push({id:s.id,sourceVersion:s.sourceVersion});
 }
 const rows=[...requests.values()];return {ready:typeof voiceID==='string'&&voiceID.startsWith('tc_'),attribution:ATTRIBUTION,requests:rows,characters:rows.reduce((n,r)=>n+[...r.body.text].length,0),planHash:hash(JSON.stringify(rows))};
}
export function validateWav(b){
 if(b.length<44||b.toString('ascii',0,4)!=='RIFF'||b.toString('ascii',8,12)!=='WAVE'||b.readUInt32LE(4)+8!==b.length)throw Error('Invalid WAV');
 let fmt=false,data=false,align=0,pcmBytes=0,p=12;
 for(;p+8<=b.length;){const tag=b.toString('ascii',p,p+4),n=b.readUInt32LE(p+4),end=p+8+n;if(end>b.length)throw Error('Truncated WAV');
 if(tag==='fmt '){if(fmt||n<16||b.readUInt16LE(p+8)!==1||b.readUInt16LE(p+10)!==1||b.readUInt32LE(p+12)!==44100||b.readUInt16LE(p+22)!==16||b.readUInt16LE(p+20)!==2||b.readUInt32LE(p+16)!==88200)throw Error('Expected mono PCM16 44100 Hz');fmt=true;align=2;}
 if(tag==='data'){if(data)throw Error('Duplicate PCM data');pcmBytes=n;data=n>0;}p=end+(n%2);if(p>b.length)throw Error('Truncated padding');
 }
 if(p!==b.length||!fmt||!data||pcmBytes%align)throw Error('Missing PCM audio');return {format:'wav',sampleRate:44100,duration:pcmBytes/88200};
}
export async function generateAudio({plan,directory,approval,client,freeOnly=false}){
 const expected=planAudio(plan.requests.flatMap(r=>r.signs.map(s=>({...s,korean:r.body.text}))),approval?.voice?.voice_id);
 if(!plan.ready||approval?.approved!==true||approval.planHash!==plan.planHash||expected.planHash!==plan.planHash||resolveNayun([approval.voice]).voice_id!==plan.requests[0]?.body.voice_id||JSON.stringify(approval.requestKeys)!==JSON.stringify(plan.requests.map(r=>r.key)))throw Error('Exact generation approval required');
 await mkdir(directory,{recursive:true});const lock=join(directory,'.generation-lock');await mkdir(lock);
 try{for(const r of plan.requests){
  const meta=join(directory,r.key+'.json'),file=r.key+'.wav',target=join(directory,file),pending=join(directory,r.key+'.pending.json');
  if(await exists(meta)){
   const saved=await read(meta),bytes=await readFile(target);validateWav(bytes);
   if(saved.key!==r.key||saved.sha256!==hash(bytes)||JSON.stringify(saved.request)!==JSON.stringify(r.body))throw Error('Existing asset mismatch; preserve and investigate');
   // Same sound may serve a new ID/version without another billable generation.
   const merged=[...saved.signs];for(const s of r.signs)if(!merged.some(x=>x.id===s.id&&x.sourceVersion===s.sourceVersion))merged.push(s);
   if(merged.length!==saved.signs.length){await writeFile(meta+'.tmp',JSON.stringify({...saved,signs:merged},null,2),{flag:'wx'});await rename(meta+'.tmp',meta);}continue;
  }
  if(await exists(pending)||await exists(target))throw Error('Uncertain previous request; no automatic regeneration');
  if(freeOnly){
   const subscription=await client.getMySubscription(),credits=subscription.credits;
   if(subscription.plan!=='free'||!Number.isSafeInteger(credits?.plan_credits)||!Number.isSafeInteger(credits?.used_credits)||credits.used_credits<0||credits.plan_credits-credits.used_credits<[...r.body.text].length)throw Error('Verified free credits required; no synthesis requested');
  }
  await writeFile(pending,JSON.stringify({key:r.key,request:r.body,status:'request-may-have-been-sent',attribution:ATTRIBUTION}),{flag:'wx'});
  let bytes;try{bytes=Buffer.from((await client.textToSpeech(r.body)).audioData)}catch{throw Error('Generation response uncertain; inspect account before retrying');}
  const audio=validateWav(bytes);await writeFile(target,bytes,{flag:'wx'});
  await writeFile(meta+'.tmp',JSON.stringify({key:r.key,request:r.body,signs:r.signs,file,sha256:hash(bytes),bytes:bytes.length,...audio,status:'generated-unreviewed',reviewed:false,approved:false,attribution:ATTRIBUTION},null,2),{flag:'wx'});await rename(meta+'.tmp',meta);
 }}finally{await rmdir(lock);}
}
export async function attachCandidateAudio({manifestPath,directory,voiceID}) {
 const manifest=await read(manifestPath);
 if(manifest.testOnly!==true)throw Error('Candidate pack required; release content is never auto-approved');
 const plan=planAudio(manifest.signs,voiceID),assets=[];
 for(const request of plan.requests){
  const meta=await read(join(directory,request.key+'.json')),bytes=await readFile(join(directory,request.key+'.wav'));
  validateWav(bytes);
  if(meta.key!==request.key||JSON.stringify(meta.request)!==JSON.stringify(request.body)||meta.sha256!==hash(bytes)||!request.signs.every(s=>meta.signs.some(x=>x.id===s.id&&x.sourceVersion===s.sourceVersion)))throw Error('Unverified audio binding');
  assets.push({request,meta,bytes,path:'audio/'+request.key+'.wav'});
 }
 const root=dirname(resolve(manifestPath));await mkdir(join(root,'audio'),{recursive:true});
 for(const asset of assets){
  const target=join(root,asset.path);
  if(await exists(target)){if(hash(await readFile(target))!==asset.meta.sha256)throw Error('Preserve conflicting candidate file');}
  else await writeFile(target,asset.bytes,{flag:'wx'});
  for(const binding of asset.request.signs){
   const sign=manifest.signs.find(s=>s.id===binding.id);
   sign.pronunciation={path:asset.path,sha256:asset.meta.sha256,sourceVersion:sign.sourceVersion,text:sign.korean,language:'kor',reviewed:false,approved:false,reviewReference:''};
  }
 }
 await writeFile(manifestPath+'.audio.tmp',JSON.stringify(manifest,null,2)+'\n',{flag:'wx'});
 await rename(manifestPath+'.audio.tmp',manifestPath);
 return {linked:manifest.signs.length,releaseApproved:0};
}
async function main(){
 const [mode,manifestPath,output,approvalPath]=process.argv.slice(2);
 if(!['--dry-run','--generate','--inspect-account'].includes(mode))throw Error('Use --dry-run manifest [voiceID], --inspect-account voiceID, or --generate manifest output approval.json');
 if(mode==='--dry-run'){const manifest=await read(manifestPath);console.log(JSON.stringify(planAudio(manifest.signs,output??null),null,2));return;}
 if(!process.env.TYPECAST_API_KEY?.trim())throw Error('TYPECAST_API_KEY is not configured');
 // Reuse the installed official SDK without installing or modifying the legacy project.
 const sdk=process.env.TYPECAST_SDK_PATH??resolve(import.meta.dirname,'../../../korean-signs/node_modules/@neosapience/typecast-js/lib/index.js');
 const {TypecastClient}=await import(pathToFileURL(sdk));const client=new TypecastClient({apiKey:process.env.TYPECAST_API_KEY,...ATTRIBUTION});
 if(mode==='--inspect-account'){console.log(JSON.stringify(await inspectAccount(client,manifestPath)));return;}
 const approval=await read(approvalPath),manifest=await read(manifestPath),plan=planAudio(manifest.signs,approval.voice?.voice_id);
 // Refresh identity immediately before approved generation; never silently substitute a voice.
 const live=await inspectAccount(client,approval.voice.voice_id);if(!live.matchesNayun||!live.supportsRequestedModel)throw Error('Voice changed');
 await generateAudio({plan,directory:resolve(output),approval,client,freeOnly:true});console.log('Generation files saved; pronunciation review and user approval still required');
}
if(process.argv[1]&&import.meta.url===pathToFileURL(resolve(process.argv[1])).href)main().catch(()=>{console.error('Operation stopped. Check input, approval and local journals; no automatic retry.');process.exitCode=1});
