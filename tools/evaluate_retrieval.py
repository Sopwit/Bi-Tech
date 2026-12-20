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
}


def turkish_lower(text):
    return text.translate(str.maketrans({"I": "ı", "İ": "i"})).lower()


def split_words(text):
    return [word for word in re.findall(r"[^\W_]+", text, re.UNICODE) if len(word) >= 2]


def search_words(text):
    normalized = turkish_lower(text)
    filtered = [word for word in split_words(normalized) if word not in QUESTION_WORDS]
    return filtered if filtered else split_words(normalized)


def run_search(database, sql, expression, normalized_query):
    rows = database.execute(sql, (expression, normalized_query))
    return [row[0] for row in rows]


def search_passages(database, query):
    words = search_words(query.strip()[:128])[:12]
    if not words:
        return []
    normalized_query = " ".join(words)
    sql = """
        SELECT a.title
        FROM chunks_fts
        JOIN chunks c ON c.id = chunks_fts.rowid
        JOIN articles a ON a.id = c.article_id
        WHERE chunks_fts MATCH ?
          AND a.risk = 'general' AND a.record_type = 'article'
          AND a.review_status = 'editorial'
        ORDER BY CASE WHEN chunks_fts.title = ? THEN 0 ELSE 1 END,
                 bm25(chunks_fts, 5.0, 3.0, 1.0, 0.1), a.id, c.ordinal
        """
    strict = " AND ".join(f'"{word}"' for word in words)
    exact_matches = run_search(database, sql, strict, normalized_query)
    if exact_matches:
        return exact_matches
    relaxed = " OR ".join(
        f'"{word}"*' if len(word) >= 4 else f'"{word}"' for word in words
    )
    return run_search(database, sql, relaxed, normalized_query)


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
            expected = [title.strip() for title in row["expected_titles"].split(";") if title.strip()]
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
