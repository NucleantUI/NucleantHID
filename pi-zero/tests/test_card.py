"""The SD card tool: its settings, the cloud-init files and the boot
partition it writes, and the macOS disk listing it reads."""

import subprocess
import sys
from pathlib import Path

import pytest
import yaml

from pizero import bootfs, cloudinit, disks, raspios, settings
from pizero.cloudinit import PiSettings
from pizero.settings import Login, SettingsError, WiFi
from pizero.sha512crypt import sha512_crypt


@pytest.fixture
def pi() -> PiSettings:
    return PiSettings(
        hostname="nucleant-pad",
        login=Login("pi", "hunter22"),
        wifi=WiFi('My "Net"-Work.5G', "pass: with # odd chars"),
        country="DK",
        timezone="Europe/Copenhagen",
        ssh_keys=["ssh-ed25519 AAAAC3Nza me@mac"],
    )


# MARK: - Settings

def test_wifi_file_is_two_lines_with_blanks_between(tmp_path: Path) -> None:
    path = tmp_path / "wifi.txt"
    path.write_text("Home-Net.5G\n\nsecret-password\n\n")
    assert settings.read_wifi(path) == WiFi("Home-Net.5G", "secret-password")


def test_wifi_file_needs_a_wpa_password(tmp_path: Path) -> None:
    path = tmp_path / "wifi.txt"
    path.write_text("Home\nshort\n")
    with pytest.raises(SettingsError):
        settings.read_wifi(path)
    with pytest.raises(SettingsError):
        settings.read_wifi(tmp_path / "missing.txt")


def test_login_file(tmp_path: Path) -> None:
    path = tmp_path / "login.txt"
    path.write_text("gamer\n\nhunter22\n")
    assert settings.read_login(path) == Login("gamer", "hunter22")


@pytest.mark.parametrize("locale, country", [
    ("en_US@rg=dkzzzz", "DK"),
    ("da_DK", "DK"),
    ("en_GB", "GB"),
    ("en", None),
])
def test_country_from_locale(locale: str, country: str | None) -> None:
    assert settings.country_from_locale(locale) == country


# MARK: - Password hash

def test_sha512_crypt_matches_the_specification() -> None:
    assert sha512_crypt("Hello world!", "saltstring") == (
        "$6$saltstring$svn8UoSVapNtMuq1ukKS4tPQd8iKwSMHWjl/O817G3uBnIFNjnQJuesI68u4OTLiBFdcbYEdFCoEOfaS35inz1"
    )
    assert sha512_crypt("Hello world!", "saltstringsaltstring", rounds=10000) == (
        "$6$rounds=10000$saltstringsaltst$OW1/O6BYHV6BcXZu8QVeXbDWra3Oeqh0sbHbbMCVNSnCM/UrjmM0Dp8vOuZeHBy/YTBmSK6H9qs/y3RnOaw5v."
    )


def test_sha512_crypt_salts_randomly() -> None:
    first, second = sha512_crypt("same"), sha512_crypt("same")
    assert first != second
    assert first.startswith("$6$") and len(first.split("$")[2]) == 16


# MARK: - cloud-init

def test_user_data_is_cloud_config_with_the_user_ssh_and_the_bridge(pi: PiSettings) -> None:
    text = cloudinit.user_data(pi, password_hash="$6$salt$hash")
    assert text.startswith("#cloud-config\n")
    data = yaml.safe_load(text)
    assert data["hostname"] == "nucleant-pad"
    assert data["timezone"] == "Europe/Copenhagen"
    user = data["users"][0]
    assert user["name"] == "pi"
    assert user["passwd"] == "$6$salt$hash"
    assert user["lock_passwd"] is False
    assert user["ssh_authorized_keys"] == ["ssh-ed25519 AAAAC3Nza me@mac"]
    assert "bluetooth" in user["groups"].split(",")
    assert data["enable_ssh"] is True
    assert data["runcmd"] == [
        ["raspi-config", "nonint", "do_wifi_country", "DK"],
        ["install", "-m", "0755", "/boot/firmware/padbridge/padbridge", "/usr/local/bin/padbridge"],
        ["/usr/local/bin/padbridge", "install"],
    ]


def test_user_data_without_the_bridge(pi: PiSettings) -> None:
    pi.with_bridge = False
    data = yaml.safe_load(cloudinit.user_data(pi, password_hash="x"))
    assert data["runcmd"] == [["raspi-config", "nonint", "do_wifi_country", "DK"]]


def test_user_data_never_holds_the_plain_password(pi: PiSettings) -> None:
    assert "hunter22" not in cloudinit.user_data(pi)


def test_network_config_keeps_odd_names_and_passwords_intact(pi: PiSettings) -> None:
    data = yaml.safe_load(cloudinit.network_config(pi))
    wlan = data["network"]["wifis"]["wlan0"]
    assert data["network"]["version"] == 2
    assert wlan["regulatory-domain"] == "DK"
    assert wlan["access-points"] == {'My "Net"-Work.5G': {"password": "pass: with # odd chars"}}


def test_regulatory_domain_on_the_kernel_command_line() -> None:
    line = "console=serial0,115200 root=PARTUUID=abc-02 rootwait cfg80211.ieee80211_regdom=GB\n"
    assert cloudinit.with_regulatory_domain(line, "DK") == (
        "console=serial0,115200 root=PARTUUID=abc-02 rootwait cfg80211.ieee80211_regdom=DK\n"
    )


# MARK: - The boot partition

def boot_partition(tmp_path: Path) -> Path:
    boot = tmp_path / "bootfs"
    boot.mkdir()
    (boot / "cmdline.txt").write_text("console=tty1 root=PARTUUID=abc-02 rootwait\n")
    (boot / "config.txt").write_text("arm_64bit=1\n")
    (boot / "meta-data").write_text("instance-id: rpios\n")
    return boot


def test_configure_writes_everything_the_first_boot_reads(tmp_path: Path, pi: PiSettings) -> None:
    boot = boot_partition(tmp_path)
    binary = tmp_path / "padbridge"
    binary.write_bytes(b"\x7fELF")
    bootfs.configure(boot, pi, binary)
    assert (boot / "user-data").read_text().startswith("#cloud-config")
    assert "regulatory-domain" in (boot / "network-config").read_text()
    assert (boot / "cmdline.txt").read_text() == "console=tty1 root=PARTUUID=abc-02 rootwait cfg80211.ieee80211_regdom=DK\n"
    assert (boot / "ssh").exists()
    assert (boot / "padbridge" / "padbridge").read_bytes() == b"\x7fELF"
    # What keeps macOS from writing to it.
    assert (boot / ".fseventsd" / "no_log").exists()
    assert (boot / ".metadata_never_index").exists()
    # The image's own meta-data is left alone.
    assert (boot / "meta-data").read_text() == "instance-id: rpios\n"


@pytest.mark.skipif(sys.platform != "darwin", reason="macOS mounting a FAT volume")
def test_a_set_up_image_stays_as_written_when_macos_mounts_the_card(tmp_path: Path, pi: PiSettings) -> None:
    # A raw image with a FAT32 partition, like Raspberry Pi OS's bootfs.
    subprocess.run(["hdiutil", "create", "-quiet", "-size", "128m", "-layout", "MBRSPUD", "-fs", "MS-DOS FAT32",
                    "-volname", "BOOTFS", str(tmp_path / "fat.dmg")], check=True)
    subprocess.run(["hdiutil", "convert", "-quiet", str(tmp_path / "fat.dmg"), "-format", "UDTO",
                    "-o", str(tmp_path / "card")], check=True)
    image = tmp_path / "card.cdr"
    binary = tmp_path / "padbridge"
    binary.write_bytes(b"\x7fELF")

    def configure(boot: Path) -> None:
        (boot / "cmdline.txt").write_text("console=tty1 root=PARTUUID=abc-02 rootwait\n")
        (boot / "config.txt").write_text("arm_64bit=1\n")
        bootfs.configure(boot, pi, binary)

    disks.set_up_image(image, configure)
    written = image.read_bytes()

    # What happens to the card between writing it and reading it back:
    # macOS mounts the new boot partition by itself.
    disk = disks.attach_image(image)
    try:
        boot = disks.mount_boot(disk)
        assert (boot / "user-data").read_text().startswith("#cloud-config")
        subprocess.run(["diskutil", "unmountDisk", f"/dev/{disk}"], check=True, capture_output=True)
    finally:
        disks.detach_image(disk)
    assert image.read_bytes() == written


def test_configure_refuses_what_isnt_a_boot_partition(tmp_path: Path, pi: PiSettings) -> None:
    with pytest.raises(bootfs.BootError):
        bootfs.configure(tmp_path, pi, None)
    with pytest.raises(bootfs.BootError):
        bootfs.configure(boot_partition(tmp_path), pi, None)


# MARK: - Disks and downloads

def test_disk_from_diskutil_info() -> None:
    disk = disks.disk_from_info({
        "DeviceIdentifier": "disk4", "TotalSize": 31_914_983_424, "MediaName": "SD Card Reader",
        "BusProtocol": "USB", "Internal": False, "RemovableMedia": True,
    })
    assert disk.raw_device == "/dev/rdisk4"
    assert not disk.internal and disk.removable
    assert str(disk) == "disk4: 31.9 GB, SD Card Reader (USB)"


def test_sha256_file() -> None:
    digest = "acff736ca7945e3b305f07cda4abdb870910e12634991da69783611756e381b3"
    assert raspios.parse_sha256(f"{digest}  2026-12-01-raspios-trixie-arm64-lite.img.xz\n",
                                "2026-12-01-raspios-trixie-arm64-lite.img.xz") == digest
    with pytest.raises(raspios.DownloadError):
        raspios.parse_sha256(f"{digest}  other.img.xz\n", "this.img.xz")


# MARK: - Writing and checking

def test_read_back_hashes_only_what_was_written() -> None:
    import hashlib
    import io
    written = b"raspberry" * 100_000
    # A drive is read in whole blocks: more comes back than was written.
    stream = io.BytesIO(written + b"\0" * 4096)
    assert disks.sha256_prefix(stream, len(written)) == hashlib.sha256(written).hexdigest()


def test_read_back_that_ends_early_doesnt_match() -> None:
    import hashlib
    import io
    written = b"x" * 1000
    assert disks.sha256_prefix(io.BytesIO(written[:500]), len(written)) != hashlib.sha256(written).hexdigest()


def test_a_downloaded_image_is_taken_as_it_is(tmp_path: Path) -> None:
    import argparse
    from pizero import cli
    image = tmp_path / "2026-12-01-raspios-trixie-arm64-full.img.xz"
    image.write_bytes(b"\xfd7zXZ")
    assert cli.chosen_os_image(argparse.Namespace(image=image, image_url=None)) == image
    with pytest.raises(SettingsError):
        cli.chosen_os_image(argparse.Namespace(image=tmp_path / "missing.img.xz", image_url=None))
    other = tmp_path / "notes.txt"
    other.write_text("x")
    with pytest.raises(SettingsError):
        cli.chosen_os_image(argparse.Namespace(image=other, image_url=None))


def test_image_and_image_url_are_one_or_the_other() -> None:
    from pizero import cli
    with pytest.raises(SystemExit):
        cli.main(["flash", "--image", "a.img.xz", "--image-url", "https://example.com/b.img.xz"])


# MARK: - Writing over SSH

@pytest.mark.parametrize("device, root, running", [
    ("/dev/sda", "/dev/sda2", True),
    ("/dev/mmcblk0", "/dev/mmcblk0p2", True),
    ("/dev/mmcblk0", "/dev/sda2\n", False),
    ("/dev/sda", "/dev/sdb1", False),
    ("/dev/sd", "/dev/sda2", False),
])
def test_the_disk_a_machine_runs_from_is_never_written(device: str, root: str, running: bool) -> None:
    from pizero import remote
    assert remote.is_root_disk(device, root) is running


def test_only_plain_device_names_reach_the_remote_shell() -> None:
    from pizero import remote
    with pytest.raises(disks.DiskError):
        remote.choose_device("pi@pi3.local", "/dev/mmcblk0; rm -rf /", assume_yes=True)
    with pytest.raises(disks.DiskError):
        remote.choose_device("pi@pi3.local", "mmcblk0", assume_yes=True)


def test_a_desktop_on_the_other_machine_leaves_the_card_and_its_partitions_alone() -> None:
    from pizero import remote
    assert remote.no_automount_rule("/dev/mmcblk0") == 'KERNEL=="mmcblk0*", ENV{UDISKS_AUTO}="0"'
    assert remote.no_automount_rule("/dev/sdb") == 'KERNEL=="sdb*", ENV{UDISKS_AUTO}="0"'


def test_what_is_streamed_is_gzip_the_other_end_can_read() -> None:
    import gzip
    import zlib
    data = b"\0" * (1 << 20) + b"raspberry" * 1000
    compressor = zlib.compressobj(1, wbits=31)
    stream = compressor.compress(data[:5000]) + compressor.compress(data[5000:]) + compressor.flush()
    assert gzip.decompress(stream) == data
    assert len(stream) < len(data) // 10
