import sys,json,os,urllib.request,urllib.parse,urllib.error; sys.path.insert(0,'.github/scripts')
import raid_roster as R
a=R.Api('eu'); os.makedirs('specicons',exist_ok=True)
def go(u):
    try: return json.load(urllib.request.urlopen(urllib.request.Request(u,headers={"Authorization":"Bearer "+a.token}),timeout=30))
    except urllib.error.HTTPError as e: print('HTTP',e.code,u); return None
idx=None
for ns in ('static-1.60.1_70399-forever-eu','static-forever-eu'):
    idx=go(f'https://eu.api.blizzard.com/data/wow/playable-specialization/index?namespace={ns}&locale=en_GB')
    if idx: break
print('NS',ns,json.dumps(idx)[:600])
for s in (idx or {}).get('character_specializations',[]):
    d=go(s['key']['href']+'&locale=en_GB') or {}
    m=go(d['media']['key']['href']) if d.get('media') else None
    url=next((x['value'] for x in (m or {}).get('assets',[]) if x['key']=='icon'),None)
    c=(d.get('playable_class') or {}).get('name'); print('SPEC',s['id'],s['name'],c,url)
    if url:
        try: open(f"specicons/{c}-{s['name']}.jpg".lower().replace(' ','-'),'wb').write(urllib.request.urlopen(url,timeout=30).read())
        except Exception as e: print('DL',e)
