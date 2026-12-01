"""The cloud-init files Raspberry Pi OS reads from its boot partition on
first boot: ``user-data`` (the user, SSH, the host name, what to run) and
``network-config`` (Wi-Fi).

Written as text: JSON strings are valid YAML double-quoted strings, so
every value that comes from outside goes through ``json.dumps``.
"""

import json
from dataclasses import dataclass, field

from .settings import Login, WiFi
from .sha512crypt import sha512_crypt

# Where the boot partition is on the running Pi.
BOOT = "/boot/firmware"
# Where the bridge's binary is on the boot partition.
BRIDGE_DIRECTORY = "padbridge"

# The groups Raspberry Pi Imager gives the first user.
GROUPS = "users,adm,dialout,audio,netdev,video,plugdev,cdrom,games,input,gpio,spi,i2c,render,sudo,bluetooth"


@dataclass
class PiSettings:
    hostname: str
    login: Login
    wifi: WiFi
    country: str
    timezone: str | None = None
    ssh_keys: list[str] = field(default_factory=list)
    with_bridge: bool = True


def _q(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def user_data(settings: PiSettings, password_hash: str | None = None) -> str:
    password_hash = password_hash or sha512_crypt(settings.login.password)
    lines = [
        "#cloud-config",
        f"hostname: {_q(settings.hostname)}",
        "manage_etc_hosts: true",
    ]
    if settings.timezone:
        lines.append(f"timezone: {_q(settings.timezone)}")
    lines += [
        "users:",
        f"  - name: {_q(settings.login.user)}",
        f"    groups: {_q(GROUPS)}",
        "    shell: /bin/bash",
        "    lock_passwd: false",
        f"    passwd: {_q(password_hash)}",
        "    sudo: ALL=(ALL) NOPASSWD:ALL",
    ]
    if settings.ssh_keys:
        lines.append("    ssh_authorized_keys:")
        lines += [f"      - {_q(key)}" for key in settings.ssh_keys]
    lines += [
        "enable_ssh: true",
        "ssh_pwauth: true",
        "runcmd:",
        # The Wi-Fi country, which also lifts the radio's block.
        f"  - [raspi-config, nonint, do_wifi_country, {_q(settings.country)}]",
    ]
    if settings.with_bridge:
        lines += [
            f"  - [install, -m, \"0755\", {BOOT}/{BRIDGE_DIRECTORY}/padbridge, /usr/local/bin/padbridge]",
            "  - [/usr/local/bin/padbridge, install]",
        ]
    return "\n".join(lines) + "\n"


def network_config(settings: PiSettings) -> str:
    return "\n".join([
        "network:",
        "  version: 2",
        "  wifis:",
        "    renderer: NetworkManager",
        "    wlan0:",
        "      dhcp4: true",
        f"      regulatory-domain: {_q(settings.country)}",
        "      access-points:",
        f"        {_q(settings.wifi.ssid)}:",
        f"          password: {_q(settings.wifi.password)}",
        "      optional: true",
    ]) + "\n"


def with_regulatory_domain(cmdline: str, country: str) -> str:
    """``cmdline.txt`` with the Wi-Fi regulatory domain set, as Imager does:
    one line, the parameter replaced if it is there."""
    parameter = "cfg80211.ieee80211_regdom="
    words = [word for word in cmdline.split() if not word.startswith(parameter)]
    words.append(parameter + country)
    return " ".join(words) + "\n"
