"""Builds the static DocNalar website (Indonesian at the root, English in /en/) into website/dist.

    python website/build.py

Uses only the standard library. website/data/release.json is optional: CI writes it from the GitHub API for a
published releases. Without it the site says that nothing is published and shows no download links.
"""
import html
import json
import re
import shutil
from pathlib import Path

SITE = Path(__file__).resolve().parent
SRC, OUT = SITE / "src", SITE / "dist"
REPO = "https://github.com/saminarizal/docnalar"
VERSION = re.search(r"^version: ([\d.]+)", (SITE.parent / "pubspec.yaml").read_text(encoding="utf-8"), re.M)[1]
PAGES = ["index", "features", "how-it-works", "docs", "privacy", "release-notes", "about", "downloads"]
FILES = {"DocNalar-Android.apk": "Android (APK)", "DocNalar-Setup-x64.exe": "Windows x64",
         "DocNalar-iOS-unsigned.ipa": "iPhone, iPad (IPA)"}
SIDELOAD = "DocNalar-iOS-unsigned.ipa"  # needs a computer, so it gets no button of its own
LANGS = {
    "id": {
        "nav": ["Beranda", "Fitur", "Cara kerja", "Panduan", "Privasi", "Catatan rilis", "Tentang", "Unduhan"],
        "skip": "Langsung ke isi", "notes": "Catatan rilis", "home": "DocNalar, beranda",
        "navlabel": "Navigasi utama", "cta": "Unduhan", "langlabel": "English version of this page",
        "langshort": "EN", "theme": "Tema: otomatis", "menu": "Buka menu",
        "source": "Kode sumber di GitHub", "issues": "Laporkan masalah", "privacy": "Kebijakan privasi",
        "maker": "Dibuat oleh Samin Arizal.", "fonts": "Font Archivo dan Public Sans memakai {a}lisensi OFL{b}.",
        "bar_wait": "Versi {v} sedang diuji dan belum terbit.", "bar_out": "Versi {v} sudah terbit.",
        "wait": "Versi {v} sudah lolos build dan tes otomatis, tetapi belum terbit untuk umum. "
                "Tautan unduhan muncul di sini setelah rilis pertama terbit.",
        "get": "Unduh untuk {p}", "see": "Lihat status unduhan",
        "unsigned": "Installer Windows belum ditandatangani, jadi SmartScreen dapat menampilkan peringatan.",
        "pending": " (belum terbit)", "ios": "Untuk iPhone dan iPad",
        "no_apk": "APK Android belum tersedia di rilis ini. Paketnya sedang disiapkan untuk rilis berikutnya.",
        "cols": ["Platform", "Versi", "Berkas", "Ukuran", "SHA-256"],
    },
    "en": {
        "nav": ["Home", "Features", "How it works", "Guide", "Privacy", "Release notes", "About", "Downloads"],
        "skip": "Skip to content", "notes": "Release notes", "home": "DocNalar, home",
        "navlabel": "Main navigation", "cta": "Downloads", "langlabel": "Versi bahasa Indonesia halaman ini",
        "langshort": "ID", "theme": "Theme: auto", "menu": "Open menu",
        "source": "Source code on GitHub", "issues": "Report a problem", "privacy": "Privacy policy",
        "maker": "Made by Samin Arizal.", "fonts": "Archivo and Public Sans are used under the {a}OFL licence{b}.",
        "bar_wait": "Version {v} is being tested and is not released yet.", "bar_out": "Version {v} is available.",
        "wait": "Version {v} passes its automated build and tests but is not publicly released yet. "
                "Download links appear here once the first release is published.",
        "get": "Download for {p}", "see": "See download status",
        "unsigned": "The Windows installer is not code-signed, so SmartScreen may show a warning.",
        "pending": " (not released yet)", "ios": "For iPhone and iPad",
        "no_apk": "This release has no Android APK. It is being prepared for the next release.",
        "cols": ["Platform", "Version", "File", "Size", "SHA-256"],
    },
}
esc = lambda s: html.escape(str(s), quote=True)  # noqa: E731


def load_release():
    path = SITE / "data" / "release.json"
    if not path.exists():
        return None
    releases = [r for r in json.loads(path.read_text(encoding="utf-8")) if not r.get("draft")]
    releases.sort(key=lambda r: number(r["tag_name"].removeprefix("v")), reverse=True)
    # Newest copy of every file: a platform that skips a version keeps its last tested one.
    files = []
    for name in FILES:
        for r in releases:
            found = [a for a in r["assets"] if a["name"] == name and str(a.get("digest", "")).startswith("sha256:")]
            if found:
                files.append(found[0] | {"version": r["tag_name"].removeprefix("v")})
                break
    if not files:
        return None
    return {"version": releases[0]["tag_name"].removeprefix("v"), "files": files}


def number(v):
    return [int(x) for x in v.split(".")]


def mb(n):
    return f"{n / 1_048_576:.0f} MB"


def hero(rel, t):
    if not rel:
        return (f'<div class="actions"><a class="btn" href="downloads.html">{t["see"]}</a></div>'
                f'<p class="small">{t["wait"].format(v=VERSION)}</p>')
    links = "".join(f'<a class="btn" href="{esc(f["browser_download_url"])}">'
                    f'{t["get"].format(p=FILES[f["name"]])}<small>{mb(f["size"])}</small></a>' for f in rel["files"] if f["name"] != SIDELOAD)
    return f'<div class="actions">{links}</div><p class="small">{t["unsigned"]} <a href="downloads.html#ios">{t["ios"]}</a></p>'


def table(rel, t):
    if not rel:
        return f'<div class="note"><p>{t["wait"].format(v=VERSION)}</p></div>'
    head = "".join(f"<th>{c}</th>" for c in t["cols"])
    rows = "".join(f'<tr><td>{FILES[f["name"]]}</td><td>{f["version"]}</td><td><a href="{esc(f["browser_download_url"])}">{esc(f["name"])}</a>'
                   f'</td><td>{mb(f["size"])}</td><td><code>{esc(f["digest"][7:])}</code></td></tr>' for f in rel["files"])
    note = "" if "DocNalar-Android.apk" in [f["name"] for f in rel["files"]] else f'<div class="note"><p>{t["no_apk"]}</p></div>'
    return f'{note}<div class="scroll"><table><thead><tr>{head}</tr></thead><tbody>{rows}</tbody></table></div>'


def main():
    rel = load_release()
    version = rel["version"] if rel else VERSION
    shutil.rmtree(OUT, ignore_errors=True)
    shutil.copytree(SRC / "assets", OUT / "assets")
    layout = (SRC / "layout.html").read_text(encoding="utf-8")
    demo = (SRC / "demo.svg").read_text(encoding="utf-8")
    written = []
    for lang, t in LANGS.items():
        base, folder = ("", OUT) if lang == "id" else ("../", OUT / "en")
        folder.mkdir(exist_ok=True)
        for page in PAGES:
            raw = (SRC / "pages" / lang / f"{page}.html").read_text(encoding="utf-8")
            first, body = raw.split("\n", 1)
            meta = json.loads(first.removeprefix("<!--").removesuffix("-->"))
            nav = "".join(
                f'<a href="{p}.html"{" class=nav-dl" if p == "downloads" else ""}'
                f'{" aria-current=page" if p == page else ""}>{label}</a>'
                for p, label in zip(PAGES, t["nav"]) if p != "index")
            values = {
                "content": body, "demo": demo, "hero_download": hero(rel, t), "downloads": table(rel, t),
                "bar": t["bar_out" if rel else "bar_wait"].format(v=version), "nav": nav, "lang": lang,
                "title": esc(meta["title"]), "description": esc(meta["description"]), "page": page,
                "alt_href": f"en/{page}.html" if lang == "id" else f"../{page}.html",
                "alt_lang": "en" if lang == "id" else "id",
                "fonts": t["fonts"].format(a=f'<a href="{base}assets/fonts/OFL-Archivo.txt">', b="</a>"),
                "repo": REPO, "version": version, "base": base,
                **{f"t:{k}": esc(v) for k, v in t.items() if isinstance(v, str)},
            }
            # {{pending:0.3.0}} marks versions newer than the published one.
            body = re.sub(r"\{\{pending:([\d.]+)\}\}",
                          lambda m: "" if rel and number(m[1]) <= number(version) else t["pending"], body)
            values["content"] = body
            out = layout
            for k, v in values.items():
                out = out.replace("{{" + k + "}}", v)
            if left := re.findall(r"\{\{[^}]+\}\}", out):
                raise SystemExit(f"{lang}/{page}: unfilled {left}")
            target = folder / f"{page}.html"
            target.write_text(out, encoding="utf-8")
            written.append(target)
    broken = [f"{f.relative_to(OUT)}: {h}" for f in written
              for h in re.findall(r'(?:href|src)="([^"#:]+)(?:#[^"]*)?"', f.read_text(encoding="utf-8"))
              if not (f.parent / h).resolve().exists()]
    if broken:
        raise SystemExit("broken links:\n" + "\n".join(broken))
    print(f"{len(written)} pages written, internal links checked, release: {version if rel else 'none'}")


if __name__ == "__main__":
    main()
