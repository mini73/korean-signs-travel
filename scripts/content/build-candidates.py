"""Copy the nine existing candidate photographs; never approve or promote content."""
import json, hashlib, pathlib, shutil
root=pathlib.Path(__file__).resolve().parents[2]
source=root.parent/'korean-signs/content'
out=root/'content/candidates/legacy-nine'
if (out/'manifest.json').exists(): raise SystemExit('Candidate exists; preserve review history')
signs=json.loads((source/'signs.json').read_text())
locales=['en','ja','zh-Hans','zh-Hant']
prompts=[
 ['You need medicine. Which sign should you look for?','薬を買いたいです。どの看板を探しますか？','你想买药。应该找哪个招牌？','你想買藥。應該找哪個招牌？'],
 ['You need a drink and a quick snack. Which shop sign fits?','飲み物と軽食を買いたいです。どのお店の看板が合いますか？','你想买饮料和零食。哪个商店招牌合适？','你想買飲料和零食。哪個商店招牌合適？'],
 ['You need a bank counter. Which sign fits?','銀行の窓口を探しています。どの看板が合いますか？','你在找银行柜台。哪个招牌合适？','你在找銀行櫃檯。哪個招牌合適？'],
 ['You want to exchange foreign currency. Which sign fits?','外貨を両替したいです。どの看板が合いますか？','你想兑换外币。哪个招牌合适？','你想兌換外幣。哪個招牌合適？'],
 ['You need to see a doctor. Which sign fits?','医師の診察を受けたいです。どの看板が合いますか？','你需要看医生。哪个招牌合适？','你需要看醫生。哪個招牌合適？'],
 ['You are looking for a restroom. Which sign fits?','トイレを探しています。どの看板が合いますか？','你在找洗手间。哪个招牌合适？','你在找洗手間。哪個招牌合適？'],
 ['You want a grocery mart. Which sign fits?','食料品を買うマートを探しています。どの看板が合いますか？','你在找购买食品的超市。哪个招牌合适？','你在找購買食品的超市。哪個招牌合適？'],
 ['You need a place to wash clothes. Which sign fits?','衣類を洗う場所が必要です。どの看板が合いますか？','你需要洗衣服的地方。哪个招牌合适？','你需要洗衣服的地方。哪個招牌合適？'],
 ['You want food packed to take away. Which word fits?','料理を持ち帰りたいです。どの言葉が合いますか？','你想把食物打包带走。哪个词合适？','你想把食物打包帶走。哪個詞合適？']]
manifest=dict(schemaVersion=1,id='legacy-nine-candidate',version=1,testOnly=True,kinds=[],signs=[],questions=[])
reviews=[]
(out/'photos').mkdir(parents=True,exist_ok=True)
for i,s in enumerate(signs):
 data=(source/'photos'/s['photo']).read_bytes(); path='photos/'+s['photo']; (out/path).write_bytes(data)
 sha=hashlib.sha256(data).hexdigest(); kind='kind-'+s['pictogram']
 manifest['kinds'].append(dict(id=kind,reviewed=False,sourceVersion=1,labels=[dict(locale=l,sourceVersion=1,reviewed=False,text=s['translations'][l]['meaning']) for l in locales]))
 x,y,w,h=s['rect']
 manifest['signs'].append(dict(id=s['id'],kindID=kind,sourceVersion=1,korean=s['korean'],reviewed=False,rightsReference='review.json#'+s['id'],reviewReference='',photo=dict(path=path,sha256=sha,focus=dict(x=x,y=y,width=w,height=h)),translations=[dict(locale=l,sourceVersion=1,reviewed=False,meaning=s['translations'][l]['meaning'],context=s['translations'][l]['context']) for l in locales]))
 choices=[signs[(i+j)%len(signs)] for j in range(4)]
 manifest['questions'].append(dict(id='question-'+s['id'],signID=s['id'],sourceVersion=1,reviewed=False,translations=[dict(locale=l,sourceVersion=1,reviewed=False,prompt=prompts[i][n],hint=s['translations'][l]['context'],explanation=s['korean']+' — '+s['translations'][l]['meaning'],choices=[dict(id=c['id'],text=c['translations'][l]['meaning'],correct=c['id']==s['id']) for c in choices]) for n,l in enumerate(locales)]))
 reviews.append(dict(signID=s['id'],sourceVersion=1,source=s['source'],author=s['author'],license=s['license'],licenseURL=s['licenseUrl'],photoSHA256=sha,rightsStatus='inherited-metadata-needs-verification',korean=s['korean'],transcription=dict(origin='legacy signs.json',rawOCR=None,corrections=[],machineVisualCheck='target phrase visible; not full shop-name transcription',humanReviewed=False),translations={l:'draft-needs-human-review' for l in locales},quiz='draft-needs-human-review',focus='legacy-normalized-region-needs-review',pronunciation=dict(text=s['korean'],file=None,status='not-generated',legacyAudio='macOS Yuna temporary; not imported'),humanReviewed=False,userApproved=False,releaseReady=False))
for name,value in [('manifest.json',manifest),('review.json',reviews)]: (out/name).write_text(json.dumps(value,ensure_ascii=False,indent=2)+'\n')
(out/'source.json').write_text(json.dumps(dict(path=str(source/'signs.json'),sha256=hashlib.sha256((source/'signs.json').read_bytes()).hexdigest(),note='Candidate copy. No original changed; no reviewed status inferred.'),ensure_ascii=False,indent=2)+'\n')
print('Prepared',len(signs),'candidates; production unchanged; all reviews pending')
