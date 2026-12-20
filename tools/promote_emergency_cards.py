"""Validate emergency card drafts and safely promote only fully approved cards.

Never fabricates approvals: a card is promoted into
tools/emergency-cards-approved.json only when all required review metadata
fields (reviewer, reviewed_at, expires_at, license, source_revision,
approved_text, review_status == 'approved') are genuinely populated and valid.
"""

import argparse
from datetime import datetime
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DRAFTS_PATH = ROOT / "tools" / "emergency-card-drafts.json"
APPROVED_PATH = ROOT / "tools" / "emergency-cards-approved.json"

REQUIRED_FIELDS = (
    "topic",
    "language",
    "region",
    "approved_text",
    "source",
    "source_url",
    "source_revision",
    "license",
    "reviewer",
    "reviewed_at",
    "expires_at",
    "review_status",
)


def missing_fields(card: dict) -> list[str]:
    missing = []
    for key in REQUIRED_FIELDS:
        value = card.get(key)
        if not (isinstance(value, str) and value.strip()):
            missing.append(key)
    return missing


def validate_approved_card(card: dict) -> list[str]:
    errors = []
    if card.get("review_status") != "approved":
        errors.append("review_status must be 'approved'")
    url = card.get("source_url") or ""
    if not url.startswith("https://"):
        errors.append("source_url must start with https://")
    reviewed_at = card.get("reviewed_at") or ""
    expires_at = card.get("expires_at") or ""
    for label, value in (("reviewed_at", reviewed_at), ("expires_at", expires_at)):
        if value:
            try:
                datetime.strptime(value, "%Y-%m-%d")
            except ValueError:
                errors.append(f"{label} must use YYYY-MM-DD")
    if reviewed_at and expires_at and expires_at <= reviewed_at:
        errors.append("expires_at must be after reviewed_at")
    return errors


def main() -> None:
    parser = argparse.ArgumentParser(description="Audit or promote emergency card drafts.")
    parser.add_argument("--promote", action="store_true", help="Write fully approved cards to emergency-cards-approved.json.")
    parser.add_argument("--region", default="TR", help="Filter report by region code (default: TR).")
    args = parser.parse_args()

    drafts = json.loads(DRAFTS_PATH.read_text(encoding="utf-8"))
    selected = [c for c in drafts if c.get("region") == args.region]
    print(f"Auditing {len(selected)} emergency card draft(s) for region '{args.region}':")

    ready: list[dict] = []
    for card in selected:
        missing = missing_fields(card)
        errors = validate_approved_card(card) if not missing else []
        status = "READY" if (not missing and not errors) else "PENDING"
        print(f"  [{status}] {card.get('id')} — {card.get('topic')}")
        if missing:
            print(f"          Eksik alanlar: {', '.join(missing)}")
        if errors:
            print(f"          Hatalar: {', '.join(errors)}")
        if status == "READY":
            ready.append({k: card[k] for k in REQUIRED_FIELDS})

    print(f"\nSummary: {len(ready)}/{len(selected)} ready for promotion.")
    if args.promote:
        if not ready:
            print("No fully approved cards found; emergency-cards-approved.json was not modified.")
            return
        APPROVED_PATH.write_text(json.dumps(ready, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {len(ready)} approved card(s) to {APPROVED_PATH}.")


if __name__ == "__main__":
    main()
