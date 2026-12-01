"""The pad bridge: built for the Pi from the PadBridge Swift package, put
on the card, or sent to a Pi that is already running."""

import shutil
import subprocess
from pathlib import Path

from .settings import PROJECT

PACKAGE = PROJECT / "PadBridge"
SWIFT_SDK = "aarch64-swift-linux-musl"


class BuildError(Exception):
    pass


def _swift() -> list[str]:
    # swiftly's toolchain: the one the Static Linux SDK is installed for.
    return ["swiftly", "run", "swift"] if shutil.which("swiftly") else ["swift"]


def build_arguments() -> list[str]:
    return ["build", "-c", "release", "--swift-sdk", SWIFT_SDK, "--product", "padbridge", "--package-path", str(PACKAGE)]


def build() -> Path:
    """Cross-compile padbridge for the Pi (aarch64 Linux, static); the binary."""
    print("Building padbridge for the Pi")
    result = subprocess.run([*_swift(), *build_arguments()])
    if result.returncode != 0:
        raise BuildError(
            "padbridge didn't build. It needs the Swift Static Linux SDK for the toolchain in use: "
            f"`swiftly run swift sdk list` should show one with {SWIFT_SDK}."
        )
    bin_path = subprocess.run(
        [*_swift(), *build_arguments(), "--show-bin-path"], capture_output=True, text=True, check=True
    ).stdout.strip().splitlines()[-1]
    binary = Path(bin_path) / "padbridge"
    if not binary.exists():
        raise BuildError(f"no binary at {binary}")
    return binary


def deploy(binary: Path, host: str, user: str) -> None:
    """Copy the binary to a running Pi over SSH and (re)install it there."""
    target = f"{user}@{host}"
    subprocess.run(["scp", str(binary), f"{target}:/tmp/padbridge"], check=True)
    subprocess.run(
        ["ssh", "-t", target, "sudo install -m 0755 /tmp/padbridge /usr/local/bin/padbridge && sudo /usr/local/bin/padbridge install"],
        check=True,
    )
