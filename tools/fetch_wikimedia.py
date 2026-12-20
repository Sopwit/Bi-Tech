"""Acquire allowlisted general-knowledge candidates for offline editorial review."""

import argparse
from collections import defaultdict
import csv
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import unicodedata
from urllib.parse import urlencode
from urllib.request import Request, urlopen

TOOLS = Path(__file__).resolve().parent
PROJECTS = {
    "wikipedia": ("tr.wikipedia.org", "Türkçe Vikipedi"),
    "wikibooks": ("tr.wikibooks.org", "Türkçe Vikikitap"),
}


def clean_extract(text):
    text = unicodedata.normalize("NFC", text)
    text = re.sub(r"\[\d+\]", "", text)
    text = re.sub(r"\n{3,}", "\n\n", text).strip()
    if text.endswith(("…", "...")):
        complete = list(re.finditer(r"[.!?](?=\s+[A-ZÇĞİÖŞÜ]|$)", text.rstrip(".…")))
        if complete:
            text = text[:complete[-1].end()].strip()
        else:
            return ""
    return text


def fetch_topics(topics, exchars=2400):
    grouped = defaultdict(list)
    for category, title, *project in topics:
        grouped[project[0] if project else "wikipedia"].append((category, title))

    for project, requests in grouped.items():
        host, publisher = PROJECTS[project]
        for offset in range(0, len(requests), 10):
            batch = requests[offset:offset + 10]
            params = urlencode({
                "action": "query", "format": "json", "formatversion": 2, "redirects": 1,
                "prop": "extracts|revisions|pageprops|info", "exintro": 1, "explaintext": 1,
                "exchars": exchars, "exlimit": "max", "rvprop": "ids|timestamp", "inprop": "url",
                "titles": "|".join(title for _, title in batch), "maxlag": 5,
            })
            request = Request(f"https://{host}/w/api.php?{params}", headers={
                "User-Agent": "Sopwit-BiTech/0.1 (https://github.com/Sopwit/Bi-Tech)",
            })
            with urlopen(request, timeout=30) as response:
                payload = json.load(response)
            if "error" in payload:
                raise RuntimeError(payload["error"])
            query = payload["query"]
            aliases = {item["from"]: item["to"] for key in ("normalized", "redirects")
                       for item in query.get(key, [])}
            pages = {item["title"]: item for item in query["pages"]}
            for category, title in batch:
                canonical = title
                visited = set()
                while canonical in aliases and canonical not in visited:
                    visited.add(canonical)
                    canonical = aliases[canonical]
                page = pages.get(canonical, {})
                revisions = page.get("revisions", [])
                text = clean_extract(page.get("extract", ""))
                if (page.get("ns") != 0 or "disambiguation" in page.get("pageprops", {})
                        or not revisions or not text or not page.get("fullurl")):
                    print(f"Skipped: {title}")
                    continue
                revision = revisions[0]
                page_id = page["pageid"]
                yield {
                    "category": category, "title": canonical, "body": text,
                    "publisher": publisher, "source_url": page["fullurl"],
                    "revision_url": f"https://{host}/w/index.php?oldid={revision['revid']}",
                    "history_url": f"https://{host}/w/index.php?curid={page_id}&action=history",
                    "revision": str(revision["revid"]), "updated_at": revision["timestamp"],
                    "retrieved_at": datetime.now(timezone.utc).date().isoformat(),
                    "license": "CC BY-SA 4.0", "license_url": "https://creativecommons.org/licenses/by-sa/4.0/",
                    "authors": f"{publisher} katkıcıları", "language": "tr",
                    "risk": "general", "review_status": "pending",
                    "changes": "Giriş metni kısaltıldı; biçimlendirme ve numaralı atıf işaretleri sadeleştirildi.",
                }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="New candidate JSON snapshot")
    arguments = parser.parse_args()
    with (TOOLS / "wiki-topics.tsv").open(encoding="utf-8", newline="") as topics_file:
        candidates = list(fetch_topics(csv.reader(topics_file, delimiter="\t")))
    with arguments.output.open("x", encoding="utf-8") as output:
        json.dump(candidates, output, ensure_ascii=False, indent=2)
        output.write("\n")
    print(f"Downloaded {len(candidates)} editorial candidates.")


if __name__ == "__main__":
    main()
