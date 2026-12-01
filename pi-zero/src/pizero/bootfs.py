"""The boot partition of a freshly written Raspberry Pi OS: what is put on
it so the Pi comes up on the Wi-Fi with SSH, and sets the bridge up."""

import shutil
from pathlib import Path

from .cloudinit import BRIDGE_DIRECTORY, PiSettings, network_config, user_data, with_regulatory_domain


class BootError(Exception):
    pass


def configure(boot: Path, settings: PiSettings, bridge_binary: Path | None) -> None:
    """Write the cloud-init files, the Wi-Fi country on the kernel command
    line, the SSH switch, and the bridge, onto the mounted partition."""
    if not (boot / "cmdline.txt").exists() or not (boot / "config.txt").exists():
        raise BootError(f"{boot} isn't a Raspberry Pi OS boot partition (no cmdline.txt/config.txt)")
    if settings.with_bridge and bridge_binary is None:
        raise BootError("no bridge binary to put on the card")

    (boot / "user-data").write_text(user_data(settings), encoding="utf-8")
    (boot / "network-config").write_text(network_config(settings), encoding="utf-8")

    cmdline = boot / "cmdline.txt"
    cmdline.write_text(with_regulatory_domain(cmdline.read_text(encoding="utf-8"), settings.country), encoding="utf-8")

    # The older switch for SSH, still honoured: belt and braces with
    # cloud-init's enable_ssh.
    (boot / "ssh").touch()

    # macOS writes its file event log onto every FAT volume it mounts, and
    # it mounts the card by itself as soon as the image is on it: the card
    # would no longer be what was written, and the read-back would fail.
    # With these, macOS leaves the volume's bytes alone.
    (boot / ".fseventsd").mkdir(exist_ok=True)
    (boot / ".fseventsd" / "no_log").touch()
    (boot / ".metadata_never_index").touch()

    if settings.with_bridge and bridge_binary is not None:
        directory = boot / BRIDGE_DIRECTORY
        directory.mkdir(exist_ok=True)
        shutil.copyfile(bridge_binary, directory / "padbridge")

    print(f"Configured {boot}: {settings.hostname}, Wi-Fi {settings.wifi.ssid!r} ({settings.country}), user {settings.login.user}"
          + (", pad bridge" if settings.with_bridge else ""))
