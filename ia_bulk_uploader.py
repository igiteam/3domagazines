#!/usr/bin/env python3
"""
Archive.org Item Details + Bulk Uploader for PDF, CBZ, and ZIP files.
"""

import argparse
import json
import os
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from dotenv import load_dotenv
import internetarchive as ia

SUPPORTED_EXTS = {".pdf", ".cbz", ".zip"}


def load_progress(progress_path: Path) -> dict:
    if progress_path.exists():
        try:
            data = json.loads(progress_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                data.setdefault("uploaded", [])
                data.setdefault("failed", [])
                return data
        except Exception:
            pass
    return {"uploaded": [], "failed": [], "updated_at": None}


def save_progress(progress_path: Path, state: dict) -> None:
    state["updated_at"] = datetime.now(timezone.utc).isoformat()
    progress_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")


def collect_files(folder: Path) -> list[Path]:
    files = [
        p for p in folder.iterdir()
        if p.is_file() and p.suffix.lower() in SUPPORTED_EXTS
    ]
    return sorted(files, key=lambda p: p.name.lower())


def build_metadata(args: argparse.Namespace) -> dict:
    subjects = [s.strip() for s in args.subject.split(";") if s.strip()]
    return {
        "title": args.title,
        "mediatype": args.mediatype,
        "collection": args.collection,
        "description": args.description,
        "creator": args.creator,
        "language": args.language,
        "subject": subjects or args.subject,
        "date": args.date,
        "licenseurl": args.license_url,
    }


def main() -> None:
    load_dotenv()

    parser = argparse.ArgumentParser(description="Create/update IA item details and bulk-upload files.")
    parser.add_argument("--folder", default=".", help="Folder containing PDF/CBZ/ZIP files")
    parser.add_argument("--identifier", default=os.getenv("ITEM_IDENTIFIER", ""), required=not bool(os.getenv("ITEM_IDENTIFIER")))
    parser.add_argument("--title", default=os.getenv("ITEM_TITLE", "Archive Collection"))
    parser.add_argument("--mediatype", default=os.getenv("ITEM_MEDIATYPE", "texts"))
    parser.add_argument("--collection", default=os.getenv("ITEM_COLLECTION", "opensource"))
    parser.add_argument("--description", default=os.getenv("ITEM_DESCRIPTION", ""))
    parser.add_argument("--creator", default=os.getenv("ITEM_CREATOR", ""))
    parser.add_argument("--language", default=os.getenv("ITEM_LANGUAGE", "eng"))
    parser.add_argument("--subject", default=os.getenv("ITEM_SUBJECT", ""))
    parser.add_argument("--date", default=os.getenv("ITEM_YEAR", ""))
    parser.add_argument("--license-url", default=os.getenv("ITEM_LICENSE", ""))
    parser.add_argument("--queue-derive", action="store_true", help="Queue IA derivation tasks after uploads")
    parser.add_argument("--retries", type=int, default=4)
    parser.add_argument("--sleep", type=float, default=1.5, help="Seconds to pause between files")
    parser.add_argument("--progress-file", default="ia_upload_progress.json")
    parser.add_argument("--yes", "-y", action="store_true", help="Skip confirmation prompt")
    args = parser.parse_args()

    access_key = os.getenv("IA_ACCESS_KEY") or os.getenv("IA_ACCESS_KEY_ID")
    secret_key = os.getenv("IA_SECRET_KEY") or os.getenv("IA_SECRET_ACCESS_KEY")
    if not access_key or not secret_key:
        print("Missing IA_ACCESS_KEY / IA_SECRET_KEY in environment or .env", file=sys.stderr)
        sys.exit(1)

    folder = Path(args.folder).resolve()
    if not folder.is_dir():
        print(f"Folder not found: {folder}", file=sys.stderr)
        sys.exit(1)

    files = collect_files(folder)
    if not files:
        print(f"No .pdf, .cbz, or .zip files found in {folder}")
        sys.exit(0)

    progress_path = Path(args.progress_file)
    state = load_progress(progress_path)
    uploaded_set = set(state["uploaded"])
    pending = [f for f in files if f.name not in uploaded_set]

    total_bytes = sum(f.stat().st_size for f in pending)
    print(f"Target item : https://archive.org/details/{args.identifier}")
    print(f"Title       : {args.title}")
    print(f"Pending     : {len(pending)} file(s) ({total_bytes / (1024**3):.2f} GB) | Already done: {len(uploaded_set)}")

    if not pending:
        print("Nothing left to upload.")
        return

    if not args.yes:
        ans = input("Start bulk upload? [y/N]: ").strip().lower()
        if ans not in {"y", "yes"}:
            print("Cancelled.")
            return

    session = ia.get_session(config={"s3": {"access": access_key, "secret": secret_key}})
    item = session.get_item(args.identifier)
    metadata = build_metadata(args)

    if not item.exists:
        print(f"Creating item '{args.identifier}' with metadata...")
        item.modify_metadata(metadata)
    elif args.title or args.description or args.subject:
        item.modify_metadata(metadata)

    try:
        for idx, file_path in enumerate(pending, 1):
            print(f"[{idx}/{len(pending)}] Uploading {file_path.name}...")
            ok = False
            last_err = ""
            for attempt in range(1, args.retries + 1):
                try:
                    item.upload(
                        str(file_path),
                        metadata=metadata if not item.exists else None,
                        queue_derive=args.queue_derive,
                        retries=1,
                        verbose=True,
                    )
                    ok = True
                    break
                except Exception as exc:
                    last_err = str(exc)
                    if attempt < args.retries:
                        wait = 5 * attempt
                        print(f"Retry {attempt}/{args.retries} in {wait}s ({last_err})")
                        time.sleep(wait)

            if ok:
                state["uploaded"].append(file_path.name)
                if file_path.name in state["failed"]:
                    state["failed"].remove(file_path.name)
                print(f"Uploaded -> https://archive.org/download/{args.identifier}/{file_path.name}")
            else:
                if file_path.name not in state["failed"]:
                    state["failed"].append(file_path.name)
                print(f"Failed {file_path.name}: {last_err}", file=sys.stderr)

            save_progress(progress_path, state)
            if idx < len(pending) and args.sleep > 0:
                time.sleep(args.sleep)
    except KeyboardInterrupt:
        save_progress(progress_path, state)
        print("\nPaused. Progress saved.")
        sys.exit(130)

    print(f"Done. Uploaded: {len(state['uploaded'])} | Failed: {len(state['failed'])}")


if __name__ == "__main__":
    main()
