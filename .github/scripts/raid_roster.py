"""Builds the website's raid roster from Blizzard's API.  usage: raid_roster.py CONFIG OUT

OUT is also read first: it holds the last good roster, used for first-seen dates and for anyone
Blizzard has no profile for. On any problem the script stops without writing, so the last good
roster stays up. site/raid/config.json settings:
  raid_leaders  character slugs that get the Raid Leader icon (Guild Master and Officer come from the rank)
  leave_out  character slugs that never show, such as "first-surname" for an officer's alt
  fixed      {"first-surname": {"spec": "Feral", "role": "tank"}} overrides what Blizzard says
  progress   bosses killed by the guild, typed in by hand: Blizzard doesn't list raid kills for Forever
             names lists every boss and draws them as portraits from site/CWC-Addon/img/boss;
             anyone in no_icon gets a skull instead
  wanted     closes by itself when someone matching joins the team after the "added" date
"""
import base64, datetime, json, os, sys, time, urllib.error, urllib.parse, urllib.request

CLASSES = {1: "Warrior", 2: "Paladin", 3: "Hunter", 4: "Rogue", 5: "Priest", 7: "Shaman", 8: "Mage", 9: "Warlock", 11: "Druid"}
RENAME = {"Elemental Combat": "Elemental", "Shadow Magic": "Shadow", "Feral Combat": "Feral"}
TANK = {("Warrior", "Protection"), ("Paladin", "Protection")}
HEAL = {("Paladin", "Holy"), ("Priest", "Holy"), ("Priest", "Discipline"), ("Shaman", "Restoration"), ("Druid", "Restoration")}
DPS_ONLY = {"Hunter", "Rogue", "Mage", "Warlock"}
START = "2000-01-01"  # first-seen date for everyone already on the team at the first run


def role_of(cls, spec):
    if (cls, spec) in TANK: return "tank"
    if (cls, spec) in HEAL: return "healer"
    if spec or cls in DPS_ONLY: return "dps"
    return "unknown"


def specs_of(data):
    """Main spec first (the one in use), then the other one if it's different."""
    out = []
    groups = (data or {}).get("specialization_groups") or []
    for g in sorted(groups, key=lambda g: not g.get("is_active")):
        trees = [(t.get("spent_points") or 0, (t.get("specialization") or {}).get("name") or t.get("specialization_name")) for t in g.get("specializations") or []]
        trees = [t for t in trees if t[0] > 0 and t[1]]
        if trees:
            name = max(trees, key=lambda t: t[0])[1]
            name = RENAME.get(name, name)
            if name not in out: out.append(name)
    return out


def on_team(m, cfg):
    if m["slug"] in cfg["leave_out"]: return False
    return m["level"] >= cfg["min_level"] and (m["rank"] == cfg["raider_rank"] or m["rank"] in cfg["leader_ranks"])


def build(raw, cfg, prev, today):
    old = {m["slug"]: m for m in prev.get("team", [])}
    seen = dict(prev.get("seen", {}))
    team = []
    for m in raw:
        specs = m["specs"] or old.get(m["slug"], {}).get("specs", [])
        fix = cfg["fixed"].get(m["slug"], {})
        if fix.get("spec"): specs = [fix["spec"]] + [s for s in specs if s != fix["spec"]]
        seen.setdefault(m["slug"], today if prev else START)
        titles = {0: ["Guild Master"], 1: ["Officer"]}.get(m["rank"], []) + (["Raid Leader"] if m["slug"] in cfg["raid_leaders"] else [])
        team.append({"slug": m["slug"], "name": m["name"], "class": m["class"], "level": m["level"], "specs": specs, "titles": titles,
                     "role": fix.get("role") or role_of(m["class"], specs[0] if specs else None)})
    if len(team) < 1: raise SystemExit("No raiders found; keeping the last roster.")
    if len(old) >= 6 and not len(old) / 2 <= len(team) <= len(old) * 2:
        raise SystemExit(f"Team size jumped from {len(old)} to {len(team)}. Have the guild ranks moved? Keeping the last roster.")
    team.sort(key=lambda m: (m["class"], m["name"]))
    def filled(w):
        return any(m["class"] == w["class"] and seen[m["slug"]] > w["added"] and m["role"] == w["role"]
                   and (not w.get("spec") or m["specs"][:1] == [w["spec"]]) for m in team)
    wanted = [{k: w[k] for k in ("class", "spec", "role") if k in w} for w in cfg["wanted"] if not filled(w)]
    return {"team": team, "wanted": wanted, "progress": cfg["progress"], "seen": seen}


class Api:
    def __init__(self, region):
        self.region = region
        cid, sec = os.environ["BLIZZARD_CLIENT_ID"].strip(), os.environ["BLIZZARD_CLIENT_SECRET"].strip()
        auth = base64.b64encode(f"{cid}:{sec}".encode()).decode()
        req = urllib.request.Request("https://oauth.battle.net/token", data=b"grant_type=client_credentials", headers={"Authorization": "Basic " + auth})
        self.token = json.load(urllib.request.urlopen(req, timeout=30))["access_token"]

    def get(self, path):
        """The reply, or None when Blizzard has nothing there (404). Anything else is retried, then fails."""
        url = f"https://{self.region}.api.blizzard.com{urllib.parse.quote(path)}?namespace=profile-forever-{self.region}&locale=en_GB"
        for attempt in range(4):
            try:
                return json.load(urllib.request.urlopen(urllib.request.Request(url, headers={"Authorization": "Bearer " + self.token}), timeout=30))
            except urllib.error.HTTPError as e:
                if e.code == 404: return None
                if attempt == 3: raise
            except (urllib.error.URLError, TimeoutError):
                if attempt == 3: raise
            time.sleep(3 * (attempt + 1))


def fetch(cfg):
    api = Api(cfg["region"])
    roster = api.get(f"/data/wow/guild/{cfg['guild']}/roster")
    if not roster or not roster.get("members"): raise SystemExit("Blizzard sent no guild roster; keeping the last one.")
    raw = []
    for x in roster["members"]:
        c = x["character"]
        m = {"slug": c["slug"], "name": f"{c['name']} {c.get('surname', '')}".strip(), "level": c["level"], "rank": x["rank"],
             "class": CLASSES.get(c["playable_class"]["id"], "Unknown")}
        if on_team(m, cfg):
            m["specs"] = specs_of(api.get(f"/profile/wow/character/{m['slug']}/specializations"))
            raw.append(m)
    return raw


def main(config, out):
    cfg = json.load(open(config, encoding="utf8"))
    prev = json.load(open(out, encoding="utf8")) if os.path.exists(out) else {}
    new = build(fetch(cfg), cfg, prev, datetime.date.today().isoformat())
    with open(out, "w", encoding="utf8") as f: json.dump(new, f, ensure_ascii=False, indent=1)
    print("Raid team:", len(new["team"]), "| wanted:", len(new["wanted"]))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
