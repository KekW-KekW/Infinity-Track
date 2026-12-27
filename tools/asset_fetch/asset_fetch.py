#!/usr/bin/env python3
"""asset_fetch - pull free assets and sounds into a staging folder with a license manifest.

Standard library only. Never stores passwords. API keys / tokens come from environment
variables (or tools/asset_fetch/keys.json, which is git-ignored) and are never written
to the manifest.

Usage:
  python asset_fetch.py sources
  python asset_fetch.py search <source> <keywords...> [--type T] [--limit N] [--cc0-only]
  python asset_fetch.py get <source> <id> [--res 1k] [--format glb]
  python asset_fetch.py url <source> <url> --license CC0 [--title ".."] [--author ".."] [--page-url ".."]
  python asset_fetch.py manifest [--source S]

Staging root: env ASSET_ROOT, else D:\\Anti Project\\Asset Packs (Windows), else ./asset_staging.
Each source downloads to <root>/<source>/ ; <root>/manifest.json records license + URL.
Assets are only STAGED. Nothing is copied into the game project.
"""
import argparse, json, os, re, sys, time, zipfile
import urllib.request, urllib.parse, urllib.error

UA = "InfinityTrainAssetFetch/1.0 (personal game project)"
HERE = os.path.dirname(os.path.abspath(__file__))


def staging_root():
    r = os.environ.get("ASSET_ROOT")
    if r:
        return r
    win = r"D:\Anti Project\Asset Packs"
    if os.path.isdir(win) or os.name == "nt":
        return win
    if os.path.isdir("/mnt/d/Anti Project/Asset Packs"):
        return "/mnt/d/Anti Project/Asset Packs"
    return os.path.join(os.getcwd(), "asset_staging")


def key(name):
    v = os.environ.get(name)
    if v:
        return v
    p = os.path.join(HERE, "keys.json")
    if os.path.isfile(p):
        with open(p, encoding="utf-8") as f:
            return json.load(f).get(name)
    return None


def http(url, headers=None, data=None, timeout=60):
    h = {"User-Agent": UA}
    h.update(headers or {})
    req = urllib.request.Request(url, headers=h, data=data)
    return urllib.request.urlopen(req, timeout=timeout)


def get_json(url, headers=None):
    with http(url, headers) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def get_text(url, headers=None):
    with http(url, headers) as r:
        return r.read().decode("utf-8", "replace")


def safe(name):
    return re.sub(r"[^A-Za-z0-9._ -]", "_", name).strip() or "asset"


def download(url, dest, headers=None):
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with http(url, headers, timeout=300) as r, open(dest, "wb") as f:
        while True:
            b = r.read(1 << 16)
            if not b:
                break
            f.write(b)
    return dest


def record(source, entry):
    root = staging_root()
    os.makedirs(root, exist_ok=True)
    p = os.path.join(root, "manifest.json")
    data = []
    if os.path.isfile(p):
        with open(p, encoding="utf-8") as f:
            data = json.load(f)
    entry["source"] = source
    entry["fetched"] = time.strftime("%Y-%m-%d")
    data = [e for e in data if not (e.get("source") == source and e.get("id") == entry.get("id") and e.get("file") == entry.get("file"))]
    data.append(entry)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)


def unzip_if(path):
    if path.lower().endswith(".zip") and zipfile.is_zipfile(path):
        out = path[:-4]
        with zipfile.ZipFile(path) as z:
            z.extractall(out)
        return out
    return None


def is_cc0(lic):
    l = (lic or "").lower()
    return "cc0" in l or "public domain" in l or "zero" in l


# ---------------------------------------------------------------- Poly Haven (no key, all CC0)
def ph_search(q, a):
    t = {"hdri": "hdris", "texture": "textures", "model": "models"}.get(a.type, "all")
    d = get_json("https://api.polyhaven.com/assets?t=" + t)
    ql = q.lower().split()
    out = []
    for aid, v in d.items():
        hay = (aid + " " + v.get("name", "") + " " + " ".join(v.get("tags", []) + v.get("categories", []))).lower()
        if all(w in hay for w in ql):
            out.append({"id": aid, "title": v.get("name"), "license": "CC0",
                        "url": "https://polyhaven.com/a/" + aid, "kind": v.get("type")})
    return out


def ph_get(aid, a):
    files = get_json("https://api.polyhaven.com/files/" + urllib.parse.quote(aid))
    info = get_json("https://api.polyhaven.com/info/" + urllib.parse.quote(aid))
    res = a.res or "1k"
    got = []
    dest_dir = os.path.join(staging_root(), "polyhaven", safe(aid))
    urls = []
    if "hdri" in files:
        r = files["hdri"].get(res) or next(iter(files["hdri"].values()))
        f = r.get("hdr") or next(iter(r.values()))
        urls.append(f["url"])
    elif "gltf" in files:  # model
        r = files["gltf"].get(res) or next(iter(files["gltf"].values()))
        g = r["gltf"]
        urls.append(g["url"])
        for rel, inc in g.get("include", {}).items():
            urls.append((inc["url"], rel))
    else:  # texture: diffuse, normal, rough, ao, displacement as jpg
        for m in ("Diffuse", "nor_gl", "Rough", "AO", "Displacement", "arm"):
            if m in files:
                r = files[m].get(res) or next(iter(files[m].values()))
                f = r.get("jpg") or r.get("png") or next(iter(r.values()))
                urls.append(f["url"])
    for u in urls:
        rel = None
        if isinstance(u, tuple):
            u, rel = u
        path = os.path.join(dest_dir, rel) if rel else os.path.join(dest_dir, os.path.basename(urllib.parse.urlparse(u).path))
        download(u, path)
        got.append(path)
        record("polyhaven", {"id": aid, "title": info.get("name"), "license": "CC0", "author": ", ".join(info.get("authors", {}).keys()),
                             "page": "https://polyhaven.com/a/" + aid, "file": path})
    return got


# ---------------------------------------------------------------- ambientCG (no key, all CC0)
def acg_search(q, a):
    qs = {"q": q, "limit": a.limit, "include": "downloadData,tagData"}
    if a.type:
        qs["type"] = {"texture": "Material", "hdri": "HDRI", "model": "3DModel"}.get(a.type, a.type)
    d = get_json("https://ambientcg.com/api/v2/full_json?" + urllib.parse.urlencode(qs))
    return [{"id": x["assetId"], "title": x["displayName"], "license": "CC0",
             "url": "https://ambientcg.com/view?id=" + x["assetId"], "kind": x.get("dataType")} for x in d.get("foundAssets", [])]


def acg_get(aid, a):
    d = get_json("https://ambientcg.com/api/v2/full_json?" + urllib.parse.urlencode({"id": aid, "include": "downloadData"}))
    asset = d["foundAssets"][0]
    res = (a.res or "1K").upper()
    dls = asset["downloadFolders"]["default"]["downloadFiletypeCategories"]
    cat = next(iter(dls.values()))
    cands = cat["downloads"]
    pick = next((c for c in cands if res in c["attribute"].upper() and "JPG" in c["attribute"].upper()), None) \
        or next((c for c in cands if res in c["attribute"].upper()), cands[0])
    path = os.path.join(staging_root(), "ambientcg", safe(aid), pick["fileName"])
    download(pick["downloadLink"], path)
    unzip_if(path)
    record("ambientcg", {"id": aid, "title": asset["displayName"], "license": "CC0", "author": "ambientCG",
                         "page": "https://ambientcg.com/view?id=" + aid, "file": path})
    return [path]


# ---------------------------------------------------------------- Sketchfab (search free; download needs API token)
def sf_search(q, a):
    qs = {"type": "models", "q": q, "downloadable": "true", "count": a.limit}
    if a.cc0_only:
        qs["license"] = "cc0"
    d = get_json("https://api.sketchfab.com/v3/search?" + urllib.parse.urlencode(qs))
    out = []
    for m in d.get("results", []):
        lic = (m.get("license") or {}).get("label") or (m.get("license") or {}).get("slug", "?")
        out.append({"id": m["uid"], "title": m["name"], "license": lic, "url": m["viewerUrl"],
                    "author": m["user"]["displayName"]})
    return out


def sf_get(uid, a):
    tok = key("SKETCHFAB_TOKEN")
    if not tok:
        sys.exit("Sketchfab download needs your personal API token (sketchfab.com > Settings > Password & API). "
                 "Set env SKETCHFAB_TOKEN or put it in tools/asset_fetch/keys.json. Searching works without it.")
    m = get_json("https://api.sketchfab.com/v3/models/" + uid, {"Authorization": "Token " + tok})
    lic = (m.get("license") or {}).get("label", "?")
    d = get_json("https://api.sketchfab.com/v3/models/%s/download" % uid, {"Authorization": "Token " + tok})
    f = d.get("glb") or d.get("gltf")
    path = os.path.join(staging_root(), "sketchfab", safe(m["name"]) + "_" + uid[:8] + ".zip")
    download(f["url"], path)
    unzip_if(path)
    record("sketchfab", {"id": uid, "title": m["name"], "license": lic, "author": m["user"]["displayName"],
                         "page": m["viewerUrl"], "file": path, "attribution_required": not is_cc0(lic)})
    return [path]


# ---------------------------------------------------------------- freesound (needs free API key; previews only)
def fs_search(q, a):
    k = key("FREESOUND_API_KEY")
    if not k:
        sys.exit("freesound needs a free API key: freesound.org > sign in > https://freesound.org/apiv2/apply . "
                 "Set env FREESOUND_API_KEY or keys.json.")
    flt = 'license:"Creative Commons 0"'  # always CC0
    qs = {"query": q, "filter": flt, "page_size": a.limit, "token": k,
          "fields": "id,name,license,url,username,duration,previews"}
    d = get_json("https://freesound.org/apiv2/search/text/?" + urllib.parse.urlencode(qs))
    return [{"id": str(x["id"]), "title": x["name"], "license": x["license"], "url": x["url"],
             "author": x["username"], "kind": "%.1fs" % x["duration"]} for x in d.get("results", [])]


def fs_get(sid, a):
    k = key("FREESOUND_API_KEY")
    if not k:
        sys.exit("Set FREESOUND_API_KEY first.")
    x = get_json("https://freesound.org/apiv2/sounds/%s/?token=%s" % (sid, k))
    if "Creative Commons 0" not in x["license"] and "publicdomain/zero" not in x["license"]:
        print("WARNING: not CC0 (%s) - recorded with attribution_required" % x["license"])
    u = x["previews"]["preview-hq-mp3"]  # original files need OAuth; HQ preview is a 128 kbps mp3
    path = os.path.join(staging_root(), "freesound", safe(x["name"]) + "_" + sid + ".mp3")
    download(u, path)
    record("freesound", {"id": sid, "title": x["name"], "license": x["license"], "author": x["username"],
                         "page": x["url"], "file": path, "attribution_required": "zero" not in x["license"]})
    return [path]


# ---------------------------------------------------------------- Kenney (scrape; all CC0)
def kn_search(q, a):
    html = get_text("https://kenney.nl/assets?" + urllib.parse.urlencode({"q": q}))
    seen, out = set(), []
    for m in re.finditer(r'href="(/assets/([a-z0-9-]+))"', html):
        if m.group(2) not in seen:
            seen.add(m.group(2))
            out.append({"id": m.group(2), "title": m.group(2).replace("-", " "), "license": "CC0",
                        "url": "https://kenney.nl" + m.group(1)})
    if not out:
        print("No results scraped (kenney.nl renders lists with JS). Browse https://kenney.nl/assets, then `get kenney <slug>` from the page URL.")
    return out[: a.limit]


def kn_get(slug, a):
    html = get_text("https://kenney.nl/assets/" + slug)
    m = re.search(r'href="([^"]+\.zip)"', html)
    if not m:
        sys.exit("No direct .zip link found on the Kenney page (site layout may have changed). "
                 "Open https://kenney.nl/assets/%s, copy the Download link, then use: url kenney <zip-url> --license CC0" % slug)
    return generic_url("kenney", urllib.parse.urljoin("https://kenney.nl/", m.group(1)), "CC0", slug, "Kenney", "https://kenney.nl/assets/" + slug)


# ---------------------------------------------------------------- OpenGameArt (scrape; filter by license)
OGA_LICENSE_TID = {"cc0": 4, "cc-by": 2, "cc-by-sa": 3}


def oga_search(q, a):
    qs = "keys=%s&field_art_licenses_tid[]=4" % urllib.parse.quote(q)  # 4 = CC0
    if not a.cc0_only:
        qs += "&field_art_licenses_tid[]=2"  # CC-BY
    html = get_text("https://opengameart.org/art-search-advanced?" + qs)
    seen, out = set(), []
    for m in re.finditer(r'href="(/content/([a-z0-9-]+))"', html):
        if m.group(2) not in seen:
            seen.add(m.group(2))
            out.append({"id": m.group(2), "title": m.group(2).replace("-", " "), "license": "see page (CC0 or CC-BY filter)",
                        "url": "https://opengameart.org" + m.group(1)})
    return out[: a.limit]


def oga_get(slug, a):
    page = "https://opengameart.org/content/" + slug
    html = get_text(page)
    lic = "unknown"
    for name in ("CC0", "CC-BY 4.0", "CC-BY 3.0", "CC-BY-SA 4.0", "CC-BY-SA 3.0", "GPL"):
        if name in html:
            lic = name
            break
    files = re.findall(r'href="(https://opengameart\.org/sites/default/files/[^"]+)"', html)
    if not files:
        sys.exit("No file links found on " + page)
    got = []
    for f in dict.fromkeys(files):
        got += generic_url("opengameart", f, lic, slug, "see page", page)
    return got


# ---------------------------------------------------------------- generic URL (Quaternius, Sonniss, Pixabay, incompetech, anything)
def generic_url(source, url, lic, title=None, author=None, page=None):
    name = safe(os.path.basename(urllib.parse.unquote(urllib.parse.urlparse(url).path)) or (title or "download"))
    path = os.path.join(staging_root(), source, name)
    download(url, path)
    unzip_if(path)
    record(source, {"id": title or name, "title": title or name, "license": lic, "author": author or "",
                    "page": page or url, "file": path, "download_url": url,
                    "attribution_required": not is_cc0(lic)})
    print("saved", path)
    return [path]


SOURCES = {
    "polyhaven": dict(search=ph_search, get=ph_get, key=None, note="HDRIs/textures/models, API, all CC0"),
    "ambientcg": dict(search=acg_search, get=acg_get, key=None, note="PBR textures/HDRIs/models, API, all CC0"),
    "sketchfab": dict(search=sf_search, get=sf_get, key="SKETCHFAB_TOKEN (download only)", note="search free; download needs your API token; check license per model"),
    "freesound": dict(search=fs_search, get=fs_get, key="FREESOUND_API_KEY", note="CC0-filtered sounds; HQ mp3 previews (originals need OAuth)"),
    "kenney": dict(search=kn_search, get=kn_get, key=None, note="scraped, all CC0 (best effort)"),
    "opengameart": dict(search=oga_search, get=oga_get, key=None, note="scraped; license read from page (CC0 preferred)"),
    "quaternius": dict(search=None, get=None, key=None, note="CC0 packs; use `url quaternius <link> --license CC0` (packs sit behind itch/Drive links)"),
    "sonniss": dict(search=None, get=None, key=None, note="GDC bundles (royalty free, not CC0); torrent/zip links via `url sonniss ...`"),
    "pixabay": dict(search=None, get=None, key=None, note="Pixabay license (free, no attribution); music has no public API; `url pixabay ...`"),
    "incompetech": dict(search=None, get=None, key=None, note="Kevin MacLeod, CC-BY 4.0 (attribution required) unless licensed; `url incompetech ... --license CC-BY-4.0`"),
}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("sources")
    s = sub.add_parser("search"); s.add_argument("source"); s.add_argument("query", nargs="+")
    for x in (s,):
        x.add_argument("--type"); x.add_argument("--limit", type=int, default=20); x.add_argument("--cc0-only", action="store_true")
    g = sub.add_parser("get"); g.add_argument("source"); g.add_argument("id"); g.add_argument("--res"); g.add_argument("--format")
    u = sub.add_parser("url"); u.add_argument("source"); u.add_argument("link"); u.add_argument("--license", required=True)
    u.add_argument("--title"); u.add_argument("--author"); u.add_argument("--page-url")
    m = sub.add_parser("manifest"); m.add_argument("--source")
    a = p.parse_args()

    if a.cmd == "sources":
        print("staging root:", staging_root())
        for n, v in SOURCES.items():
            print("%-12s key: %-34s %s" % (n, v["key"] or "none", v["note"]))
        return
    if a.cmd == "manifest":
        fp = os.path.join(staging_root(), "manifest.json")
        data = json.load(open(fp, encoding="utf-8")) if os.path.isfile(fp) else []
        for e in data:
            if not a.source or e["source"] == a.source:
                print("%-11s %-10s %-24s %s" % (e["source"], e.get("license", "?")[:10], e.get("title", "")[:24], e.get("file")))
        return
    if a.source not in SOURCES:
        sys.exit("unknown source; run: sources")
    src = SOURCES[a.source]
    if a.cmd == "url":
        generic_url(a.source, a.link, a.license, a.title, a.author, a.page_url)
        return
    fn = src.get(a.cmd)
    if not fn:
        sys.exit("%s has no %s; use `url` with a download link (see `sources`)" % (a.source, a.cmd))
    try:
        if a.cmd == "search":
            for r in fn(" ".join(a.query), a):
                print("%-28s %-12s %s  %s" % (r["id"][:28], str(r["license"])[:12], r["title"], r["url"]))
        else:
            for f in fn(a.id, a):
                print("saved", f)
    except urllib.error.HTTPError as e:
        sys.exit("HTTP %s from %s (sign-in, key or site change?)" % (e.code, e.url))


if __name__ == "__main__":
    main()
