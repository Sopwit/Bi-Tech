"""Evaluate labeled Turkish retrieval cases against BiTech/knowledge.db.

Mirrors the strict-then-relaxed FTS5 retrieval in KnowledgeStore.searchPassages.
"""

import argparse
import csv
from pathlib import Path
import re
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
QUESTION_WORDS = {
    "nedir", "nasıl", "ne", "demek", "nelerdir", "neler", "bir", "ve", "ile", "hakkında",
    "çalışır", "bana", "söyle", "anlat", "açıkla", "detaylı", "kısa", "bilgi", "ver",
    "kullanılır", "kullanırım", "kullanacağım", "kullancam", "kullanmak", "kullan",
    "yapılır", "yaparım", "yapacağım", "yapcam", "yapmak", "işe", "yarar", "neydi",
    "mi", "mı", "mu", "mü", "için", "gibi", "kadar", "olan", "var", "yok", "bu", "şu", "o",
    "da", "de", "ta", "te", "ya", "veya", "ama", "fakat", "en", "çok", "daha", "hangi",
    "hangisi", "nerede", "nereden", "kim", "neden", "niye", "niçin", "bulunur",
    "bulurum", "edilir", "ederim", "olur", "olmak", "lazım", "gerek", "gerekir", "istiyorum",
    "sadece", "yalnızca", "şimdi", "yapmalıyım", "bulabilirim", "almalıyım", "koymalıyım", "ayrıca",
}


def turkish_lower(text):
    return text.translate(str.maketrans({"I": "ı", "İ": "i"})).lower()


def split_words(text):
    return [word for word in re.findall(r"[^\W_]+", text, re.UNICODE) if len(word) >= 2]


def search_words(text):
    normalized = turkish_lower(text)
    return ["çakı" if word == "çakım" else word for word in split_words(normalized) if word not in QUESTION_WORDS]


TURKISH_SUFFIXES = [
    "larımızdan", "lerimizden", "larından", "lerinden", "larımızda", "lerimizde",
    "larındaki", "lerindeki", "larımızı", "lerimizi", "larını", "lerini",
    "larının", "lerinin", "larına", "lerine", "larında", "lerinde",
    "lardan", "lerden", "larımız", "lerimiz", "larım", "lerim",
    "sından", "sinden", "sundan", "sünden", "ndan", "nden",
    "daki", "deki", "taki", "teki", "ıyla", "iyle", "uyla", "üyle",
    "ylar", "yler", "ların", "lerin", "lara", "lere", "ları", "leri",
    "ında", "inde", "unda", "ünde", "sını", "sini", "sunu", "sünü",
    "sına", "sine", "suna", "süne", "sında", "sinde", "sunda", "sünde",
    "nın", "nin", "nun", "nün", "dan", "den", "tan", "ten",
    "yla", "yle", "lar", "ler", "lık", "lik", "luk", "lük",
    "cam", "cem", "acağım", "eceğim", "umu", "ümü", "ımı", "imi", "dum", "düm", "di", "dı", "ma", "me", "m",
    "yı", "yi", "yu", "yü", "ya", "ye", "da", "de", "ta", "te",
    "ın", "in", "un", "ün", "na", "ne", "la", "le", "ı", "i", "u", "ü", "a", "e",
]


def turkish_stem(word):
    if word in ("yakcam", "yakacağım", "yakarım"):
        return "yak"
    for _ in range(2):
        matched = False
        for suffix in TURKISH_SUFFIXES:
            if word.endswith(suffix) and len(word) - len(suffix) >= 4:
                word = word[:-len(suffix)]
                matched = True
                break
        if not matched:
            break
    return word


GUIDE_QUESTIONS = (
    ('Sınırlar ve yardım', ('hangi durumlarda yapılmaz', 'ne zaman yapılmaz', 'ne zaman yardım almalıyım', 'ne zaman doktora gidilir')),
    ('Süre ve takip', ('ne kadar süre kalır', 'ne kadar süreyle', 'ne kadar kalmalı', 'ne kadar sürer', 'kaç dakika sürer', 'kaç gün sürer', 'kaç saat sürer', 'ne zaman değiştirilir', 'ne sıklıkla', 'ne sıklıkta', 'kaç günde bir', 'kaç günde')),
    ('Hangi durumlarda kullanılır?', ('hangi durumlarda yapılır', 'hangi durumlarda kullanılır', 'hangi konularda yapılır', 'hangi konular da yapılır', 'hangi konularda kullanılır', 'ne zaman kullanılır', 'ne zaman yapılır', 'hangi durumlarda')),
    ('Ne işe yarar?', ('ne işe yarar', 'neden kullanılır', 'neden yapılır', 'ne için kullanılır', 'amacı nedir', 'nedir')),
    ('Nasıl uygulanır?', ('nasıl uygulanır', 'nasıl yapılır', 'nasıl')),
)


def guide_query(query):
    topic = " " + " ".join(re.findall(r"[^\W_]+", turkish_lower(query), re.UNICODE)) + " "
    headings = []
    for heading, phrases in GUIDE_QUESTIONS:
        found = False
        for phrase in phrases:
            pattern = f" {phrase} "
            if pattern in topic:
                topic = topic.replace(pattern, " ")
                found = True
        if found:
            headings.append(heading)
    return topic.strip(), headings


def run_search(database, sql, category_id, expression, normalized_query, how_to, preferred_section):
    rows = database.execute(sql, (category_id, expression, normalized_query, how_to, preferred_section))
    return [row[0] for row in rows]


def search_passages(database, query, category_id=None):
    topic, headings = guide_query(query)
    preferred_section = headings[0] if headings else None
    words = search_words(topic[:128])[:12]
    if not words:
        return []
    normalized_query = " ".join(words)
    how_to = any(marker in turkish_lower(query) for marker in (
        "nasıl", "yakcam", "yakacağım", "yapcam", "yapacağım",
        "kurcam", "kuracağım", "kullancam", "kullanacağım",
        "yaparım", "yakarım", "kurarım", "kullanırım", "tarif", "adım adım",
    ))
    sql = """
        SELECT a.title
        FROM chunks_fts
        JOIN chunks c ON c.id = chunks_fts.rowid
        JOIN articles a ON a.id = c.article_id
        JOIN categories cat ON cat.id = a.category_id
        JOIN sources s ON s.id = a.source_id
        WHERE chunks_fts MATCH ?2
          AND a.risk = 'general' AND a.record_type = 'article'
          AND a.category_id != 'stories'
          AND a.review_status = 'editorial'
          AND (?1 IS NULL OR cat.id = ?1 OR cat.parent_id = ?1)
        ORDER BY CASE WHEN ?4 AND s.license = 'Bi-Tech Özgün Rehber (uzman onaylı değildir)' THEN 0 ELSE 1 END,
                 CASE WHEN chunks_fts.title = ?3 THEN 0 ELSE 1 END,
                 CASE WHEN c.section = ?5 THEN 0 ELSE 1 END,
                 bm25(chunks_fts, 5.0, 3.0, 1.0, 0.1), a.id, c.ordinal
        LIMIT 5
        """
    strict = " AND ".join(f'"{word}"' for word in words)
    exact_matches = run_search(database, sql, category_id, strict, normalized_query, how_to, preferred_section)
    if exact_matches:
        return exact_matches
    groups = []
    for term in words:
        stem = turkish_stem(term)
        groups.append(f'"{term}"' if stem == term else f'("{term}" OR "{stem}"*)')
    return run_search(database, sql, category_id, " AND ".join(groups), normalized_query, how_to, preferred_section)


def evaluate(database_path, cases_path):
    database = sqlite3.connect(f"file:{database_path}?mode=ro", uri=True)
    failures = []
    total = 0
    with cases_path.open(encoding="utf-8", newline="") as handle:
        reader = csv.DictReader(handle, delimiter="\t")
        if reader.fieldnames != ["query", "expected_titles"]:
            raise ValueError(f"Unexpected case columns: {reader.fieldnames}")
        for row in reader:
            query = row["query"]
            expected = [title.strip() for title in row["expected_titles"].split(";") if title.strip() and title.strip() != "-"]
            if not query.strip():
                raise ValueError("Retrieval case has an empty query")
            total += 1
            found = search_passages(database, query)
            passed = (not found) if not expected else bool(found and found[0] in expected)
            if not passed:
                failures.append((query, expected, found[:3]))
    database.close()
    return total, failures


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, default=ROOT / "BiTech" / "knowledge.db")
    parser.add_argument("--cases", type=Path, default=ROOT / "tools" / "retrieval-cases.tsv")
    arguments = parser.parse_args()
    if not arguments.db.is_file():
        parser.error(f"knowledge database not found: {arguments.db}")
    total, failures = evaluate(arguments.db, arguments.cases)
    for query, expected, found in failures:
        print(f"FAIL {query!r}: expected {expected or 'no match'}, got {found or 'no match'}")
    print(f"{total - len(failures)}/{total} retrieval cases passed.")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
