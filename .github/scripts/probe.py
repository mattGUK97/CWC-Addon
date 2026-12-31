import sys,json,os,re,urllib.request,urllib.error; sys.path.insert(0,'.github/scripts')
import raid_roster as R
a=R.Api('eu'); os.makedirs('bossart',exist_ok=True)
def go(u,q=False):
    try: return json.load(urllib.request.urlopen(urllib.request.Request(u,headers={"Authorization":"Bearer "+a.token}),timeout=30))
    except urllib.error.HTTPError as e:
        if not q: print('HTTP',e.code,u)
B='https://eu.api.blizzard.com/data/wow/'
for ns in ('static-forever-eu','static-1.60.1_70399-forever-eu'):
    idx=go(f'{B}journal-instance/index?namespace={ns}&locale=en_GB')
    if idx: break
print('NS',ns)
for i in (idx or {}).get('instances',[]):
    print('INST',i['id'],i['name'])
    if not re.search('Barrow Deeps|Hyjal Summit|Onyxia',i['name']): continue
    d=go(i['key']['href']+'&locale=en_GB') or {}
    print('DETAIL',json.dumps(d)[:1500])
    for n,e in enumerate(d.get('encounters',[])):
        x=go(e['key']['href']+'&locale=en_GB') or {}
        print('ENC',i['name'],n+1,e['name'],e['id'],[(c.get('name'),c.get('id')) for c in x.get('creatures',[])])
        for c in x.get('creatures',[])[:1]:
            m=go(c['creature_display']['key']['href'])
            for s in (m or {}).get('assets',[]):
                print('ART',s)
                try: open(f"bossart/{re.sub('[^a-z]+','-',i['name'].lower())}-{n+1}-{s['key']}.{s['value'].split('.')[-1][:4]}",'wb').write(urllib.request.urlopen(s['value'],timeout=30).read())
                except Exception as ex: print('DLERR',ex)
