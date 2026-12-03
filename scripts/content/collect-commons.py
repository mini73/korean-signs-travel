"""Bounded Commons candidate acquisition. Originals and evidence are append-only; no approval."""
import argparse, hashlib, html, json, re, time
from pathlib import Path
from urllib.parse import urlencode,urlparse
from urllib.request import Request,urlopen
from urllib.error import HTTPError
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'content/candidates/commons-expansion-20261110'
UA='KoreanSignsTravelResearch/0.1 (educational local candidate review)'
CATEGORIES=['Shop signs in South Korea','Prohibition signs in South Korea','Warning signs in South Korea','Transport signs in South Korea','Park signs in South Korea','Korean-language signs in South Korea','Signs in South Korea']
def get(url,limit=4000000):
 if urlparse(url).scheme!='https' or urlparse(url).hostname not in ['commons.wikimedia.org','upload.wikimedia.org']:raise ValueError('untrusted URL')
 for attempt in range(4):
  try:
   response=urlopen(Request(url,headers={'User-Agent':UA}),timeout=35);break
  except HTTPError as e:
   if e.code!=429 or attempt==3 or urlparse(url).hostname=='upload.wikimedia.org':raise
   time.sleep(min(45,max(5,float(e.headers.get('Retry-After','10')))))
 with response as r:
  if urlparse(r.url).hostname not in ['commons.wikimedia.org','upload.wikimedia.org']:raise ValueError('redirect')
  data=r.read(limit+1)
  if len(data)>limit:raise ValueError('size limit')
  return data

def api(**kw):return json.loads(get('https://commons.wikimedia.org/w/api.php?'+urlencode(dict(action='query',format='json',**kw))))
def plain(s):return html.unescape(re.sub('<[^>]+>','',s)).strip()
def license_allowed(s):return bool(re.fullmatch(r'CC (?:BY|BY-SA) (?:2\.0|2\.5|3\.0|4\.0)|CC0',s))
def save(path,data):
 path.parent.mkdir(parents=True,exist_ok=True)
 if path.exists():
  if path.read_bytes()!=data:raise ValueError('refuse overwrite '+str(path))
 else:path.write_bytes(data)
def main():
 p=argparse.ArgumentParser();p.add_argument('--standard',action='store_true');p.add_argument('--small-first',action='store_true');p.add_argument('--download',action='store_true');p.add_argument('--limit',type=int,default=180);a=p.parse_args();OUT.mkdir(parents=True,exist_ok=True)
 if not a.download:raise SystemExit('Network collection requires --download')
 catalog=OUT/'catalog.json'
 if catalog.exists(): rows=json.loads(catalog.read_text())
 else:
  todo=[(c,0) for c in CATEGORIES];seen=set();files={}
  while todo and len(seen)<55 and len(files)<900:
   cat,depth=todo.pop(0)
   if cat in seen:continue
   seen.add(cat)
   try:
    doc=api(list='categorymembers',cmtitle='Category:'+cat,cmlimit=500)
    for x in doc.get('query',{}).get('categorymembers',[]):
     if x['ns']==6:files.setdefault(x['pageid'],dict(title=x['title'],category=cat))
     elif x['ns']==14 and depth<2:todo.append((x['title'][9:],depth+1))
   except Exception as e:print('category failed',cat,str(e),flush=True)
   time.sleep(2)
  rows=[];ids=list(files)
  for i in range(0,len(ids),40):
   doc=api(pageids='|'.join(map(str,ids[i:i+40])),prop='imageinfo',iiprop='url|size|mime|sha1|extmetadata')
   for key,v in doc.get('query',{}).get('pages',{}).items():
    if not v.get('imageinfo'):continue
    info=v['imageinfo'][0];m=info.get('extmetadata',{});lic=plain(m.get('LicenseShortName',{}).get('value',''))
    row=dict(pageID=int(key),**files[int(key)],info=info,license=lic,status='metadata-only',reviewed=False)
    row['eligibleDownload']=license_allowed(lic) and info.get('mime') in ['image/jpeg','image/png'] and min(info.get('width',0),info.get('height',0))>=600 and info.get('size',0)<=25000000
    rows.append(row)
   time.sleep(2)
  save(catalog,json.dumps(rows,ensure_ascii=False,indent=2).encode())
  print('metadata',len(rows),'permitted',sum(x['eligibleDownload'] for x in rows),flush=True)
 # Round-robin categories avoids filling every slot with one photo walk.
 groups={}
 for row in rows:
  if row['eligibleDownload']:groups.setdefault(row['category'],[]).append(row)
 ordered=[]
 while any(groups.values()):
  for items in groups.values():
   if items:ordered.append(items.pop(0))
 if a.small_first:ordered.sort(key=lambda r:r['info']['size'])
 if a.standard:
  thumbFile=OUT/'standard-1920-metadata.json'
  if thumbFile.exists(): thumbs=json.loads(thumbFile.read_text())
  else:
   thumbs={}
   for i in range(0,min(len(ordered),a.limit),40):
    doc=api(pageids='|'.join(str(r['pageID']) for r in ordered[i:i+40]),prop='imageinfo',iiprop='url|size',iiurlwidth=1920)
    for key,value in doc.get('query',{}).get('pages',{}).items():
     if value.get('imageinfo'):thumbs[key]=value['imageinfo'][0]
    time.sleep(2)
   save(thumbFile,json.dumps(thumbs,ensure_ascii=False,indent=2).encode())
 results=[]; hashes=set()
 for row in ordered:
  if sum(x.get('downloaded',False) for x in results)>=a.limit:break
  ext='.jpg' if row['info']['mime']=='image/jpeg' else '.png';path=OUT/('source-1920' if a.standard else 'originals')/f"commons-{row['pageID']}{ext}"
  try:
   original=OUT/'originals'/path.name
   url=thumbs.get(str(row['pageID']),{}).get('thumburl') if a.standard else row['info']['url']
   if not url:continue
   data=path.read_bytes() if path.exists() else original.read_bytes() if original.exists() else get(url,25000000)
   if not (data.startswith(b'\xff\xd8\xff') or data.startswith(b'\x89PNG\r\n\x1a\n')):raise ValueError('not image')
   sha=hashlib.sha256(data).hexdigest()
   if sha in hashes:results.append(dict(pageID=row['pageID'],downloaded=False,reason='identical-bytes'));continue
   save(path,data);hashes.add(sha);results.append(dict(pageID=row['pageID'],downloaded=True,path=str(path.relative_to(OUT)),sha256=sha,bytes=len(data),downloadURL=url,fullOriginal=original.exists() or not a.standard))
   print('downloaded',len(hashes),row['pageID'],flush=True)
  except Exception as e:
   results.append(dict(pageID=row['pageID'],downloaded=False,reason=str(e)));print('failed',row['pageID'],str(e),flush=True)
   if isinstance(e,HTTPError) and e.code==429:
    print('Server rate limit: stopping, preserve originals and resume later',flush=True)
    break
  time.sleep(2)
 (OUT/f'acquisition-{time.time_ns()}.json').write_text(json.dumps(results,ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
