"""Enrich BiTech/LibraryImages/manifest.json with Wikimedia Commons attribution metadata.

Queries the Turkish Wikipedia pageimages API and Wikimedia Commons imageinfo
extmetadata API to populate author, file_page_url, license, and license_url
for each unique Wikipedia article referenced in the manifest.
"""

from html import unescape
import json
from pathlib import Path
import re
import time
from urllib.parse import quote, unquote, urlparse
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "BiTech" / "LibraryImages" / "manifest.json"
USER_AGENT = "Bi-Tech-ImageAttribution/1.0 (https://github.com/Sopwit/Bi-Tech)"
TAG_RE = re.compile(r"<[^>]+>")


def strip_html(value: str) -> str:
    text = unescape(TAG_RE.sub("", value or ""))
    return " ".join(text.split())[:180]


def api_get(url: str) -> dict:
    req = Request(url, headers={"User-Agent": USER_AGENT})
    with urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def wiki_title_from_url(url: str) -> str | None:
    parsed = urlparse(url)
    if parsed.netloc != "tr.wikipedia.org" or not parsed.path.startswith("/wiki/"):
        return None
    return unquote(parsed.path[len("/wiki/"):])


def fetch_page_images(titles: list[str]) -> dict[str, str]:
    mapping: dict[str, str] = {}
    for i in range(0, len(titles), 40):
        batch = "|".join(titles[i:i + 40])
        url = (
            "https://tr.wikipedia.org/w/api.php?action=query&format=json&formatversion=2"
            "&redirects=1&prop=pageimages&piprop=name&titles=" + quote(batch)
        )
        data = api_get(url)
        query = data.get("query", {})
        redirects = {r["from"]: r["to"] for r in query.get("redirects", [])}
        normalizations = {n["from"]: n["to"] for n in query.get("normalized", [])}
        pages = {}
        for page in query.get("pages", []):
            img_name = page.get("pageimage")
            if img_name:
                pages[page.get("title", "")] = img_name
        for title in titles[i:i + 40]:
            resolved = normalizations.get(title, title)
            resolved = redirects.get(resolved, resolved)
            if resolved in pages:
                mapping[title] = pages[resolved]
        time.sleep(0.15)
    return mapping


def fetch_commons_metadata(file_names: list[str]) -> dict[str, dict]:
    result: dict[str, dict] = {}
    for i in range(0, len(file_names), 40):
        prefixed = ["File:" + name for name in file_names[i:i + 40]]
        url = (
            "https://commons.wikimedia.org/w/api.php?action=query&format=json&formatversion=2"
            "&prop=imageinfo&iiprop=url|extmetadata|user&titles=" + quote("|".join(prefixed))
        )
        data = api_get(url)
        for page in data.get("query", {}).get("pages", []):
            infos = page.get("imageinfo") or []
            if not infos:
                continue
            info = infos[0]
            ext = info.get("extmetadata") or {}
            title = page.get("title", "")
            raw_name = title[len("File:"):] if title.startswith("File:") else title
            license_name = strip_html((ext.get("LicenseShortName") or {}).get("value", ""))
            artist = strip_html((ext.get("Artist") or {}).get("value", ""))
            attribution = strip_html((ext.get("Attribution") or {}).get("value", ""))
            credit = strip_html((ext.get("Credit") or {}).get("value", ""))
            uploader = strip_html(info.get("user") or "")
            author = artist or attribution
            if not author:
                if "wellcome" in credit.lower():
                    author = "Wellcome Collection"
                elif "united states marine corps" in credit.lower():
                    author = "United States Marine Corps"
                elif "nasa" in credit.lower():
                    author = "NASA"
                elif "cdc.gov" in credit.lower():
                    author = "CDC"
                elif "ben-zin" in credit.lower():
                    author = "Ben-Zin (German Wikipedia)"
                elif uploader and "bot" not in uploader.lower() and not uploader.startswith("Renamed user"):
                    author = uploader
                else:
                    author = "Wikimedia Commons"
            license_url = (ext.get("LicenseUrl") or {}).get("value", "").strip()
            file_page_url = (info.get("descriptionurl") or "").strip()
            if file_page_url or license_name:
                result[raw_name.replace(" ", "_")] = {
                    "author": author or None,
                    "file_page_url": file_page_url or None,
                    "license": license_name or None,
                    "license_url": license_url or None,
                }
        time.sleep(0.15)
    return result


def main() -> None:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    source_titles = sorted({
        t for entry in manifest.values()
        if (t := wiki_title_from_url(entry.get("source", "")))
    })
    print(f"Found {len(source_titles)} unique Wikipedia source titles.")
    page_images = fetch_page_images(source_titles)
    print(f"Resolved {len(page_images)} page images from tr.wikipedia.org.")
    unique_files = sorted(set(page_images.values()))
    commons_meta = fetch_commons_metadata(unique_files)
    print(f"Fetched metadata for {len(commons_meta)} files from commons.wikimedia.org.")

    updated = 0
    for title, entry in manifest.items():
        wiki_title = wiki_title_from_url(entry.get("source", ""))
        if not wiki_title:
            continue
        img_name = page_images.get(wiki_title)
        if not img_name:
            continue
        meta = commons_meta.get(img_name.replace(" ", "_"))
        if not meta:
            continue
        if meta.get("license"):
            entry["license"] = meta["license"]
        if meta.get("author"):
            entry["author"] = meta["author"]
        if meta.get("file_page_url"):
            entry["file_page_url"] = meta["file_page_url"]
        if meta.get("license_url"):
            entry["license_url"] = meta["license_url"]
        updated += 1

    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Updated {updated}/{len(manifest)} manifest entries with Commons metadata.")


if __name__ == "__main__":
    main()
