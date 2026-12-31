import sys,json,os,re,urllib.request,urllib.error,urllib.parse; sys.path.insert(0,'.github/scripts')
import raid_roster as R
a=R.Api('eu'); os.makedirs('bossart',exist_ok=True)
def go(u):
    try: return json.load(urllib.request.urlopen(urllib.request.Request(u,headers={"Authorization":"Bearer "+a.token}),timeout=30))
    except urllib.error.HTTPError as e: print('HTTP',e.code,u.split('?')[0][-70:]); return None
B='https://eu.api.blizzard.com/data/wow/'; NS='static-forever-eu'
print('JOURNAL',json.dumps(go(f'{B}journal-encounter/index?namespace={NS}&locale=en_GB'))[:300])
for n in ["Chillhowl","Elder Tangleclaw","Khalith the Dreadspinner","Khalith","Arrax","Well of Sorrow","Amethrax","Del'lynar Songwood","Ravus","Darlissa","Sonya Darkhallow","Onyxia"]:
    r=go(f'{B}search/creature?namespace={NS}&name.en_GB={urllib.parse.quote(n)}&_pageSize=100') or {}
    res=[x['data'] for x in r.get('results',[])]
    hit=[x for x in res if n.lower() in (x['name'].get('en_GB') or '').lower()]
    print('FIND',n,len(res),[(x['id'],x['name'].get('en_GB'),[c['id'] for c in x.get('creature_displays',[])]) for x in hit][:6])
    for x in hit[:3]:
        for c in x.get('creature_displays',[])[:2]:
            m=go(f"{B}media/creature-display/{c['id']}?namespace={NS}")
            for s in (m or {}).get('assets',[]):
                f=f"bossart/{re.sub('[^a-z]+','-',n.lower())}-{x['id']}-{c['id']}-{s['key']}.{s['value'].split('.')[-1][:4]}"
                try: open(f,'wb').write(urllib.request.urlopen(s['value'],timeout=30).read()); print('ART',f,s['value'],os.path.getsize(f))
                except Exception as ex: print('DLERR',ex,s['value'])
