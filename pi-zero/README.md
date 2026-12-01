# Pi Zero game controller

A Raspberry Pi Zero 2 W that is a game controller for iPhone, iPad and Mac. A PS3 controller connects to the Pi over Bluetooth; the Pi shows itself to the phone as a **DualShock 4** — "Wireless Controller" — and relays the PS3 controller's buttons, sticks and triggers to it, and the phone's rumble and player light back.

```
PS3 controller ──Bluetooth──▶ Pi Zero 2 W (padbridge) ──Bluetooth, as a DualShock 4──▶ iPhone / iPad / Mac
```

- `PadBridge/` — the bridge, in Swift: a daemon for Linux/BlueZ, built on the Mac for the Pi with the Swift Static Linux SDK.
- `src/pizero/` — the SD card tool, in Python: Raspberry Pi OS Lite, Wi-Fi, SSH and the bridge on a card in one go.

## What you need

- A Raspberry Pi Zero 2 W and a microSD card.
- A micro-USB OTG cable, once, to pair the PS3 controller with the Pi.
- On the Mac: [uv](https://docs.astral.sh/uv/), and the Swift Static Linux SDK for the toolchain in use (`swift sdk list` shows it), see [swift.org/install](https://www.swift.org/install/macos/).
- `wifi.txt` next to this README: the Wi-Fi name on the first line, its password on the second. It stays out of git.
- Optionally `login.txt`, the same way: the Pi's user name, then its password. Without it the tool asks.

## Make the card

```sh
uv run pi-zero flash
```

Downloads the newest Raspberry Pi OS Lite (64-bit) once (checked against its SHA-256, kept in `.cache/`), builds the bridge, asks which card to erase, writes it, and sets it up:

- user `pi` (or the one in `login.txt`), the password stored hashed;
- SSH on, with your `~/.ssh/*.pub` keys if you have any;
- the Wi-Fi from `wifi.txt`, its country from this Mac's region (`--country DK` to choose);
- host name `nucleant-pad` (`--hostname`), time zone from this Mac;
- the bridge installed on first boot.

Other ways:

| | |
|---|---|
| `uv run pi-zero image card.img` | the same into an image file, for another flashing tool |
| `uv run pi-zero configure` | set up a card already written with Raspberry Pi OS (by Raspberry Pi Imager, say), mounted at `/Volumes/bootfs` |
| `--no-bridge` | just the OS, Wi-Fi and SSH |
| `--image ~/Downloads/…img.xz` | an image already downloaded — the desktop one for a Pi 3, say — instead of the newest Lite |

`flash` reads the card back after writing it and stops if it doesn't match (`--no-verify` skips that).

### No card reader on the Mac

Write the card in another Pi's slot instead — a Pi 3 running from a USB drive:

```sh
uv run pi-zero flash --via pi@pi3.local            # the card in the Pi 3's slot: /dev/mmcblk0
```

The image is made and set up on the Mac, streamed over SSH into the card there, and read back there to check it; meanwhile the Pi's desktop is kept from mounting the card. Put the card in after the Pi 3 has started: with a card in at power-on it starts from the card. The user on that Pi needs `sudo` without a password, which a Pi set up with `pi-zero flash` has, and is best logged in to with a key (`ssh-copy-id pi@pi3.local`) — otherwise SSH asks for the password at every step.

## First boot

Put the card in the Pi and power it. After a few minutes:

```sh
ssh pi@nucleant-pad.local
journalctl -u padbridge -f
```

## Pair the PS3 controller (once)

Plug the PS3 controller into the Pi's USB data port (the one marked USB, through the OTG cable). The log says `PS3 controller paired over USB`. Unplug it and press PS: it connects to the Pi, its LEDs light.

## Pair the phone

Until a phone has paired, the Pi is in pairing mode: on the phone, Settings › Bluetooth › **Wireless Controller**. Games and NucleantUI apps then see a DualShock 4.

To pair another phone later: hold **PS + Select** on the PS3 controller for three seconds (all four LEDs light), or run `sudo padbridge pair` on the Pi. Pairing mode lasts two minutes. Only one phone at a time; unpairing it on the phone puts the Pi back in pairing mode.

When the PS3 controller connects and the phone isn't connected, the Pi connects back to the phone it had.

## The buttons

| PS3 controller | The phone sees (DualShock 4) |
|---|---|
| Cross, Circle, Square, Triangle, d-pad, L1/R1, L3/R3 | the same |
| L2, R2 | the same, with how far they are pressed |
| Select | Share |
| Start | Options |
| PS | PS |

The phone's rumble runs the PS3 controller's motors. The light bar colour the phone gives a player lights that player's LED (blue 1, red 2, green 3, pink 4). The PS3 controller's motion isn't relayed: the phone sees a controller lying still.

## Update the bridge

```sh
uv run pi-zero deploy            # nucleant-pad.local, user pi
```

builds it, copies it over SSH and runs `sudo padbridge install` there, which also restarts it.

## How it works

`padbridge` owns both HID channels (L2CAP PSM 0x11 and 0x13). bluetoothd runs without its `input`, `sixaxis` and `hostname` plugins so they leave those to it, and serves the SDP record the bridge registers: a DualShock 4's, with its report descriptor; `main.conf` gives the Pi a DualShock 4's name, class and Device ID (Sony 054C:09CC). A device that connects without ever pairing is the PS3 controller — they never pair — and gets its reports switched on; a device that paired is the phone. The phone gets DualShock 4 reports — the short one until it reads the calibration, then the full one with its CRC — and its feature requests are answered with a real controller's calibration and firmware reports.

`padbridge install` writes `/etc/bluetooth/main.conf`, `/etc/systemd/system/bluetooth.service.d/padbridge.conf` and `/etc/systemd/system/padbridge.service`. What it remembers — the phone, the PS3 controllers — is in `/var/lib/padbridge/memory`.

## Tests

```sh
uv run pytest                                   # the SD card tool
cd PadBridge && swift test                      # the bridge's logic, on the Mac
```
