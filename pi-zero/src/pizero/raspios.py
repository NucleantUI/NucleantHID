"""Raspberry Pi OS Lite (64-bit): the newest image, downloaded once and
checked against its published SHA-256."""

import hashlib
import sys
import urllib.request
from pathlib import Path

from .settings import PROJECT

LATEST_URL = "https://downloads.raspberrypi.com/raspios_lite_arm64_latest"
CACHE = PROJECT / ".cache"


class DownloadError(Exception):
    pass


def latest_image_url() -> str:
    """Where the newest image is: the ``latest`` link redirects to it."""
    request = urllib.request.Request(LATEST_URL, method="HEAD")
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.geturl()


def parse_sha256(text: str, filename: str) -> str:
    """The digest out of a ``.sha256`` file: ``<hex>  <name>``."""
    for line in text.splitlines():
        parts = line.split()
        if len(parts) >= 2 and parts[1].lstrip("*") == filename and len(parts[0]) == 64:
            return parts[0].lower()
        if len(parts) == 1 and len(parts[0]) == 64:
            return parts[0].lower()
    raise DownloadError(f"no SHA-256 for {filename}")


def image(url: str | None = None, cache: Path = CACHE) -> Path:
    """The ``.img.xz`` for ``url`` (the newest by default), downloaded into
    ``cache`` unless it is there already, its SHA-256 checked."""
    url = url or latest_image_url()
    filename = url.rsplit("/", 1)[-1]
    cache.mkdir(parents=True, exist_ok=True)
    target = cache / filename

    with urllib.request.urlopen(url + ".sha256", timeout=30) as response:
        expected = parse_sha256(response.read().decode(), filename)

    if target.exists() and sha256_of(target) == expected:
        print(f"Raspberry Pi OS: {target.name} (downloaded before)")
        return target

    print(f"Downloading {filename}")
    partial = target.with_suffix(target.suffix + ".part")
    digest = hashlib.sha256()
    with urllib.request.urlopen(url, timeout=60) as response, partial.open("wb") as out:
        total = int(response.headers.get("Content-Length") or 0)
        done = 0
        while chunk := response.read(1 << 20):
            out.write(chunk)
            digest.update(chunk)
            done += len(chunk)
            if total:
                print(f"\r  {done * 100 // total:3d}%  {done >> 20} / {total >> 20} MB", end="", file=sys.stderr)
    print(file=sys.stderr)
    if digest.hexdigest() != expected:
        partial.unlink(missing_ok=True)
        raise DownloadError(f"{filename}: SHA-256 doesn't match the published one")
    partial.rename(target)
    return target


def sha256_of(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        while chunk := file.read(1 << 20):
            digest.update(chunk)
    return digest.hexdigest()
