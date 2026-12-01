"""Writing the card in another Linux machine's card slot over SSH — a
Raspberry Pi 3 running from USB, say — for when this Mac has no card reader.

The image is made and set up here, then streamed compressed over SSH into
``dd`` there, and read back there to check it. The other machine needs
``sudo`` without a password (what ``pi-zero flash`` gives its user).
"""

import hashlib
import re
import subprocess
import sys
import zlib
from pathlib import Path

from .disks import BLOCK, DiskError

_DEVICE = re.compile(r"^/dev/[A-Za-z0-9]+$")


def _ssh(host: str, command: str) -> str:
    result = subprocess.run(["ssh", host, command], capture_output=True, text=True)
    if result.returncode != 0:
        raise DiskError(f"{host}: `{command}` failed: {result.stderr.strip() or result.returncode}")
    return result.stdout


def is_root_disk(device: str, root_source: str) -> bool:
    """Whether ``device`` holds the running system: /dev/sda for /dev/sda2,
    /dev/mmcblk0 for /dev/mmcblk0p2."""
    root_source = root_source.strip()
    return root_source == device or (root_source.startswith(device) and root_source[len(device):].lstrip("p").isdigit())


def choose_device(host: str, device: str, assume_yes: bool) -> None:
    """Check ``device`` on ``host`` can be written — a disk, not the one the
    system runs from — and have it confirmed, since all on it is erased."""
    if not _DEVICE.match(device):
        raise DiskError(f"{device}: not a device name like /dev/mmcblk0")
    if is_root_disk(device, _ssh(host, "findmnt -n -o SOURCE /")):
        raise DiskError(f"{device} is the disk {host} runs from")
    description = _ssh(host, f"lsblk -d -n -o NAME,SIZE,MODEL,TRAN {device}").strip()
    if not description:
        raise DiskError(f"{host} has no {device}: is the card in?")
    if not assume_yes:
        print(f"Everything on {host}:{device} ({description}) will be erased.")
        if input(f"Type {device} to go on: ").strip() != device:
            raise DiskError("stopped: nothing was written")


_NO_AUTOMOUNT_RULE = "/run/udev/rules.d/99-pi-zero-no-automount.rules"


def no_automount_rule(device: str) -> str:
    """A udev rule that keeps a desktop (udisks) from mounting ``device`` or
    its partitions: mounting changes them — ext4 records every mount — so
    the card would no longer read back as written."""
    return f'KERNEL=="{device.removeprefix("/dev/")}*", ENV{{UDISKS_AUTO}}="0"'


def write(image: Path, host: str, device: str, verify: bool = True) -> None:
    """Write the raw ``image`` onto ``device`` on ``host``."""
    if not _DEVICE.match(device):
        raise DiskError(f"{device}: not a device name like /dev/mmcblk0")
    # The new partitions show up as soon as the image is on the card, and a
    # desktop would mount them: not while it is written and checked. The
    # rule is in /run, so it is gone after a restart anyway.
    _ssh(host, f"sudo -n mkdir -p /run/udev/rules.d && printf '%s\\n' '{no_automount_rule(device)}' | sudo -n tee {_NO_AUTOMOUNT_RULE} >/dev/null"
               " && sudo -n udevadm control --reload")
    try:
        _write(image, host, device, verify)
    finally:
        _ssh(host, f"sudo -n rm -f {_NO_AUTOMOUNT_RULE} && sudo -n udevadm control --reload")


def _write(image: Path, host: str, device: str, verify: bool) -> None:
    # A desktop mounts a card as it goes in: let go of it first.
    _ssh(host, f"for part in $(lsblk -ln -o PATH {device} | tail -n +2); do sudo -n umount $part 2>/dev/null; done; true")

    size = image.stat().st_size
    digest = hashlib.sha256()
    compressor = zlib.compressobj(1, wbits=31)  # gzip, fast: the link is the slow part
    print(f"Writing {host}:{device}", file=sys.stderr)
    writer = subprocess.Popen(
        ["ssh", host, f"gzip -dc | sudo -n dd of={device} bs=4M conv=fsync status=none"],
        stdin=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    assert writer.stdin is not None
    sent = 0
    try:
        with image.open("rb") as source:
            while chunk := source.read(BLOCK):
                digest.update(chunk)
                writer.stdin.write(compressor.compress(chunk))
                sent += len(chunk)
                print(f"\r  {sent * 100 // size:3d}%  {sent >> 20} / {size >> 20} MB", end="", file=sys.stderr)
        writer.stdin.write(compressor.flush())
        writer.stdin.close()
    except BrokenPipeError:
        pass
    print(file=sys.stderr)
    error = writer.stderr.read().decode() if writer.stderr else ""
    if writer.wait() != 0:
        raise DiskError(f"writing on {host} failed: {error.strip()}")

    if verify:
        print(f"Reading it back on {host} to check it", file=sys.stderr)
        line = _ssh(host, f"sudo -n head -c {size} {device} | sha256sum")
        if line.split()[0] != digest.hexdigest():
            raise DiskError(f"{host}:{device} didn't take the image: what was read back differs")
        print("  it matches", file=sys.stderr)
    _ssh(host, "sync")
