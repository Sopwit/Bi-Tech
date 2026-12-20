"""Build the offline Turkish collection from checked-in, referenced summaries."""

from contextlib import closing
import csv
import hashlib
import json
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
    if guides.is_file():
        with guides.open(encoding="utf-8", newline="") as content:
            for category, title, body in csv.reader(content, delimiter="\t"):
                slug = hashlib.sha256(title.encode("utf-8")).hexdigest()[:10]
                yield {
                    "title": title,
                    "body": body.replace("\\n", "\n"),
                    "publisher": "Bi-Tech Pratik Rehberler",
                    "category": category,
                    "source_url": "https://github.com/Sopwit/Bi-Tech",
                    "revision_url": f"https://github.com/Sopwit/Bi-Tech#guide-{slug}",
                    "history_url": None,
                    "authors": "Bi-Tech",
                    "revision": "Pratik rehber v1",
                    "license": "CC BY-SA 4.0",
                    "license_url": "https://creativecommons.org/licenses/by-sa/4.0/",
                    "updated_at": "2026-12-20",
                    "retrieved_at": None,
                    "changes": "Adım adım Türkçe çevrim dışı uygulama rehberi.",
                    "language": "tr",
                    "risk": "general",
                    "review_status": "editorial",
                }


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
        yield card


def main() -> None:
    output = ROOT / "BiTech" / "knowledge.db"
    with TemporaryDirectory(dir=output.parent) as directory:
        staged = Path(directory) / output.name
        with closing(sqlite3.connect(staged)) as database, database:
            database.executescript("""
                PRAGMA foreign_keys = ON;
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
            for article in load_articles():
                title, body = article["title"], article["body"]
                title_key = turkish_lower(title.strip())
                body_key = hashlib.sha256(" ".join(body.split()).encode("utf-8")).digest()
                if not title.strip() or not body.strip():
                    raise ValueError("Empty published article")
                if title_key in seen_titles or body_key in seen_bodies:
                    continue
                seen_titles.add(title_key)
                seen_bodies.add(body_key)
                category = article["category"]
                sections = list(source_sections(title, body))
                display_body = "\n\n".join(
                    text if heading == title else f"{heading}\n\n{text}"
                    for heading, text in sections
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
                for heading, text in sections:
                    for passage in split_passages(text):
                        ordinal += 1
                        digest = hashlib.sha256(passage.encode("utf-8")).hexdigest()
                        cursor = database.execute(
                            "INSERT INTO chunks(article_id, section, ordinal, body, sha256) VALUES (?, ?, ?, ?, ?)",
                            (article_id, heading, ordinal, passage, digest),
                        )
                        database.execute(
                            "INSERT INTO chunks_fts(rowid, title, section, body, keywords) VALUES (?, ?, ?, ?, ?)",
                            (cursor.lastrowid, turkish_lower(title), turkish_lower(heading),
                             turkish_lower(passage), turkish_lower(keywords)),
                        )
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
        staged.replace(output)


if __name__ == "__main__":
    main()
