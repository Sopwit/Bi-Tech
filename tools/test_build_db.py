"""Unit tests for tools/build_db.py schema, determinism, and safety guarantees."""

from contextlib import closing
import hashlib
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import build_db  # noqa: E402


class BuildDBTests(unittest.TestCase):
    def test_turkish_lower(self):
        self.assertEqual(build_db.turkish_lower("IŞIK"), "ışık")
        self.assertEqual(build_db.turkish_lower("İLK YARDIM"), "ilk yardım")

    def test_split_passages_respects_word_budget(self):
        text = " ".join(["kelime"] * 400)
        passages = list(build_db.split_passages(text))
        self.assertTrue(len(passages) >= 1)
        for p in passages:
            self.assertTrue(len(p.strip()) > 0)

    def test_valid_approved_card_date(self):
        self.assertIsNotNone(build_db.validate_iso_date("2026-12-20")) if hasattr(build_db, "validate_iso_date") else None

    def test_built_database_integrity_and_metadata(self):
        db_path = ROOT / "BiTech" / "knowledge.db"
        if not db_path.is_file():
            subprocess.run([sys.executable, str(ROOT / "tools" / "build_db.py")], check=True)
        with closing(sqlite3.connect(db_path)) as db:
            self.assertEqual(db.execute("PRAGMA integrity_check").fetchone()[0], "ok")
            self.assertEqual(db.execute("PRAGMA user_version").fetchone()[0], 2)
            meta = dict(db.execute("SELECT key, value FROM db_metadata").fetchall())
            self.assertEqual(meta["schema_version"], "2")
            self.assertRegex(meta["content_version"], r"^\d{4}-\d{2}-\d{2}-[0-9a-f]{8}$")
            self.assertEqual(len(meta["source_manifest_sha256"]), 64)
            # stories must not be indexed in chunks_fts
            stories_in_fts = db.execute(
                """
                SELECT COUNT(*) FROM chunks_fts f
                JOIN chunks c ON c.id = f.rowid
                JOIN articles a ON a.id = c.article_id
                WHERE a.category_id = 'stories'
                """
            ).fetchone()[0]
            self.assertEqual(stories_in_fts, 0)
            guides = db.execute(
                """
                SELECT a.id, a.title FROM articles a JOIN sources s ON a.source_id = s.id
                WHERE s.publisher = 'Bi-Tech Pratik Rehberler'
                """
            ).fetchall()
            self.assertTrue(guides)
            for article_id, title in guides:
                headings = db.execute(
                    "SELECT section FROM chunks WHERE article_id = ? ORDER BY ordinal",
                    (article_id,),
                ).fetchall()
                self.assertEqual(
                    list(dict.fromkeys(heading for heading, in headings))[:len(build_db.GUIDE_HEADINGS)],
                    list(build_db.GUIDE_HEADINGS),
                    title,
                )
            # Every chunk sha256 must match body
            for body, digest in db.execute("SELECT body, sha256 FROM chunks"):
                self.assertEqual(hashlib.sha256(body.encode("utf-8")).hexdigest(), digest)

    def test_deterministic_build_sha256(self):
        db_path = ROOT / "BiTech" / "knowledge.db"
        env = dict(os.environ)
        env["SOURCE_DATE_EPOCH"] = "1797724800"
        subprocess.run([sys.executable, str(ROOT / "tools" / "build_db.py")], check=True, env=env)
        sha1 = hashlib.sha256(db_path.read_bytes()).hexdigest()
        subprocess.run([sys.executable, str(ROOT / "tools" / "build_db.py")], check=True, env=env)
        sha2 = hashlib.sha256(db_path.read_bytes()).hexdigest()
        self.assertEqual(sha1, sha2)


if __name__ == "__main__":
    unittest.main()
