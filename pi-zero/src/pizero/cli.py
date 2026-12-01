"""``uv run pi-zero …``: a Raspberry Pi Zero 2 W as a game controller.

    flash       Raspberry Pi OS onto an SD card, set up: Wi-Fi, SSH, the bridge —
                in this Mac's reader, or with --via in another Pi's card slot
    image       the same into an image file, for another flashing tool
    configure   set up a card already written (by Raspberry Pi Imager, say)
    deploy      build the bridge and install it on a running Pi over SSH
"""

import argparse
import platform
import subprocess
import sys
import tempfile
from pathlib import Path

from . import bootfs, bridge, disks, raspios, remote
from .cloudinit import PiSettings
from .settings import SettingsError, host_country, host_timezone, read_login, read_wifi, ssh_public_keys

DEFAULT_HOSTNAME = "nucleant-pad"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="pi-zero", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)

    def card_options(command: argparse.ArgumentParser) -> None:
        command.add_argument("--hostname", default=DEFAULT_HOSTNAME, help=f"the Pi's name on the network (default {DEFAULT_HOSTNAME}, so {DEFAULT_HOSTNAME}.local)")
        command.add_argument("--country", help="Wi-Fi country, two letters (default: this Mac's region)")
        command.add_argument("--timezone", help="like Europe/Copenhagen (default: this Mac's)")
        command.add_argument("--user", default="pi", help="the login's user name when login.txt doesn't give one")
        command.add_argument("--ssh-key", action="append", type=Path, help="a public key file to log in with (default: ~/.ssh/*.pub)")
        command.add_argument("--no-bridge", action="store_true", help="just the OS, Wi-Fi and SSH")
        command.add_argument("--bridge", type=Path, help="a padbridge binary already built, instead of building it")

    flash = commands.add_parser("flash", help="write Raspberry Pi OS to an SD card and set it up")
    card_options(flash)
    flash.add_argument("--disk", help="the card, like disk4 (default: pick from the external disks)")
    flash.add_argument("--yes", action="store_true", help="don't ask before erasing the card")
    flash.add_argument("--no-verify", action="store_true", help="don't read the card back to check it")
    flash.add_argument("--via", metavar="USER@HOST", help="write the card in this Linux machine's slot over SSH (a Pi 3 running from USB, say)")
    flash.add_argument("--device", default="/dev/mmcblk0", help="with --via: the card there (default /dev/mmcblk0, a Pi's own slot)")
    os_image_options(flash)

    image = commands.add_parser("image", help="write a ready-to-flash image file")
    card_options(image)
    image.add_argument("output", type=Path, help="the .img file to write")
    os_image_options(image)

    configure = commands.add_parser("configure", help="set up a card already written with Raspberry Pi OS")
    card_options(configure)
    configure.add_argument("boot", type=Path, nargs="?", default=Path("/Volumes/bootfs"), help="its boot partition (default /Volumes/bootfs)")

    deploy = commands.add_parser("deploy", help="build the bridge and install it on a running Pi")
    deploy.add_argument("--host", default=f"{DEFAULT_HOSTNAME}.local")
    deploy.add_argument("--user", default="pi")
    deploy.add_argument("--bridge", type=Path, help="a padbridge binary already built, instead of building it")

    arguments = parser.parse_args(argv)
    try:
        if arguments.command == "deploy":
            binary = arguments.bridge or bridge.build()
            bridge.deploy(binary, arguments.host, arguments.user)
            return 0

        if platform.system() != "Darwin" and arguments.command in ("flash", "image"):
            print("Writing cards and images is done with macOS's diskutil/hdiutil; on this system write the image with "
                  "another tool and use `pi-zero configure`.", file=sys.stderr)
            return 1

        settings = pi_settings(arguments)
        binary = None
        if settings.with_bridge:
            binary = arguments.bridge or bridge.build()

        if arguments.command == "configure":
            bootfs.configure(arguments.boot, settings, binary)
        elif arguments.command == "flash" and arguments.via:
            os_image = chosen_os_image(arguments)
            remote.choose_device(arguments.via, arguments.device, arguments.yes)
            with tempfile.TemporaryDirectory() as directory:
                card_image = Path(directory) / "card.img"
                disks.decompress(os_image, card_image)
                disks.set_up_image(card_image, lambda boot: bootfs.configure(boot, settings, binary))
                remote.write(card_image, arguments.via, arguments.device, verify=not arguments.no_verify)
            print(f"Done. Put the card in the Pi Zero; after its first boot (a few minutes): ssh {settings.login.user}@{settings.hostname}.local")
        elif arguments.command == "flash":
            os_image = chosen_os_image(arguments)
            card = disks.choose_card(arguments.disk, arguments.yes)
            # Set up first, then written and read back: the card is checked
            # as it will boot, and nothing writes to it after the check.
            with tempfile.TemporaryDirectory() as directory:
                card_image = Path(directory) / "card.img"
                disks.decompress(os_image, card_image)
                disks.set_up_image(card_image, lambda boot: bootfs.configure(boot, settings, binary))
                disks.write_image(card_image, card, verify=not arguments.no_verify)
            disks.eject(card.identifier)
            print(f"Done. Put the card in the Pi; after its first boot (a few minutes): ssh {settings.login.user}@{settings.hostname}.local")
        elif arguments.command == "image":
            os_image = chosen_os_image(arguments)
            disks.decompress(os_image, arguments.output)
            disks.set_up_image(arguments.output, lambda boot: bootfs.configure(boot, settings, binary))
            print(f"Done: {arguments.output}")
        return 0
    except (SettingsError, disks.DiskError, raspios.DownloadError, bridge.BuildError, bootfs.BootError) as error:
        print(f"pi-zero: {error}", file=sys.stderr)
        return 1
    except subprocess.CalledProcessError as error:
        command = " ".join(str(part) for part in error.cmd)
        print(f"pi-zero: `{command}` failed ({error.returncode})", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("\nstopped", file=sys.stderr)
        return 130


def os_image_options(command: argparse.ArgumentParser) -> None:
    source = command.add_mutually_exclusive_group()
    source.add_argument("--image", type=Path, help="a Raspberry Pi OS .img.xz already downloaded (the desktop one, say)")
    source.add_argument("--image-url", help="a Raspberry Pi OS .img.xz to download (default: the newest Lite 64-bit)")


def chosen_os_image(arguments: argparse.Namespace) -> Path:
    """The image to write: the file given, or the one downloaded."""
    if arguments.image:
        image = arguments.image.expanduser()
        if not image.is_file() or not image.name.endswith(".img.xz"):
            raise SettingsError(f"{image}: not a .img.xz file")
        return image
    return raspios.image(arguments.image_url)


def pi_settings(arguments: argparse.Namespace) -> PiSettings:
    country = (arguments.country or host_country() or "").upper()
    if len(country) != 2 or not country.isalpha():
        raise SettingsError("the Wi-Fi country is needed: --country DK (two letters)")
    if arguments.ssh_key:
        keys = [path.read_text(encoding="utf-8").strip() for path in arguments.ssh_key]
    else:
        keys = ssh_public_keys()
    return PiSettings(
        hostname=arguments.hostname,
        login=read_login(default_user=arguments.user),
        wifi=read_wifi(),
        country=country,
        timezone=arguments.timezone or host_timezone(),
        ssh_keys=keys,
        with_bridge=not arguments.no_bridge,
    )


if __name__ == "__main__":
    sys.exit(main())
