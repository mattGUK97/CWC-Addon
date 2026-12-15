"""Upload a CWC release to CurseForge, or check the setup without uploading.

Usage:
  python3 curseforge.py check            list CurseForge's WoW: Forever game versions; uploads nothing
  python3 curseforge.py upload v<version>  package CWC and upload it as a release

Needs the CF_API_KEY secret (a CurseForge author API token).
Optional: CF_GAME_VERSION_ID (repository variable) to pin the game version.
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
import zipfile

API = "https://wow.curseforge.com/api"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TOC = os.path.join(ROOT, "CWC", "CWC.toc")
NOTES = os.path.join(ROOT, "CWC", "Core", "Notes.lua")
LEAVE_OUT = {"CWC/CWC-16001.toc"}


def notice(msg):
    print("::notice::" + msg.replace("\n", " "))


def fail(msg):
    print("::error::" + msg.replace("\n", " "))
    sys.exit(1)


def token():
    t = os.environ.get("CF_API_KEY", "").strip()
    if not t:
        fail("The CF_API_KEY secret is missing. Add it under Settings > Secrets and variables > Actions.")
    return t


def get(path):
    req = urllib.request.Request(API + path, headers={"X-Api-Token": token(), "User-Agent": "CWC-release"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace").replace(token(), "[token]")
        fail(f"CurseForge answered {e.code} for {path}: {body[:300]}")


def toc_field(name):
    with open(TOC, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"##\s*" + re.escape(name) + r":\s*(.+)", line)
            if m:
                return m.group(1).strip()
    return None


def forever_versions():
    types = get("/game/version-types")
    ft = [t for t in types if "forever" in (t.get("name", "") + " " + t.get("slug", "")).lower()]
    if not ft:
        fail("No WoW: Forever version type found on CurseForge. Types: " +
             ", ".join(f"{t.get('id')}={t.get('name')}" for t in types))
    ids = {t["id"] for t in ft}
    versions = [v for v in get("/game/versions") if v.get("gameVersionTypeID") in ids]
    return ft, versions


def pick_version(versions):
    pinned = os.environ.get("CF_GAME_VERSION_ID", "").strip()
    if pinned:
        return int(pinned), "pinned by CF_GAME_VERSION_ID"
    if not versions:
        fail("CurseForge lists no WoW: Forever game versions.")
    interface = toc_field("Interface") or ""
    for v in versions:
        parts = [int(x) for x in re.findall(r"\d+", v.get("name", ""))[:3]]
        parts += [0] * (3 - len(parts))
        if interface and parts[0] * 10000 + parts[1] * 100 + parts[2] == int(interface):
            return v["id"], f"matches Interface {interface}"
    newest = max(versions, key=lambda v: v["id"])
    return newest["id"], f"newest WoW: Forever version ({newest.get('name')})"


def lua_str(s):
    return s.replace('\\"', '"').replace("\\\\", "\\")


def changelog(version):
    """Turn this version's block in Core/Notes.lua into markdown."""
    with open(NOTES, encoding="utf-8") as f:
        src = f.read()
    start = src.find(f'version = "{version}"')
    if start < 0:
        return f"CWC {version}"
    nxt = src.find('version = "', start + 1)
    block = src[start:nxt if nxt > 0 else len(src)]
    out, in_sub = [], False
    for line in block.splitlines():
        s = line.strip()
        m = re.match(r'intro\s*=\s*"(.*)",?$', s)
        if m:
            out.append(lua_str(m.group(1)))
            continue
        m = re.match(r'title\s*=\s*"(.*)",?$', s)
        if m:
            out += ["", "### " + lua_str(m.group(1))]
            continue
        m = re.match(r'\{\s*text\s*=\s*"(.*?)",\s*sub\s*=\s*\{', s)
        if m:
            out.append("- " + lua_str(m.group(1)))
            in_sub = True
            continue
        if in_sub and s.startswith("}"):
            in_sub = False
            continue
        m = re.match(r'^"(.*)",?$', s)
        if m:
            out.append(("  - " if in_sub else "- ") + lua_str(m.group(1)))
    return "\n".join(out).strip()


def package(version):
    path = os.path.join(ROOT, f"CWC-{version}.zip")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, files in os.walk(os.path.join(ROOT, "CWC")):
            for name in sorted(files):
                full = os.path.join(d, name)
                arc = os.path.relpath(full, ROOT).replace(os.sep, "/")
                if arc not in LEAVE_OUT:
                    z.write(full, arc)
    return path


def upload(path, metadata):
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n"
        f"Content-Type: application/json\r\n\r\n{json.dumps(metadata)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{os.path.basename(path)}\"\r\n"
        f"Content-Type: application/zip\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    project = toc_field("X-Curse-Project-ID")
    req = urllib.request.Request(
        f"{API}/projects/{project}/upload-file", data=body, method="POST",
        headers={"X-Api-Token": token(), "User-Agent": "CWC-release",
                 "Content-Type": f"multipart/form-data; boundary={boundary}"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace").replace(token(), "[token]")
        fail(f"Upload refused ({e.code}): {body[:500]}")


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "check"
    version = toc_field("Version")
    types, versions = forever_versions()
    notice("WoW: Forever version types: " + ", ".join(f"{t['id']} {t.get('name')}" for t in types))
    notice("WoW: Forever game versions: " + ", ".join(f"{v['id']} {v.get('name')}" for v in versions))
    gv, why = pick_version(versions)
    notice(f"Would use game version {gv} ({why}) for CWC {version}, project {toc_field('X-Curse-Project-ID')}")

    if mode == "check":
        print(changelog(version))
        notice("Check finished. Nothing was uploaded.")
        return

    tag = sys.argv[2] if len(sys.argv) > 2 else ""
    if tag.lstrip("v") != version:
        fail(f"Tag {tag} doesn't match ## Version: {version} in CWC.toc.")
    path = package(version)
    result = upload(path, {
        "changelog": changelog(version),
        "changelogType": "markdown",
        "displayName": f"CWC {version}",
        "gameVersions": [gv],
        "releaseType": "release",
    })
    notice(f"Uploaded CWC {version} to CurseForge as file {result.get('id')}.")


if __name__ == "__main__":
    main()
