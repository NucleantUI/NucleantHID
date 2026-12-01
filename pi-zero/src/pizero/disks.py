"""Disks on macOS: finding the SD card, writing the image to it, and getting
at its boot partition — or the same with an image file instead of a card.

Writing a whole disk needs root: ``dd`` runs under sudo, which asks for the
password at the terminal.
"""

import hashlib
import lzma
import plistlib
import re
import subprocess
import sys
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import IO

# Bigger than this isn't an SD card: refuse it, whatever it says it is.
MAX_CARD_BYTES = 512 * 10**9
# The FAT partition Raspberry Pi OS boots from.
BOOT_VOLUME_NAME = "bootfs"


class DiskError(Exception):
    pass


@dataclass(frozen=True)
class Disk:
    identifier: str  # disk4
    size: int
    name: str
    protocol: str
    internal: bool
    removable: bool

    @property
    def device(self) -> str:
        return f"/dev/{self.identifier}"

    @property
    def raw_device(self) -> str:
        return f"/dev/r{self.identifier}"

    def __str__(self) -> str:
        return f"{self.identifier}: {self.size / 10**9:.1f} GB, {self.name or 'unnamed'} ({self.protocol or 'unknown bus'})"


def _plist(arguments: list[str]) -> dict:
    """``diskutil <verb> -plist <rest>``, read: -plist goes right after the verb."""
    verb, *rest = arguments
    output = subprocess.run(["diskutil", verb, "-plist", *rest], capture_output=True, check=True).stdout
    return plistlib.loads(output)


def disk_from_info(info: dict) -> Disk:
    return Disk(
        identifier=info.get("DeviceIdentifier", ""),
        size=int(info.get("TotalSize") or info.get("Size") or 0),
        name=info.get("MediaName") or info.get("IORegistryEntryName") or "",
        protocol=info.get("BusProtocol") or "",
        internal=bool(info.get("Internal", False)),
        removable=bool(info.get("RemovableMedia") or info.get("Removable") or info.get("Ejectable")),
    )


def card_candidates() -> list[Disk]:
    """External physical disks small enough to be an SD card."""
    listing = _plist(["list", "external", "physical"])
    disks = [disk_from_info(_plist(["info", identifier])) for identifier in listing.get("WholeDisks", [])]
    return [disk for disk in disks if not disk.internal and 0 < disk.size <= MAX_CARD_BYTES]


def choose_card(identifier: str | None, assume_yes: bool) -> Disk:
    """The card to write: the one named, or picked; confirmed by typing its
    identifier, because everything on it is erased."""
    candidates = card_candidates()
    if identifier:
        identifier = identifier.removeprefix("/dev/").removeprefix("r")
        matches = [disk for disk in candidates if disk.identifier == identifier]
        if not matches:
            raise DiskError(f"{identifier} is not an external disk that looks like an SD card")
        disk = matches[0]
    else:
        if not candidates:
            raise DiskError("no SD card found: insert one (an external disk up to 512 GB)")
        for number, disk in enumerate(candidates, 1):
            print(f"  {number}. {disk}")
        if len(candidates) == 1:
            disk = candidates[0]
        else:
            answer = input("Which one? ").strip()
            if not answer.isdigit() or not 1 <= int(answer) <= len(candidates):
                raise DiskError("no disk chosen")
            disk = candidates[int(answer) - 1]
    if not assume_yes:
        print(f"Everything on {disk} will be erased.")
        if input(f"Type {disk.identifier} to go on: ").strip() != disk.identifier:
            raise DiskError("stopped: nothing was written")
    return disk


BLOCK = 4 << 20


def write_image(image: Path, disk: Disk, verify: bool = True) -> None:
    """Write the raw ``image`` — already set up, see ``bootfs.configure`` —
    onto the card's raw device; then, unless told not to, read it back and
    check it is what was written."""
    subprocess.run(["diskutil", "unmountDisk", disk.device], check=True)
    # Ask for the password before the progress output starts.
    subprocess.run(["sudo", "-v"], check=True)
    size = image.stat().st_size
    print(f"Writing {disk.identifier}", file=sys.stderr)
    dd = subprocess.Popen(["sudo", "dd", f"of={disk.raw_device}", "bs=4m"], stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert dd.stdin is not None
    written = 0
    digest = hashlib.sha256()
    try:
        with image.open("rb") as source:
            while chunk := source.read(BLOCK):
                dd.stdin.write(chunk)
                digest.update(chunk)
                written += len(chunk)
                print(f"\r  {written * 100 // size:3d}%  {written >> 20} / {size >> 20} MB", end="", file=sys.stderr)
        dd.stdin.close()
    except BrokenPipeError:
        pass
    print(file=sys.stderr)
    error = dd.stderr.read().decode() if dd.stderr else ""
    if dd.wait() != 0:
        raise DiskError(f"dd failed: {error.strip()}")
    subprocess.run(["sync"], check=True)

    if verify:
        print("Reading it back to check it", file=sys.stderr)
        # macOS has mounted the new boot partition (without writing to it,
        # see bootfs.configure): let go of it before reading.
        subprocess.run(["diskutil", "unmountDisk", disk.device], check=True, capture_output=True)
        blocks = (written + BLOCK - 1) // BLOCK
        reader = subprocess.Popen(
            ["sudo", "dd", f"if={disk.raw_device}", "bs=4m", f"count={blocks}"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        )
        assert reader.stdout is not None
        read_back = sha256_prefix(reader.stdout, written)
        reader.stdout.close()
        reader.wait()
        if read_back != digest.hexdigest():
            raise DiskError(f"{disk.identifier} didn't take the image: what was read back differs. "
                            "Try again, or another drive.")
        print("  it matches", file=sys.stderr)


def sha256_prefix(stream: IO[bytes], length: int) -> str:
    """SHA-256 of the first ``length`` bytes of ``stream``."""
    digest = hashlib.sha256()
    remaining = length
    while remaining > 0:
        chunk = stream.read(min(BLOCK, remaining))
        if not chunk:
            break
        digest.update(chunk)
        remaining -= len(chunk)
        done = length - remaining
        print(f"\r  read {done >> 20} MB", end="", file=sys.stderr)
    print(file=sys.stderr)
    return digest.hexdigest()


def mount_boot(disk_identifier: str) -> Path:
    """Mount the disk's boot partition; where it is mounted."""
    subprocess.run(["diskutil", "mountDisk", f"/dev/{disk_identifier}"], capture_output=True)
    listing = _plist(["list", f"/dev/{disk_identifier}"])
    for entry in listing.get("AllDisksAndPartitions", []):
        for partition in entry.get("Partitions", []):
            if partition.get("VolumeName") == BOOT_VOLUME_NAME or partition.get("Content") in ("Windows_FAT_32", "DOS_FAT_32"):
                identifier = partition["DeviceIdentifier"]
                info = _plist(["info", identifier])
                if not info.get("MountPoint"):
                    subprocess.run(["diskutil", "mount", identifier], check=True, capture_output=True)
                    info = _plist(["info", identifier])
                if info.get("MountPoint"):
                    return Path(info["MountPoint"])
    raise DiskError(f"no boot partition on {disk_identifier}")


def eject(disk_identifier: str) -> None:
    subprocess.run(["diskutil", "eject", f"/dev/{disk_identifier}"], check=True)


# MARK: - Image files

def decompress(xz_image: Path, target: Path) -> None:
    print(f"Writing {target}")
    with lzma.open(xz_image, "rb") as source, target.open("wb") as out:
        while chunk := source.read(4 << 20):
            out.write(chunk)


def attach_image(image: Path) -> str:
    """Attach a raw disk image, unmounted; its disk identifier."""
    output = subprocess.run(
        ["hdiutil", "attach", "-imagekey", "diskimage-class=CRawDiskImage", "-nomount", str(image)],
        capture_output=True, text=True, check=True,
    ).stdout
    whole = re.search(r"^/dev/(disk\d+)\s", output, re.MULTILINE)
    if not whole:
        raise DiskError(f"hdiutil gave no disk for {image}")
    return whole.group(1)


def detach_image(disk_identifier: str) -> None:
    subprocess.run(["hdiutil", "detach", f"/dev/{disk_identifier}"], check=True, capture_output=True)


def set_up_image(image: Path, configure: Callable[[Path], None]) -> None:
    """Attach the raw ``image``, let ``configure`` change its mounted boot
    partition, and detach it again — mounted once more in between: the
    first time macOS mounts the volume after files changed, it rewrites the
    FAT's free space hints (FSInfo). Done here, it isn't done to the card
    after it was written, and the card reads back as written."""
    disk = attach_image(image)
    try:
        configure(mount_boot(disk))
        subprocess.run(["diskutil", "unmountDisk", f"/dev/{disk}"], check=True, capture_output=True)
        mount_boot(disk)
    finally:
        detach_image(disk)
