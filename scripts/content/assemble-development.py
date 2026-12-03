"""Rebuild only this generated, unreviewed Debug pack; keep source IDs and bytes intact."""
import hashlib, html, json, re, shutil
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
SRC=ROOT/'content/candidates'
OUT=SRC/'app-development'
LOCALES=['en','ja','zh-Hans','zh-Hant']
def read(p):return json.loads(p.read_text())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def plain(s):return html.unescape(re.sub('<[^>]+>','',s)).strip()
def preserve_audio(sign, previous, root):
 audio=previous.get('pronunciation') if previous else None
 if not audio:return
 path=Path(audio['path'])
 assert not path.is_absolute() and '..' not in path.parts
 file=(root/path).resolve()
 assert file.is_relative_to(root.resolve())
 # Changed text/version must be regenerated explicitly; keep the old asset for evidence.
 if audio['text']!=sign['korean'] or audio['sourceVersion']!=sign['sourceVersion']:return
 assert audio['language']=='kor' and file.is_file() and sha(file)==audio['sha256']
 assert audio['reviewed'] is False and audio['approved'] is False
 sign['pronunciation']=audio
def build():
 previous={s['id']:s for s in read(OUT/'manifest.json')['signs']} if (OUT/'manifest.json').exists() else {}
 legacy=SRC/'legacy-nine'; expansion=SRC/'commons-expansion-20261110'
 m=read(legacy/'manifest.json');reviews=read(legacy/'review.json');credits=[]
 m.update(id='app-development-candidates',version=2,testOnly=True)
 selected=read(expansion/'selection.json')['selected'];catalog={r['pageID']:r for r in read(expansion/'catalog.json')}
 OUT.mkdir(exist_ok=True);(OUT/'photos').mkdir(exist_ok=True)
 for s,r in zip(m['signs'],reviews):
  assert s['id']==r['signID'] and not s['reviewed']
  shutil.copyfile(legacy/s['photo']['path'],OUT/s['photo']['path'])
  credits.append(dict(signID=s['id'],author=r['author'],sourceURL=r['source'],license=r['license'],licenseURL=r['licenseURL'],changes='Existing candidate image; source-to-file match and final rights review pending.'))
 for n,s in enumerate(selected):
  row=catalog[s['pageID']];info=row['info'];meta=info['extmetadata'];identifier='commons-'+str(s['pageID']);file=identifier+'.jpg'
  original=next((expansion/'originals').glob(identifier+'.*'));processed=expansion/'processed'/file
  assert row['eligibleDownload'] and processed.exists()
  assert identifier not in [x['id'] for x in m['signs']]
  path='photos/'+file;shutil.copyfile(processed,OUT/path);digest=sha(OUT/path)
  assert digest not in [x['photo']['sha256'] for x in m['signs']]
  if s['kindID'] not in [k['id'] for k in m['kinds']]:
   m['kinds'].append(dict(id=s['kindID'],sourceVersion=1,reviewed=False,labels=[dict(locale=l,text=s['meanings'][j],sourceVersion=1,reviewed=False) for j,l in enumerate(LOCALES)]))
  sign=dict(id=identifier,kindID=s['kindID'],sourceVersion=1,korean=s['korean'],reviewed=False,rightsReference='review.json#'+identifier,reviewReference='',photo=dict(path=path,sha256=digest,focus=dict(zip(['x','y','width','height'],s['focus']))),translations=[dict(locale=l,sourceVersion=1,reviewed=False,meaning=s['meanings'][j],context=s['contexts'][j]) for j,l in enumerate(LOCALES)])
  m['signs'].append(sign)
  distractors=[m['signs'][i] for i in [0,2,3]]
  choices=distractors[:];choices.insert(n%4,sign)
  m['questions'].append(dict(id='question-'+identifier,signID=identifier,sourceVersion=1,reviewed=False,translations=[dict(locale=l,sourceVersion=1,reviewed=False,prompt=s['prompts'][j],hint=s['contexts'][j],explanation=s['korean']+' — '+s['meanings'][j],choices=[dict(id=c['id'],text=c['translations'][j]['meaning'],correct=c['id']==identifier) for c in choices]) for j,l in enumerate(LOCALES)]))
  credit=dict(signID=identifier,author=plain(meta['Artist']['value']),sourceURL=info['descriptionurl'],license=row['license'],licenseURL=meta['LicenseUrl']['value'],changes='Full frame resized to at most 1800 px and encoded as JPEG; no cropping. Derived image retains the source license.')
  credits.append(credit)
  reviews.append(dict(**credit,sourceVersion=1,korean=s['korean'],originalURL=info['url'],originalSHA256=sha(original),photoSHA256=digest,originalDimensions=[info['width'],info['height']],transcription=dict(origin='Apple Vision accurate ko-KR + en-US',ocrEvidence='commons-expansion-20261110/processed/'+identifier+'.json',corrections=s['corrections'],visualCheck=s['notes'],humanReviewed=False),rightsStatus='license-permits-commercial-and-modification-other-rights-review-pending',translations={l:'draft-needs-human-review' for l in LOCALES},quiz='draft-needs-human-review',focus='machine-marked-needs-human-review',pronunciation=dict(text=s['korean'],file=None,status='not-generated'),humanReviewed=False,userApproved=False,releaseReady=False))
 for sign in m['signs']:
  preserve_audio(sign,previous.get(sign['id']),OUT)
  if audio:=sign.get('pronunciation'):
   row=next(r for r in reviews if r['signID']==sign['id'])
   row['pronunciation']=dict(text=audio['text'],file=audio['path'],status='generated-unreviewed')
 for name,data in [('manifest.json',m),('review.json',reviews),('attribution.json',credits)]:
  (OUT/name).write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
 assert len({s['id'] for s in m['signs']})==len(m['signs'])==13
 assert all(not s['reviewed'] for s in m['signs'])
 for q in m['questions']:
  for t in q['translations']:
   assert sum(c['correct'] for c in t['choices'])==1
   assert next(c['id'] for c in t['choices'] if c['correct'])==q['signID']
 print('Debug candidates:',len(m['signs']),'new:',len(selected),'approved: 0')
if __name__=='__main__':build()
