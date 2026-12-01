"""What goes on the card besides the OS: Wi-Fi, the login, where the Pi is.

``wifi.txt`` and ``login.txt`` sit next to this project (both ignored by
git). Each is two non-empty lines: the network's name and its password;
the user name and its password.
"""

import getpass
import platform
import re
import subprocess
from dataclasses import dataclass
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
WIFI_FILE = PROJECT / "wifi.txt"
LOGIN_FILE = PROJECT / "login.txt"


class SettingsError(Exception):
    pass


@dataclass(frozen=True)
class WiFi:
    ssid: str
    password: str


@dataclass(frozen=True)
class Login:
    user: str
    password: str


def _two_lines(path: Path, what: str) -> tuple[str, str]:
    lines = [line.strip() for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]
    if len(lines) < 2:
        raise SettingsError(f"{path} needs two lines: {what}")
    return lines[0], lines[1]


def read_wifi(path: Path = WIFI_FILE) -> WiFi:
    if not path.exists():
        raise SettingsError(f"no {path}: write the Wi-Fi name on its first line and the password on the second")
    ssid, password = _two_lines(path, "the Wi-Fi name, then its password")
    if not 8 <= len(password) <= 63:
        raise SettingsError(f"{path}: a WPA password is 8 to 63 characters")
    return WiFi(ssid, password)


def read_login(path: Path = LOGIN_FILE, default_user: str = "pi") -> Login:
    """The login from ``login.txt``, or asked for once at the terminal."""
    if path.exists():
        user, password = _two_lines(path, "the user name, then its password")
        return Login(user, password)
    print(f"The Pi's login (put it in {path.name} to skip this).")
    user = input(f"User [{default_user}]: ").strip() or default_user
    while True:
        password = getpass.getpass("Password: ")
        if len(password) < 4:
            print("At least 4 characters.")
            continue
        if getpass.getpass("Again: ") == password:
            return Login(user, password)
        print("They differ, again.")


def host_country() -> str | None:
    """The two-letter region this Mac is set to: the Wi-Fi regulatory domain."""
    if platform.system() != "Darwin":
        return None
    try:
        locale = subprocess.run(
            ["defaults", "read", "-g", "AppleLocale"], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return None
    return country_from_locale(locale)


def country_from_locale(locale: str) -> str | None:
    """``en_US@rg=dkzzzz`` → DK (the region override wins), ``da_DK`` → DK."""
    region = re.search(r"rg=([a-zA-Z]{2})", locale)
    if region:
        return region.group(1).upper()
    country = re.match(r"[a-z]{2,3}_([A-Z]{2})", locale)
    return country.group(1) if country else None


def host_timezone() -> str | None:
    """This computer's time zone, like ``Europe/Copenhagen``."""
    try:
        target = str(Path("/etc/localtime").readlink())
    except OSError:
        return None
    marker = "zoneinfo/"
    return target.split(marker, 1)[1] if marker in target else None


def ssh_public_keys() -> list[str]:
    """The public keys in ~/.ssh, to log in to the Pi without the password."""
    directory = Path.home() / ".ssh"
    if not directory.is_dir():
        return []
    return [path.read_text(encoding="utf-8").strip() for path in sorted(directory.glob("*.pub"))]
