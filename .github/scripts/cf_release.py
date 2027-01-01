#!/usr/bin/env python3
"""Build the UglyUI zip and (unless --dry-run) upload it to CurseForge.

Reads the version from UglyUI/UglyUI.toc, checks every module .toc says the same, takes that
version's section of CHANGELOG.md as the changelog, zips every UglyUI / UglyUI_* folder (as they
are in the repo) and posts it to the CurseForge upload API.

Env: CF_API_TOKEN (needed to look up game versions and to upload), CF_PROJECT_ID.
--pack builds the separate Ugly Pets Pack instead: the UglyPets_Pack folder alone, its own .toc version and
CHANGELOG-pack.md, uploaded to the pack's CurseForge project.
--uggo builds Ugly Uggo AI (Uggo's own addon since Dec 2026) the same way: the UggoAI folder, UggoAI/UggoAI.toc and
CHANGELOG-uggo.md, uploaded to its own CurseForge project.
"""
import argparse, glob, json, os, re, sys, urllib.request, uuid, zipfile

API = "https://wow.curseforge.com/api"


def fail(msg):
    print("::error::" + msg)
    sys.exit(1)


def toc_version(path):
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"##\s*Version:\s*(\S+)", line.strip())
            if m:
                return m.group(1)
    return None


def changelog_for(version, path="CHANGELOG.md"):
    text = open(path, encoding="utf-8").read()
    m = re.search(r"^## " + re.escape(version) + r"\b[^\n]*\n(.*?)(?=^## |\Z)", text, re.S | re.M)
    if not m or not m.group(1).strip():
        fail(f"{path} has no section for {version}")
    return m.group(1).strip()


# separate addons: --pack / --uggo -> (folder, changelog, zip prefix)
EXTRAS = {"pack": ("UglyPets_Pack", "CHANGELOG-pack.md", "UglyPets_Pack"), "uggo": ("UggoAI", "CHANGELOG-uggo.md", "UglyUggoAI"),
          "announcer": ("UglyAnnouncer_Pack", "CHANGELOG-announcer.md", "UglyAnnouncer_Pack")}


def build_zip(version, pack=False):
    extra = EXTRAS.get(pack) if isinstance(pack, str) else (EXTRAS["pack"] if pack else None)
    folders = [extra[0]] if extra else sorted(d for d in glob.glob("UglyUI*") if os.path.isdir(d))
    if not os.path.isdir(folders[0]) or (not pack and "UglyUI" not in folders):
        fail(f"{folders[0]} folder missing")
    # every file a .toc lists must exist
    for toc in [t for d in folders for t in glob.glob(d + "/*.toc")]:
        d = os.path.dirname(toc)
        for line in open(toc, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                if not os.path.isfile(os.path.join(d, line.replace("\\", "/"))):
                    fail(f"{toc} lists {line}, which isn't in the repo")
    name = f"{extra[2]}-{version}.zip" if extra else f"UglyUI-{version}.zip"
    with zipfile.ZipFile(name, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for d in folders:
            for root, _, files in os.walk(d):
                for fn in sorted(files):
                    p = os.path.join(root, fn)
                    z.write(p, p.replace(os.sep, "/"))
    print(f"built {name}: {os.path.getsize(name):,} bytes, folders: {len(folders)}")
    return name


def api_get(path, token):
    req = urllib.request.Request(API + path, headers={"X-Api-Token": token, "User-Agent": "UglyUI-release"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


def game_version_ids(names, token):
    types = api_get("/game/version-types", token)
    versions = api_get("/game/versions", token)
    forever = [t["id"] for t in types if "forever" in (t.get("name", "") + t.get("slug", "")).lower()]
    print("version types matching 'forever':", [(t["id"], t["name"]) for t in types if t["id"] in forever])
    ids = []
    for want in names:
        hits = [v for v in versions if v.get("name") == want]
        if forever:
            hits = [v for v in hits if v.get("gameVersionTypeID") in forever] or hits
        if len(hits) != 1:
            fail(f"game version {want!r}: expected 1 match, got {[(v['id'], v.get('gameVersionTypeID')) for v in hits]}")
        print(f"game version {want} -> id {hits[0]['id']} (type {hits[0].get('gameVersionTypeID')})")
        ids.append(hits[0]["id"])
    return ids


def upload(project, token, zip_name, metadata):
    boundary = uuid.uuid4().hex
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n"
        f"Content-Type: application/json\r\n\r\n{json.dumps(metadata)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{zip_name}\"\r\n"
        f"Content-Type: application/zip\r\n\r\n"
    ).encode() + open(zip_name, "rb").read() + f"\r\n--{boundary}--\r\n".encode()
    req = urllib.request.Request(
        f"{API}/projects/{project}/upload-file", data=body, method="POST",
        headers={"X-Api-Token": token, "Content-Type": f"multipart/form-data; boundary={boundary}",
                 "User-Agent": "UglyUI-release"})
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            res = json.load(r)
    except urllib.error.HTTPError as e:
        fail(f"CurseForge upload failed: HTTP {e.code} {e.read().decode(errors='replace')[:500]}")
    print("CurseForge file id:", res.get("id"))
    return res


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--release-type", default="beta", choices=["release", "beta", "alpha"])
    ap.add_argument("--game-versions", default="1.60.1", help="comma-separated CurseForge game version names")
    ap.add_argument("--pack", action="store_true", help="build and upload the Ugly Pets Pack instead of UglyUI")
    ap.add_argument("--uggo", action="store_true", help="build and upload Ugly Uggo AI instead of UglyUI")
    ap.add_argument("--announcer", action="store_true", help="build and upload the Ugly Announcer Pack instead of UglyUI")
    a = ap.parse_args()
    kind = "announcer" if a.announcer else "uggo" if a.uggo else ("pack" if a.pack else None)

    if kind:
        folder, log, _ = EXTRAS[kind]
        version = toc_version(f"{folder}/{folder}.toc")
        if not version:
            fail(f"no ## Version in {folder}/{folder}.toc")
        changelog = changelog_for(version, log)
    else:
        version = toc_version("UglyUI/UglyUI.toc")
        if not version:
            fail("no ## Version in UglyUI/UglyUI.toc")
        odd = {t: toc_version(t) for t in glob.glob("UglyUI*/*.toc") if toc_version(t) != version}
        if odd:
            fail(f"these .toc files don't say {version}: {odd}")
        changelog = changelog_for(version)
    zip_name = build_zip(version, kind or False)

    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a") as f:
            f.write(f"version={version}\nzip={zip_name}\n")
    with open("release-notes.md", "w", encoding="utf-8") as f:
        f.write(changelog + "\n")

    token = os.environ.get("CF_API_TOKEN", "")
    if not token:
        if a.dry_run:
            print("no CF_API_TOKEN: skipping the game version lookup (dry run)")
            return
        fail("CF_API_TOKEN secret is not set")
    ids = game_version_ids([v.strip() for v in a.game_versions.split(",") if v.strip()], token)
    meta = {"changelog": changelog, "changelogType": "markdown", "displayName": zip_name,
            "gameVersions": ids, "releaseType": a.release_type}
    if a.dry_run:
        print("dry run: would upload with", json.dumps({k: v for k, v in meta.items() if k != "changelog"}))
        return
    project = os.environ.get("CF_PROJECT_ID") or ("" if kind else "1817357")
    if not project:
        fail(f"no CurseForge project id for {kind} (CF_PROJECT_ID)")
    upload(project, token, zip_name, meta)


if __name__ == "__main__":
    main()
