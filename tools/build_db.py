"""Build the offline Turkish collection from checked-in, referenced summaries."""

from contextlib import closing
import csv
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
BOOKS = {
    "physics": ("OpenStax, College Physics 2e", "college-physics-2e", "2e", "Temel fizik", "Paul Peter Urone, Roger Hinrichs"),
    "biology": ("OpenStax, Biology 2e", "biology-2e", "2e", "Temel biyoloji", "Mary Ann Clark, Matthew Douglas, Jung Choi"),
}


# Main categories remain visible even before reviewed content is available.
MAIN_CATEGORIES = (
    ("first-aid", "İlk yardım"),
    ("disasters", "Doğal afetler"),
    ("survival", "Hayatta kalma"),
    ("safety", "Genel güvenlik"),
    ("preparedness", "Afet hazırlığı"),
    ("communication", "İletişim"),
    ("hygiene", "Hijyen ve sanitasyon"),
    ("technical", "Temel teknik bilgiler"),
    ("stories", "Hikâyeler ve okuma"),
)
TOPICS = (
    ("physics-motion", "Hareket ve kuvvet", "technical", "physics", range(2, 7)),
    ("physics-energy", "Enerji ve dönme", "technical", "physics", range(7, 11)),
    ("physics-fluids", "Akışkanlar ve ısı", "technical", "physics", range(11, 16)),
    ("physics-waves", "Dalgalar, ses ve optik", "technical", "physics", (16, 17, 25, 27)),
    ("physics-electricity", "Elektrik ve manyetizma", "technical", "physics", range(18, 24)),
    ("biology-cell", "Hücre ve fotosentez", "technical", "biology", (5, 8)),
    ("biology-ecology", "Ekoloji ve döngüler", "hygiene", "biology", (46,)),
    ("earth-processes", "Yer bilimleri", "disasters", "", ()),
    ("weather", "Hava ve iklim", "disasters", "", ()),
    ("navigation", "Harita ve yön bulma", "survival", "", ()),
    ("shelter-gear", "Barınma ve ekipman", "survival", "", ()),
    ("radio", "Radyo ve haberleşme", "communication", "", ()),
    ("water-environment", "Su ve çevre", "hygiene", "", ()),
)
CATEGORY_BY_CHAPTER = {
    (book, chapter): category
    for category, _, _, book, chapters in TOPICS
    for chapter in chapters
}


def turkish_lower(text: str) -> str:
    return text.translate(str.maketrans({"I": "ı", "İ": "i"})).lower()


CHUNK_WORDS = 160
GUIDE_HEADINGS = (
    "Ne işe yarar?",
    "Hangi durumlarda kullanılır?",
    "Nasıl uygulanır?",
    "Süre ve takip",
    "Sınırlar ve yardım",
)
EDITORIAL_SECTIONS = ("Bi-Tech örneği", "Bi-Tech uygulama notu")
HEADING = re.compile(r"^#{1,6}[ \t]+(.+?)\s*$")
SENTENCE_BREAK = re.compile(r"(?<=[.!?])\s+(?=[A-ZÇĞİÖŞÜ0-9])")
ABBREVIATION = re.compile(r"\b(?:Dr|Prof|ör|örn|vb|vs|yakl|[A-ZÇĞİÖŞÜ])\.$", re.IGNORECASE)


def source_sections(title: str, body: str):
    heading = title
    lines = []
    for line in body.splitlines():
        match = HEADING.fullmatch(line)
        if match:
            if any(item.strip() for item in lines):
                yield heading, "\n".join(lines).strip()
            heading, lines = match[1], []
        else:
            lines.append(line)
    if any(item.strip() for item in lines):
        yield heading, "\n".join(lines).strip()


def complete_units(paragraph: str):
    start = 0
    for boundary in SENTENCE_BREAK.finditer(paragraph):
        unit = paragraph[start:boundary.start()]
        if not ABBREVIATION.search(unit):
            yield unit.strip()
            start = boundary.end()
    if remaining := paragraph[start:].strip():
        yield remaining


def split_passages(text: str):
    """Pack whole paragraphs first, splitting an oversized paragraph at sentences."""
    pending = []
    word_count = 0
    for paragraph in re.split(r"\n\s*\n", text):
        paragraph = paragraph.strip()
        if not paragraph:
            continue
        units = [paragraph] if len(paragraph.split()) <= CHUNK_WORDS else complete_units(paragraph)
        for unit in units:
            unit_words = len(unit.split())
            if pending and word_count + unit_words > CHUNK_WORDS:
                yield "\n\n".join(pending)
                pending, word_count = [], 0
            pending.append(unit)
            word_count += unit_words
    if pending:
        yield "\n\n".join(pending)


def chapter_url(book: str, slug: str, chapter: str) -> str:
    suffix = "section-summary" if book == "physics" else "chapter-summary"
    return f"https://openstax.org/books/{slug}/pages/{chapter}-{suffix}"


def load_articles():
    tools = ROOT / "tools"
    scope = json.loads((tools / "library-scope.json").read_text(encoding="utf-8"))
    with (tools / "knowledge.tsv").open(encoding="utf-8", newline="") as content:
        for book, chapter, title, body in csv.reader(content, delimiter="\t"):
            if title not in scope["openstax"]:
                continue
            publisher, slug, edition, _, authors = BOOKS[book]
            url = chapter_url(book, slug, chapter)
            yield {
                "title": title, "body": body, "publisher": f"{publisher}, bölüm {chapter}",
                "source_url": url, "revision_url": url, "history_url": None,
                "revision": f"{edition} / Bi-Tech Türkçe özet v2",
                "category": CATEGORY_BY_CHAPTER[(book, int(chapter))], "authors": authors,
                "license": "CC BY-NC-SA 4.0", "license_url": "https://creativecommons.org/licenses/by-nc-sa/4.0/",
                "language": "tr", "risk": "general", "review_status": "editorial",
                "updated_at": "2022-07-13" if book == "physics" else "2018-03-28",
                "retrieved_at": None, "changes": "Bi-Tech tarafından yazılmış Türkçe kavram özeti.",
            }

    snapshot = tools / "wikimedia-general.json"
    if snapshot.is_file():
        for article in json.loads(snapshot.read_text(encoding="utf-8")):
            if (article["risk"] == "general" and article["review_status"] == "editorial"
                    and article["title"] in scope["wikimedia"]):
                yield article

    directory = json.loads((tools / "institutional-sources.json").read_text(encoding="utf-8"))
    for entry in directory:
        yield {
            "title": entry["title"], "body": entry["description"],
            "publisher": entry["publisher"], "category": entry["category"],
            "source_url": entry["url"], "revision_url": entry["url"], "history_url": None,
            "authors": entry["publisher"], "revision": "Kurum bağlantısı",
            "license": "Kaynak metni pakete alınmadı", "license_url": None,
            "updated_at": None, "retrieved_at": None,
            "changes": "Bi-Tech kaynak dizini açıklaması.", "language": "tr",
            "risk": "critical", "review_status": "editorial", "record_type": "directory",
        }

    guides = tools / "practical-guides.tsv"
    guide_details = {}
    with (tools / "guide-details.tsv").open(encoding="utf-8", newline="") as content:
        for title, *sections in csv.reader(content, delimiter="\t"):
            if title in guide_details or len(sections) != len(GUIDE_HEADINGS) or not all(section.strip() for section in sections):
                raise ValueError(f"Invalid guide details for {title}")
            guide_details[title] = sections
    if guides.is_file():
        with guides.open(encoding="utf-8", newline="") as content:
            for category, title, body, *references in csv.reader(content, delimiter="\t"):
                slug = hashlib.sha256(title.encode("utf-8")).hexdigest()[:10]
                reference, = references or [None]
                if reference and not reference.startswith("https://"):
                    raise ValueError(f"Invalid reference for {title}")
                sections = guide_details.pop(title, None)
                if sections is None:
                    raise ValueError(f"Missing guide details for {title}")
                overview = "\n\n".join(
                    f"## {heading}\n{text}" for heading, text in zip(GUIDE_HEADINGS, sections)
                )
                original = body.replace("\\n", "\n")
                yield {
                    "title": title,
                    "body": f"{overview}\n\n## Ayrıntılar\n{original}",
                    "publisher": "Bi-Tech Pratik Rehberler",
                    "category": category,
                    "source_url": reference or "https://github.com/Sopwit/Bi-Tech",
                    "revision_url": f"urn:bitech:guide:{slug}",
                    "history_url": None,
                    "authors": "Bi-Tech",
                    "revision": "Pratik rehber v2",
                    "license": "Bi-Tech Özgün Rehber (uzman onaylı değildir)",
                    "license_url": None,
                    "updated_at": "2026-12-20",
                    "retrieved_at": None,
                    "changes": "Adım adım Türkçe çevrim dışı uygulama rehberi (tools/practical-guides.tsv).",
                    "language": "tr",
                    "risk": "general",
                    "review_status": "editorial",
                }
    if guide_details:
        raise ValueError(f"Guide details without published records: {', '.join(guide_details)}")

    reading_library = tools / "reading-library.md"
    for title, body in source_sections("", reading_library.read_text(encoding="utf-8")):
        slug = hashlib.sha256(title.encode("utf-8")).hexdigest()[:10]
        yield {
            "title": title,
            "body": body,
            "publisher": "Bi-Tech Okuma Kitaplığı",
            "category": "stories",
            "source_url": "https://github.com/Sopwit/Bi-Tech",
            "revision_url": f"urn:bitech:guide:{slug}",
            "history_url": None,
            "authors": "Bi-Tech",
            "revision": "Okuma baskısı v2",
            "license": "Bi-Tech özgün okuma metni",
            "license_url": None,
            "updated_at": None,
            "retrieved_at": None,
            "changes": "Türkçe tam metin okuma (tools/reading-library.md).",
            "language": "tr",
            "risk": "general",
            "review_status": "editorial",
        }

def load_editorial_notes(path: Path):
    notes = {}
    with path.open(encoding="utf-8", newline="") as content:
        for title, example, context in csv.reader(content, delimiter="\t"):
            if title in notes or not all(value.strip() for value in (title, example, context)):
                raise ValueError(f"Invalid editorial note for {title}")
            notes[title] = tuple(zip(EDITORIAL_SECTIONS, (example, context)))
    return notes


def load_approved_emergency_cards():
    """Load only fully reviewed, approved emergency cards if the file exists."""
    approved_path = ROOT / "tools" / "emergency-cards-approved.json"
    if not approved_path.is_file():
        return
    required = (
        "topic", "language", "region", "approved_text", "source",
        "source_url", "source_revision", "license", "reviewer",
        "reviewed_at", "expires_at", "review_status",
    )
    for card in json.loads(approved_path.read_text(encoding="utf-8")):
        if card.get("review_status") != "approved":
            continue
        if not all(isinstance(card.get(k), str) and card[k].strip() for k in required):
            raise ValueError(f"Incomplete approved emergency card: {card.get('topic')}")
        if not card["source_url"].startswith("https://"):
            raise ValueError(f"Emergency card source_url must use https: {card['topic']}")
        for date_key in ("reviewed_at", "expires_at"):
            try:
                datetime.strptime(card[date_key], "%Y-%m-%d")
            except ValueError as exc:
                raise ValueError(
                    f"Emergency card {date_key} must use YYYY-MM-DD: {card['topic']}"
                ) from exc
        if card["expires_at"] <= card["reviewed_at"]:
            raise ValueError(f"Emergency card expires_at must be after reviewed_at: {card['topic']}")
        yield card


def main() -> None:
    output = ROOT / "BiTech" / "knowledge.db"
    with TemporaryDirectory(dir=output.parent) as directory:
        staged = Path(directory) / output.name
        with closing(sqlite3.connect(staged)) as database, database:
            database.executescript("""
                PRAGMA foreign_keys = ON;
                PRAGMA user_version = 2;
                CREATE TABLE db_metadata (
                    key TEXT PRIMARY KEY NOT NULL,
                    value TEXT NOT NULL
                );
                CREATE TABLE categories (
                    id TEXT PRIMARY KEY NOT NULL,
                    name TEXT NOT NULL,
                    parent_id TEXT REFERENCES categories(id),
                    sort_order INTEGER NOT NULL
                );
                CREATE TABLE sources (
                    id INTEGER PRIMARY KEY,
                    publisher TEXT NOT NULL,
                    source_url TEXT NOT NULL,
                    revision_url TEXT NOT NULL UNIQUE,
                    history_url TEXT,
                    revision TEXT NOT NULL,
                    license TEXT NOT NULL,
                    license_url TEXT,
                    authors TEXT NOT NULL,
                    updated_at TEXT,
                    retrieved_at TEXT,
                    changes TEXT NOT NULL
                );
                CREATE TABLE articles (
                    id INTEGER PRIMARY KEY,
                    title TEXT NOT NULL UNIQUE,
                    body TEXT NOT NULL,
                    category_id TEXT NOT NULL REFERENCES categories(id),
                    source_id INTEGER NOT NULL REFERENCES sources(id),
                    keywords TEXT NOT NULL,
                    language TEXT NOT NULL,
                    risk TEXT NOT NULL CHECK (risk IN ('general', 'critical')),
                    record_type TEXT NOT NULL CHECK (record_type IN ('article', 'directory')),
                    review_status TEXT NOT NULL CHECK (review_status IN ('editorial', 'pending', 'approved'))
                );
                CREATE TABLE chunks (
                    id INTEGER PRIMARY KEY,
                    article_id INTEGER NOT NULL REFERENCES articles(id),
                    section TEXT NOT NULL,
                    ordinal INTEGER NOT NULL,
                    body TEXT NOT NULL,
                    sha256 TEXT NOT NULL,
                    UNIQUE (article_id, ordinal)
                );
                CREATE VIRTUAL TABLE chunks_fts USING fts5(title, section, body, keywords);
                CREATE TABLE emergency_cards (
                    id INTEGER PRIMARY KEY,
                    topic TEXT NOT NULL,
                    language TEXT NOT NULL,
                    region TEXT NOT NULL,
                    approved_text TEXT NOT NULL,
                    source TEXT NOT NULL,
                    source_url TEXT NOT NULL,
                    source_revision TEXT NOT NULL,
                    license TEXT NOT NULL,
                    reviewer TEXT NOT NULL,
                    reviewed_at TEXT NOT NULL,
                    expires_at TEXT NOT NULL,
                    review_status TEXT NOT NULL CHECK (review_status IN ('draft', 'approved', 'withdrawn'))
                );
            """)
            database.executemany(
                "INSERT INTO categories VALUES (?, ?, ?, ?)",
                ((key, name, None, order) for order, (key, name) in enumerate(MAIN_CATEGORIES)),
            )
            database.executemany(
                "INSERT INTO categories VALUES (?, ?, ?, ?)",
                ((category, name, parent, order) for order, (category, name, parent, _, _) in enumerate(TOPICS)),
            )
            category_names = dict(MAIN_CATEGORIES)
            category_names.update((key, name) for key, name, _, _, _ in TOPICS)
            seen_titles = set()
            seen_bodies = set()
            skipped_duplicates = []
            editorial_notes = load_editorial_notes(ROOT / "tools" / "library-editorial.tsv")
            for article in load_articles():
                title, body = article["title"], article["body"]
                title_key = turkish_lower(title.strip())
                body_key = hashlib.sha256(" ".join(body.split()).encode("utf-8")).digest()
                if not title.strip() or not body.strip():
                    raise ValueError("Empty published article")
                if title_key in seen_titles or body_key in seen_bodies:
                    skipped_duplicates.append(title)
                    continue
                seen_titles.add(title_key)
                seen_bodies.add(body_key)
                category = article["category"]
                sections = list(source_sections(title, body))
                supplement = editorial_notes.pop(title, ())
                display_body = "\n\n".join(
                    text if heading == title else f"{heading}\n\n{text}"
                    for heading, text in (*sections, *supplement)
                )
                database.execute(
                    """INSERT INTO sources (
                        publisher, source_url, revision_url, history_url, revision, license,
                        license_url, authors, updated_at, retrieved_at, changes
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(revision_url) DO NOTHING""",
                    tuple(article[key] for key in (
                        "publisher", "source_url", "revision_url", "history_url", "revision",
                        "license", "license_url", "authors", "updated_at", "retrieved_at", "changes",
                    )),
                )
                source_id, = database.execute(
                    "SELECT id FROM sources WHERE revision_url = ?", (article["revision_url"],)
                ).fetchone()
                keywords = category_names[category]
                cursor = database.execute(
                    """INSERT INTO articles(title, body, category_id, source_id, keywords, language, risk, record_type, review_status)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    (title, display_body, category, source_id, keywords, article["language"],
                     article["risk"], article.get("record_type", "article"), article["review_status"]),
                )
                article_id = cursor.lastrowid
                ordinal = 0
                for heading, text in (*sections, *supplement):
                    for passage in split_passages(text):
                        ordinal += 1
                        digest = hashlib.sha256(passage.encode("utf-8")).hexdigest()
                        cursor = database.execute(
                            "INSERT INTO chunks(article_id, section, ordinal, body, sha256) VALUES (?, ?, ?, ?, ?)",
                            (article_id, heading, ordinal, passage, digest),
                        )
                        if category != "stories" and heading not in EDITORIAL_SECTIONS:
                            database.execute(
                                "INSERT INTO chunks_fts(rowid, title, section, body, keywords) VALUES (?, ?, ?, ?, ?)",
                                (cursor.lastrowid, turkish_lower(title), turkish_lower(heading),
                                 turkish_lower(passage), turkish_lower(keywords)),
                            )
            if editorial_notes:
                raise ValueError(f"Editorial notes without published records: {', '.join(editorial_notes)}")

            for card in load_approved_emergency_cards():
                database.execute(
                    """INSERT INTO emergency_cards (
                        topic, language, region, approved_text, source, source_url,
                        source_revision, license, reviewer, reviewed_at, expires_at, review_status
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                    tuple(card[key] for key in (
                        "topic", "language", "region", "approved_text", "source", "source_url",
                        "source_revision", "license", "reviewer", "reviewed_at", "expires_at", "review_status",
                    )),
                )
            article_count, = database.execute("SELECT COUNT(*) FROM articles").fetchone()
            chunk_count, = database.execute("SELECT COUNT(*) FROM chunks").fetchone()
            source_count, = database.execute("SELECT COUNT(*) FROM sources").fetchone()
            card_count, = database.execute("SELECT COUNT(*) FROM emergency_cards").fetchone()
            manifest_hash = hashlib.sha256()
            for rel in (
                "tools/knowledge.tsv",
                "tools/wikimedia-general.json",
                "tools/practical-guides.tsv",
                "tools/guide-details.tsv",
                "tools/library-editorial.tsv",
                "tools/reading-library.md",
                "tools/institutional-sources.json",
                "tools/library-scope.json",
            ):
                p = ROOT / rel
                if p.is_file():
                    manifest_hash.update(p.read_bytes())
            source_date_epoch = os.environ.get("SOURCE_DATE_EPOCH")
            built_at = (
                datetime.fromtimestamp(int(source_date_epoch), tz=timezone.utc).isoformat()
                if source_date_epoch
                else "2026-12-20T00:00:00+00:00"
            )
            content_version = os.environ.get("BITECH_CONTENT_VERSION") or (
                f"{built_at[:10]}-{manifest_hash.hexdigest()[:8]}"
            )
            database.executemany(
                "INSERT INTO db_metadata (key, value) VALUES (?, ?)",
                [
                    ("schema_version", "2"),
                    ("content_version", content_version),
                    ("built_at", built_at),
                    ("source_manifest_sha256", manifest_hash.hexdigest()),
                    ("article_count", str(article_count)),
                    ("chunk_count", str(chunk_count)),
                    ("source_count", str(source_count)),
                    ("emergency_card_count", str(card_count)),
                ],
            )
            database.execute("ANALYZE")
        with closing(sqlite3.connect(staged)) as database:
            database.execute("VACUUM")
        print(
            f"Built knowledge.db: {article_count} articles, {chunk_count} chunks, "
            f"{source_count} sources, {card_count} emergency cards, "
            f"{len(skipped_duplicates)} skipped duplicates."
        )
        if skipped_duplicates:
            print("Skipped duplicate titles:", ", ".join(skipped_duplicates))
        staged.replace(output)


if __name__ == "__main__":
    main()
