"""Install the pinned, checksum-verified upstream iOS framework. No tests."""

import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
from urllib.request import Request, urlopen

TAG = "b9180"
REPOSITORY = "ggml-org/llama.cpp"
SHA256 = "179b2368059205c4a8451bdd05ed68a3752260450aeb377537a222afa98ee138"
DOWNLOAD = f"https://github.com/{REPOSITORY}/releases/download/{TAG}/llama-{TAG}-xcframework.zip"
ROOT = Path(__file__).resolve().parents[1]
VENDOR = ROOT / "Vendor"


def fetch(url):
    return urlopen(Request(url, headers={"User-Agent": "Bi-Tech-iOS"}), timeout=120)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, help="Use a predownloaded official release archive.")
    arguments = parser.parse_args()
    VENDOR.mkdir(exist_ok=True)
    framework = VENDOR / "llama.xcframework"
    receipt = VENDOR / "llama-artifact.sha256"
    if framework.is_dir() and receipt.is_file():
        if receipt.read_text(encoding="utf-8").strip() == f"{TAG} {SHA256}":
            return
    if framework.exists():
        raise SystemExit("Remove the existing Vendor/llama.xcframework before installing the pinned version.")

    with TemporaryDirectory(prefix=".llama-", dir=VENDOR) as work:
        directory = Path(work)
        archive = arguments.archive
        if archive is None:
            archive = directory / "llama.zip"
            with fetch(DOWNLOAD) as response, archive.open("wb") as output:
                shutil.copyfileobj(response, output)
        with archive.open("rb") as stream:
            digest = hashlib.file_digest(stream, "sha256").hexdigest()
        if digest != SHA256:
            raise SystemExit("The downloaded framework does not match the release digest.")
        extracted = directory / "artifact"
        subprocess.run(["ditto", "-x", "-k", str(archive), str(extracted)], check=True)
        frameworks = list(extracted.rglob("llama.xcframework"))
        if len(frameworks) != 1 or not (frameworks[0] / "Info.plist").is_file():
            raise SystemExit("The release archive does not contain one llama.xcframework.")
        shutil.move(frameworks[0], framework)
        receipt.write_text(f"{TAG} {digest}\n", encoding="utf-8")


if __name__ == "__main__":
    main()
