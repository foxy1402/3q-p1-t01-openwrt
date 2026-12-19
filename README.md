# OpenWrt for the 3Q P1-T01

Community OpenWrt 24.10.0 port for the **3Q P1-T01** router
(Atheros AR9341 rev 3, 64 MB RAM, 8 MB SPI NOR, two interchangeable
Ethernet ports, internal USB 2.0 mini-PCIe WWAN slot).

The image is built from OpenWrt 24.10.0 (`r28427-6df0e3d02a`, Linux 6.6.73,
`ath79/generic`) and is intended to be installed permanently while keeping the
vendor U-Boot and the original NVRAM/calibration data.

It is set up to work out of the box: a secured Wi-Fi network and a cellular
uplink interface exist from the first boot, and the built-in modem is bound
and queried automatically.

> **Warning:** This is not an official OpenWrt build. Flashing the wrong
> partition can brick the router. Read the whole document before writing to
> flash. You are responsible for your own hardware.

---

## What's new in v1.2.0

- **Wi-Fi on at first boot.** After installation or a reset the radio is
  switched on with a network of its own: the name is `3Q-P1-T01-XXXX` (the
  last four digits of the router's Ethernet address) and it is protected by
  WPA2 with a random 12-character key, so the router works straight away and
  never broadcasts an open network by default. Upgrades keep the existing
  Wi-Fi settings as they are.
- **Cellular uplink included.** A `wwan` interface (protocol **Cellular
  modem**) is created on first boot, put in the `wan` firewall zone, and used
  after the wired uplink. Its APN is set to `auto`: the internet APN is looked
  up from the SIM's operator (a table of 1250+ operator/APN pairs is included).
  A SIM with a PIN can be unlocked in the interface settings.
- **Modems are bound automatically.** QMI modems the kernel does not know,
  including the built-in Longsung LM9105, are detected and bound at boot and
  when plugged in, so `/dev/cdc-wdm0` and the data interface appear on their
  own. The modem's serial (AT) ports keep working.
- **Patient, serialized modem access.** All QMI/MBIM queries take turns and
  have time limits; failed connection attempts pause for growing intervals
  (30 s doubling up to 5 min) instead of retrying continuously. The built-in
  modem is never asked to store a profile, and a modem that resets or is
  re-plugged is started again automatically.
- **Status in LuCI.** A **Status → Modem** page and a "Cellular modem" panel on
  the overview show operator, registration, signal, SIM state and APN.
- **Internet LED and watchdog.** `wan-watch` drives the green internet LED
  (on = internet reachable, blinking = link without internet, off = no link)
  and can switch traffic over to the cellular uplink when the wired uplink is
  up but has no internet (`/etc/config/wanwatch`).
- **First-boot defaults:** hostname `3Q-P1-T01`, firewall software flow
  offloading enabled, wired WAN metric 10 / cellular metric 50.

---

## Features

- Permanent OpenWrt installation using the vendor U-Boot boot flow.
- Dual-port **AutoWAN**: either external Ethernet jack can be the WAN, and the
  other becomes LAN. The daemon probes DHCP/PPPoE, persists the chosen roles in
  UCI, and falls back safely when no upstream is found.
- WWAN stack for common mini-PCIe cards: QMI, MBIM, NCM, ECM, RNDIS and
  Huawei-NCM kernel modules, plus `uqmi`, `umbim`, `comgt` and the matching
  LuCI protocol pages. The **Cellular modem** protocol selects the right one
  for the card that is present.
- Automatic binding and status reporting for the built-in LM9105 modem, and a
  complete set-up (interface, APN lookup, retry pauses, reconnection) that
  works for any supported replacement card too.
- `wan-watch` internet LED, connectivity checks and optional wired-to-cellular
  failover.
- zram swap tuned for 64 MB RAM: 48 MiB, LZ4, `vm.swappiness=100`,
  `vm.page-cluster=0`.
- ath79 fixes for this board: EHCI/USB PHY bring-up, GPIO/pinmux cleanup, and
  the vendor flash layout.
- 2.4 GHz Wi-Fi and the original LEDs are supported.
- Red **reset** button: a short press reboots, a 5 s hold restores factory
  defaults, and holding it while powering on enters failsafe mode.

---

## Hardware

| Item | Details |
|---|---|
| SoC | Atheros AR9341 rev 3 |
| RAM | 64 MB |
| Flash | 8 MB SPI NOR |
| Ethernet | 2 x 10/100 through an AR8229 switch |
| Wi-Fi | 2.4 GHz 802.11n |
| Buttons | Red reset/WPS button (GPIO 15); slide power switch (GPIO 19) |
| WWAN | Internal USB 2.0 mini-PCIe slot; original card is a 3Q LM9105 |
| Serial console | 115200 8N1, 3.3 V TTL |

The two Ethernet jacks are electrically identical. There is no fixed WAN or LAN
jack; AutoWAN decides which one is the internet source.

---

## Downloads

Get the images from the [Releases page](https://github.com/foxy1402/3q-p1-t01-openwrt/releases).

| File | Purpose |
|---|---|
| `openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin` | sysupgrade image for a router already running OpenWrt |
| `openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin` | TFTP-bootable initramfs for first install/recovery |
| `fwconcat0.bin` | First-install chunk for flash `0x050000` |
| `fwconcat1.bin` | First-install chunk for flash `0x590000` |
| `fwconcat2.bin` | First-install chunk for flash `0x690000` |
| `loader.bin` | First-install loader for flash `0x580000` |
| `SHA256SUMS.txt` | Checksums for all release files |

The sysupgrade image is **not** a standalone first-install image: it relies on
the OpenWrt loader already being present at `0x580000`. Use the four install
chunks for a first install or recovery.

### v1.2.0 checksums

| File | SHA256 |
|---|---|
| `openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin` | `4724af2604818d714ebed284a19ef9e6d46414242fe0472ec835bf74f87bd4a6` |
| `openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin` | `3945ee04b49e7d1450850d7c7205e782b4337fb2f58752e0697a26aaaf65ab99` |
| `fwconcat0.bin` | `6757c6826221082cea45ae7c42f8131507d7d4e29a4d100bc4b49560cdd6ceae` |
| `fwconcat1.bin` | `14c1f05c4f035fabaf08c253be1e3b48aad6c16bd275454fb1dffd5231310c4a` |
| `fwconcat2.bin` | `522acd0fbc1415184348320e134c24856a0f1fee4348aec1852eff0f8e1f3fd8` |
| `loader.bin` | `9436a973fa18c91d6cf41d0d99116d814b55c8587ea80ddae61f9380278b7c93` |

Verify a download with:

```sh
sha256sum -c SHA256SUMS.txt
```

The v1.1.0 images remain on the Releases page for reference.

---

## Flash layout

The vendor U-Boot always runs `bootm 0x9f580000` after its boot probe. The
OpenWrt loader therefore lives at flash `0x580000`, and the firmware is split
around it:

| Flash range | Size | Partition | Notes |
|---|---:|---|---|
| `0x000000-0x040000` | `0x040000` | `u-boot` | vendor U-Boot; **never write** |
| `0x040000-0x050000` | `0x010000` | `u-boot-env` | **never write** |
| `0x050000-0x580000` | `0x530000` | `fwconcat0` | first firmware chunk |
| `0x580000-0x590000` | `0x010000` | `loader` | OpenWrt `loader-okli` uImage |
| `0x590000-0x680000` | `0x0f0000` | `fwconcat1` | second firmware chunk |
| `0x680000-0x690000` | `0x010000` | `vendor-loader` | read-only hole; **never write** |
| `0x690000-0x7e0000` | `0x150000` | `fwconcat2` | third firmware chunk |
| `0x7e0000-0x7f0000` | `0x010000` | `nvram` | MACs and Wi-Fi calibration; **never write** |
| `0x7f0000-0x800000` | `0x010000` | `art` | blank on this board; **never write** |

The virtual `firmware` partition is the concatenation of `fwconcat0`,
`fwconcat1`, and `fwconcat2` (`0x770000` bytes). OpenWrt `sysupgrade` writes
this virtual partition and therefore leaves the loader at `0x580000` untouched.

**Never write to `u-boot`, `u-boot-env`, `vendor-loader`, `nvram`, or `art`.**
The original Wi-Fi MAC addresses and calibration data are in `nvram`; the
`art` partition is not the calibration source on this board.

---

## First installation

First installation currently requires a **3.3 V USB-TTL serial adapter**.

### 1. Connect the serial console

The board has a 4-hole UART header labelled `[?] TX RX GND`.

- Use a **3.3 V** USB-TTL adapter. Do not use 5 V.
- Connect board `TX` to adapter `RX`, board `RX` to adapter `TX`, and `GND` to `GND`.
- Do **not** connect the `[?]` pin; it is probably 3.3 V and is not needed.
- Terminal settings: **115200 8N1**.

Keep the serial terminal open during the whole installation.

### 2. Prepare the files and servers

Download the release files. You need:

- `openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin`
- `fwconcat0.bin`
- `fwconcat1.bin`
- `fwconcat2.bin`
- `loader.bin`

On the PC:

1. Give the PC a static IP in the router's LAN subnet, for example
   `192.168.1.2/24` (router will be `192.168.1.1`).
2. Run a **TFTP server** whose root contains the initramfs image. On Windows,
   Tftpd64 is a common choice; on Linux, `tftpd-hpa` works.
3. Run an **HTTP server** in the directory containing the four install chunks:

   ```sh
   python3 -m http.server 8000 --bind 0.0.0.0
   ```

   Allow the HTTP server through the PC firewall.

### 3. Stop vendor U-Boot and boot the initramfs

Power-cycle the router while watching the serial terminal. Press **Enter**
when prompted to stop autoboot. You should get the vendor U-Boot prompt:

```text
ar7240>
```

At the prompt, set the IP addresses and TFTP-boot the initramfs:

```text
setenv ipaddr 192.168.1.1
setenv serverip 192.168.1.2
tftp 0x81800000 openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin
bootm 0x81800000
```

If TFTP fails, check the PC IP, the TFTP server root, and the firewall. Wait
for the initramfs to boot; press **Enter** if the console shows:

```text
Please press Enter to activate this console
```

You should get a shell prompt.

### 4. Write the four install partitions

From the initramfs shell, confirm that the PC is reachable:

```sh
ping -c 2 192.168.1.2
```

Then write the chunks in this order. Use the **partition names**, not `mtdN`:

```sh
wget -q -O - http://192.168.1.2:8000/fwconcat0.bin | mtd write - fwconcat0
wget -q -O - http://192.168.1.2:8000/fwconcat1.bin | mtd write - fwconcat1
wget -q -O - http://192.168.1.2:8000/fwconcat2.bin | mtd write - fwconcat2
wget -q -O - http://192.168.1.2:8000/loader.bin   | mtd write - loader
sync
```

Do not reboot until all four writes finish.

If your `mtd` build does not accept `-` as standard input, download each file
first and write it explicitly:

```sh
wget -O /tmp/fwconcat0.bin http://192.168.1.2:8000/fwconcat0.bin
mtd write /tmp/fwconcat0.bin fwconcat0
```

Repeat for `fwconcat1`, `fwconcat2`, and `loader`.

### 5. Verify before rebooting

The partition numbers are the ones from the board's current device tree:

| Partition | MTD device | Size |
|---|---|---:|
| `fwconcat0` | `/dev/mtd2` | `0x530000` |
| `loader` | `/dev/mtd3` | `0x010000` |
| `fwconcat1` | `/dev/mtd4` | `0x0f0000` |
| `fwconcat2` | `/dev/mtd6` | `0x150000` |

Read back and hash each partition:

```sh
dd if=/dev/mtd2 bs=64k 2>/dev/null | sha256sum   # fwconcat0
dd if=/dev/mtd4 bs=64k 2>/dev/null | sha256sum   # fwconcat1
dd if=/dev/mtd6 bs=64k 2>/dev/null | sha256sum   # fwconcat2
dd if=/dev/mtd3 bs=64k 2>/dev/null | sha256sum   # loader
```

Compare the hashes with the table above. If any hash differs, rewrite that
partition before continuing.

Then reboot:

```sh
reboot
```

The vendor U-Boot will run its normal boot flow and start the OpenWrt loader
at `0x9f580000`. First boot takes roughly 40-60 seconds.

### 6. First login

The router's LAN address is `192.168.1.1`. The PC should remain at
`192.168.1.2` (or get a DHCP lease from the router).

- LuCI: `http://192.168.1.1/`
- SSH: `ssh root@192.168.1.1` (no password initially; set one immediately)

If the PC does not get an address, try the other Ethernet jack. AutoWAN keeps a
single linked port as LAN when there is no upstream, so the port used during
installation should remain manageable.

The Wi-Fi network is already running: look for **`3Q-P1-T01-XXXX`** (the last
four digits of the router's Ethernet MAC address). Its WPA2 key is a random
12-character string created at first boot. Read it in LuCI under
**Network → Wireless** (Edit next to the network) or on the console:

```sh
uci get wireless.default_radio0.key
```

Change the network name or key there if you like. To switch the radio off, use
the **Enable** switch in **Network → Wireless**, or

```sh
uci set wireless.radio0.disabled='1'; uci commit wireless; wifi reload
```

The radio is only set up this way on the first boot after an installation or a
factory reset; later boots and upgrades leave the wireless configuration as it
is. Set a root password in LuCI before exposing the router to the internet.

---

## Updating an existing OpenWrt installation

If the router already boots this OpenWrt image, use the sysupgrade image. It
writes the virtual `firmware` partition and preserves the loader.

### LuCI

1. Open `http://192.168.1.1/`.
2. Go to **System → Backup / Flash Firmware**.
3. Upload `openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin`.
4. Keep settings if desired, then confirm.

### SSH

Copy the image to `/tmp` and run:

```sh
sysupgrade -v /tmp/openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin
```

Do not use the first-install chunks for a routine update; use the sysupgrade
image.

### Upgrading from v1.0.0 or v1.1.0

With settings kept, the upgrade leaves the existing configuration in place and
adds what is missing:

- `/etc/config/network`: a `wwan` interface (protocol **Cellular modem**, APN
  `auto`, metric 50) is created if none exists, and the `wan` interface gets
  `metric '10'` if it has no metric yet.
- The firewall `wan` zone gains the `wwan` network; software flow offloading is
  switched on if the option was not set.
- The hostname becomes `3Q-P1-T01` unless it was changed before.
- **Wi-Fi is not changed.** An existing network stays exactly as it is — an
  open network called `OpenWrt` stays open. Set an encryption key in
  **Network → Wireless** after the upgrade. The new first-boot Wi-Fi preset
  (radio on, unique name, random WPA2 key) is applied only after a factory
  reset or a fresh installation.

A settings backup taken on an older version contains only the settings, not the
new defaults. After restoring such a backup on v1.2.0, either create the
`wwan` interface by hand (see [Cellular modem](#cellular-modem)) or reset the
router to factory defaults and enter your settings again.

**Note on `sysupgrade -n`:** on OpenWrt 24.10, flashing without keeping
settings (`-n`, or unticking "Keep settings" in LuCI) still keeps
`/etc/config`, the root password and the SSH host keys. It does **not** reset
the router. For a real fresh start use the red reset button (5 s hold),
**System → Backup / Flash Firmware → Perform reset** in LuCI, or on the
console:

```sh
jffs2reset -y && reboot
```

---

## Recovery

If OpenWrt does not boot, the vendor U-Boot is still intact. Repeat the first
installation steps:

1. Connect the serial console.
2. Stop autoboot at `ar7240>`.
3. TFTP-boot the initramfs.
4. Rewrite `fwconcat0`, `fwconcat1`, `fwconcat2`, and `loader`.
5. Verify the hashes and reboot.

If the router boots but the network is unreachable, use the serial console to
check the configuration. The console prompt is `root@3Q-P1-T01:~#`.

Keep a full flash backup before experimenting. A full 8 MB dump can be restored
later from the initramfs with `mtd write`, but that procedure is outside the
scope of this README.

### Failsafe mode

Press the red reset button while the router is starting up: hold it while
switching the router on and keep holding it for about 10 seconds. The button
only needs to be pressed at some point in the first few seconds after the
U-Boot banner, so a press during that window triggers failsafe even if the
button was not held from the start. OpenWrt then stays in failsafe mode
instead of loading the saved configuration:

- The router answers on `192.168.1.1` with an SSH shell (`ssh root@192.168.1.1`,
  press Enter when asked for the password; the host key is generated on each
  boot). There is no DHCP and no web interface in failsafe, so give your
  computer a static address such as `192.168.1.2` if it does not already have
  one from the router.
- A root shell is also available on the serial console.

Run `reboot` to leave failsafe without changing anything, or
`firstboot -y && reboot` to restore factory defaults.

Because of this, do not press the red button while the router is booting
unless you want failsafe mode. If the router comes up without its web
interface and only answers to SSH, it is in failsafe: power-cycle it without
touching the button.

---

## Buttons

| Control | GPIO | Behaviour |
|---|---:|---|
| Red reset button | 15 | Pressed for under 1 s: reboot. 1–4 s: nothing. 5 s or longer: factory reset. Pressed while the router is starting up: failsafe mode. |
| Slide power switch | 19 | Hardware on/off switch. Its detect line is exported as the `power` button. |

The red button is the vendor's `wps_rst_key` input and is mapped to OpenWrt's
standard `reset` action, so `/etc/rc.button/reset` can be edited to change
what a short press does. The reboot is a clean shutdown that takes a couple of
seconds, so the router does not switch off the moment you release the button;
pressing it again during that time has no effect. The factory reset runs
`jffs2reset -y && reboot` and erases every setting, including the AutoWAN port
roles. After a factory reset the router is back at `192.168.1.1` with no root
password, the hostname `3Q-P1-T01`, and its first-boot Wi-Fi network
(`3Q-P1-T01-XXXX`) with a new random key, so save a settings backup first
(`sysupgrade -b backup.tar.gz`); if your computer gets no address on one jack
after the reset, wait a few seconds or use the other one until AutoWAN has
settled the port roles.
All four behaviours above were tested on hardware.

---

## AutoWAN

`/usr/bin/autowan.sh` runs from `/etc/init.d/autowan` at boot. It:

- watches the physical link state of switch ports 1 and 2;
- moves the port with an upstream DHCP/PPPoE server to VLAN 1 (WAN);
- keeps the other port on VLAN 2 (LAN);
- writes the selected roles to UCI so they survive reboot;
- checks the default gateway and re-probes if the upstream disappears.

With no upstream, exactly one linked port is kept as LAN and the other port is
left as the WAN placeholder. If both or neither are linked, the default is
WAN=port 1 and LAN=port 2.

Useful commands:

```sh
logread | grep autowan
cat /tmp/autowan.wanport
```

The default LAN address is `192.168.1.1`.

---

## Cellular modem

### Built-in LM9105

The original **3Q LM9105** is a China Mobile LTE-only module. Its firmware/RF
reports only LTE B7, B34, B38, B39, and B40; it is not usable on Vietnamese
B1/B3/B28 networks, and no SIM unlock or band-preference setting changes that.
Use Ethernet WAN or replace the mini-PCIe card.

Out of the box the image still brings the LM9105 up properly:

- `/usr/sbin/wwan-bind` (run at boot by `/etc/init.d/wwan` and on USB hotplug)
  recognizes the module's vendor-specific interfaces, keeps its AT ports on the
  `option` serial driver and binds `qmi_wwan` to the QMI control function. The
  control port `/dev/cdc-wdm0` and the data interface `wwan0` appear without
  any manual `new_id` commands.
- The `wwan` interface then reads the SIM (operator, IMSI prefix), looks up the
  operator's internet APN in `/usr/share/wwan/apn.list` and tries to register.
  With the built-in China-band module on a non-Chinese network this ends in
  "Network registration failed", retried with a growing pause. The module's
  own stored connection profiles are never modified.
- LuCI **Status → Modem** and `wwan-status` show the module name, SIM state,
  operator and APN.

### Replacing the internal modem

The image contains drivers and userspace tools for common QMI, MBIM, NCM, ECM,
RNDIS and Huawei-NCM cards:

```text
kmod-usb-net-qmi-wwan       kmod-usb-net-cdc-mbim
kmod-usb-net-cdc-ncm        kmod-usb-net-cdc-ether
kmod-usb-net-rndis          kmod-usb-net-huawei-cdc-ncm
kmod-usb-serial-option      kmod-usb-serial-wwan
kmod-usb-wdm                uqmi
umbim                       comgt
luci-proto-qmi              luci-proto-mbim
luci-proto-ncm
```

When choosing a replacement card:

- It must be a **USB 2.0 mini-PCIe** module. M.2 cards and 5G cards requiring
  PCIe or USB 3.0 will not work in this slot.
- Buy an **unlocked** card with the exact regional variant you need. For
  Vietnam, look for **LTE B1/B3/B28**; B8 is useful if you want 3G fallback.
  Examples: Quectel **EP06-E** (B1/B3/B5/B7/B8/B20/B28/B32, TDD
  B38/B40/B41), Quectel **EC25-E** (B1/B3/B5/B7/B8/B20, TDD B38/B40/B41;
  check the suffix for B28), or Sierra **MC7455** (B1/B3/B5/B7/B8/B20/B28,
  TDD B38-B41).
- The router's SIM slot is wired to the mini-PCIe SIM pins. Standard modules
  should use it; check that the card supports 1.8/3.0 V SIM operation.
- Use wideband 4G antennas. The original internal LTE antennas may be tuned for
  the China Mobile bands and may perform poorly on B1/B3/B28.

**Using a new card requires no setup in the usual case.** The existing `wwan`
interface (protocol **Cellular modem**) finds the card automatically —
QMI (`uqmi`), MBIM (`umbim`), NCM/ECM/RNDIS or serial/PPP (`comgt`) — and takes
the APN from the SIM operator. If the card stores its own profiles, the APN
chosen here is passed along with every connection request and the card's
stored profiles are left alone.

If the SIM has a PIN, enter it in **Network → Interfaces → wwan → Edit → PIN**
and save. The same page offers APN (leave `auto` for the automatic lookup, or
type your operator's APN), authentication type, PAP/CHAP user name and
password, PDP type, timeout and MTU. The dedicated **QMI**, **MBIM** and
**NCM** protocols are still available in the protocol list if you prefer to
configure a specific card by hand; disable or delete `wwan` in that case.

If a card enumerates but no `/dev/cdc-wdm0` (or no `wwan0`-style interface)
appears, check `lsusb`, `dmesg` and `logread` while inserting it. Some cards
need their USB mode switched to QMI/MBIM or NCM with an AT command.

### How the cellular side works

- **Binding** (`/usr/sbin/wwan-bind`): for USB modems the kernel's tables do not
  know, the serial driver claims the vendor-specific interfaces so that AT
  ports exist, and `qmi_wwan` is bound to the highest vendor-specific
  interface with three endpoints that is followed by another interface (the
  data interface). The guess is confirmed with a QMI request; a modem that has
  just been powered on gets up to a minute to answer, and a port that never
  answers is handed back to the serial driver. The wildcard driver ID used for
  binding is removed again immediately so serial ports keep working on the
  next enumeration.
- **One talker at a time** (`/usr/share/wwan/modem.sh`): every QMI/MBIM query
  made by the scripts takes a lock (`/var/run/wwan-modem.lock`) and runs with
  a time limit, because two programs asking the LM9105 at once can stop it
  answering altogether. Use `ifdown wwan` before running `uqmi` by hand, and
  `ifup wwan` afterwards.
- **Connection attempts**: a failed attempt is followed by a pause that starts
  at 30 s and doubles up to 5 minutes, so a modem without coverage is not
  hammered; the pause resets after 15 minutes without attempts, when the modem
  reappears, or when the interface is started by hand. A missing SIM or a SIM
  that needs its PUK stops the retries and shows an error on the interface
  page (`NO_SIM`, `PUK_NEEDED`); a wrong or missing PIN is reported as
  `PIN_FAILED` / `PIN_NOT_SPECIFIED` and stays given up. Errors that clear by
  themselves (modem still starting, SIM not ready yet) are retried
  automatically.
- **Reconnection**: when the modem disappears and comes back (USB reset, card
  re-plugged, `AT+CFUN=1,1`), hotplug binds it again and starts the cellular
  interface. The interface is restarted once the binder is finished, not
  while it is talking to the modem.

### Status and tools

- LuCI: **Status → Modem** (menu entry "Modem") and the **Cellular modem**
  panel on the Status overview, showing modem name, SIM state, operator,
  registration, signal, APN and addresses.
- `wwan-status` prints the same in plain words; `wwan-status --json` gives
  machine-readable output (used by LuCI).
- `wwan-at <tty> '<command>'` sends an AT command, for example
  `wwan-at /dev/ttyUSB1 'AT+CSQ'` or `wwan-at /dev/ttyUSB1 'AT+CPIN?'`.
- `wwan-at /dev/ttyUSB1 'AT+CFUN=1,1'` resets a modem that has stopped
  responding. The modem re-enumerates on USB after about 20 seconds and is
  bound and started again automatically. The AT port number can differ
  (`/dev/ttyUSB1`, `/dev/ttyUSB2`); `ls /dev/ttyUSB*` lists them.
- `wwan-apn [ctl [driver]]` prints the APN found for the SIM; `wwan-imsi`
  prints the SIM identity (do not share it).
- Logs: `logread | grep -E 'wwan|netifd'`.

### Internet LED and watchdog (wan-watch)

`/usr/sbin/wan-watch` runs as a service from `/etc/init.d/wanwatch`. Every few
seconds it checks both uplinks separately by pinging public addresses through
each interface (`1.1.1.1` and `8.8.8.8` by default) and drives the green
internet LED:

| LED | Meaning |
|---|---|
| on | internet is reachable through the wired or the cellular uplink |
| blinking | an uplink is connected but the internet is not reachable |
| off | no uplink at all |

When the wired uplink's interface is up but cannot reach the internet, and the
cellular connection can, `wan-watch` adds a second default
route over the cellular connection with metric 5. The wired `wan` interface
gets metric 10 on first boot (or upgrade) and the `wwan` interface metric 50,
so the order of preference is: wired → switch-over route → cellular. When the
wired uplink works again, or the service stops, the switch-over route is
removed. The router then still uses the cellular connection whenever the wired
uplink is down. The switch-over is IPv4 only.

Settings are in `/etc/config/wanwatch`:

```text
config main 'main'
	option enabled '1'          # 0 stops the service
	option interval '5'         # seconds between checks
	option failover '1'         # 0 never sends traffic over cellular
	option targets '1.1.1.1 8.8.8.8'
```

The current state is in `/tmp/wanwatch.state`, for example
`wired=down cell=down failover=0` (values `ok`, `nointernet` or `down`).
`wan-watch status` prints it and `wan-watch once` runs one check. Settings are
picked up the next time the service starts (`/etc/init.d/wanwatch restart`).

---

## Default settings at first boot

| Setting | Default |
|---|---|
| Hostname | `3Q-P1-T01` |
| LAN | `192.168.1.1/24`, DHCP server on |
| Ethernet | AutoWAN: either jack can be WAN, the other LAN |
| Wi-Fi | radio on, SSID `3Q-P1-T01-XXXX`, WPA2-PSK, random 12-character key, country VN |
| Cellular | `wwan` interface: protocol **Cellular modem**, APN `auto`, PDP type `ip`, metric 50, in the `wan` firewall zone |
| Firewall | software flow offloading on; `wan` zone contains `eth0.1` (wired WAN) and `wwan` |
| Wired WAN | metric 10 |
| Watchdog | `wan-watch` enabled; LED `green:internet`; failover allowed |
| Swap | zram 48 MiB, LZ4, `swappiness=100`, `page-cluster=0` |
| Root password | none (set one at first login) |

The first-boot defaults are applied by scripts in `/etc/uci-defaults/`
(`97-wifi-preset`, `98-uplink-defaults`, `99-zram-tuning`). They run only on
the first boot of an installation or after a factory reset; a later upgrade
keeps existing settings and only fills in what is missing (`98` adds the
`wwan` interface, firewall rule, metric and flow offloading if absent, and
renames an untouched hostname).

---

## zram

The image enables zram swap at first boot:

- 48 MiB `/dev/zram0`
- LZ4 compression
- `vm.swappiness=100`
- `vm.page-cluster=0`

Verify with:

```sh
cat /proc/swaps
cat /sys/block/zram0/comp_algorithm
grep -E 'swappiness|page-cluster' /proc/sys/vm/*
```

The settings are applied by
`sdk/board-3q/files/etc/uci-defaults/99-zram-tuning` and are stored in UCI
(`system.@system[0].zram_size_mb`, `zram_comp_algo`).

---

## Building from source

The board-specific sources are in this repository:

```text
sdk/board-3q/ar9341_3q_p1-t01.dts       board device tree
sdk/board-3q/files/                     OpenWrt files/ overlay:
  etc/init.d/autowan, wwan, wanwatch      services
  etc/uci-defaults/97-wifi-preset        first-boot Wi-Fi (radio on, WPA2 key)
  etc/uci-defaults/98-uplink-defaults    wwan interface, metrics, flow offload, hostname
  etc/uci-defaults/99-zram-tuning        zram tuning (from v1.0.0)
  etc/hotplug.d/usb/20-wwan-bind         bind an unknown modem when it appears
  etc/hotplug.d/net/20-wwan-ifup         start cellular interfaces
  etc/hotplug.d/usbmisc/20-wwan-ifup     start cellular interfaces (QMI/MBIM)
  etc/config/wanwatch                    watchdog settings
  lib/netifd/proto/wwan.sh               "Cellular modem" protocol (replaces the
                                         stock package/network/utils/wwan/files/wwan.sh)
  usr/share/wwan/modem.sh                modem lock and time-limited commands
  usr/share/wwan/apn.list                operator (MCC+MNC) to APN table
  usr/sbin/wwan-bind, wwan-up, wwan-apn, wwan-imsi, wan-watch
  usr/bin/wwan-status, wwan-at
  usr/share/rpcd/ucode/wwan              ubus method wwan.status
  usr/share/luci/menu.d/3q-modem.json    Status -> Modem menu entry
  usr/share/rpcd/acl.d/luci-mod-status-modem.json
  www/luci-static/resources/protocol/wwan.js       protocol form
  www/luci-static/resources/view/p1t01/modem.js    Status -> Modem page
  www/luci-static/resources/view/status/include/35_modem.js   overview panel
sdk/board-3q/gen_apn_list.py            regenerates apn.list from AOSP apns-full-conf.xml
sdk/board-3q/gen_patches.py             generates the ath79 kernel patches
sdk/board-3q/make_install_chunks.py     splits a sysupgrade image into the
                                        four first-install chunks
repack_initramfs_lz.py                  U-Boot-compatible LZMA repack
repack_loader_lz.py                     U-Boot-compatible loader repack
```

Build outline:

1. Get the OpenWrt 24.10.0 source tree and install its feeds.
2. Copy `sdk/board-3q/ar9341_3q_p1-t01.dts` to
   `target/linux/ath79/dts/`.
3. Apply the board changes. `gen_patches.py` documents the exact edits:
   it generates `920-ehci-3q-p1-t01.patch` and
   `921-phy-ar7200-usb-3q-p1-t01.patch`, copies the DTS, and patches
   `target/linux/ath79/image/generic.mk` and
   `target/linux/ath79/generic/base-files/etc/board.d/02_network`.
   The script was written for the original Docker layout (`/work/owrt`,
   `/work/k6`, `/host`); adjust the constants at the top for your tree.
4. Copy the contents of `sdk/board-3q/files/` into the OpenWrt `files/`
   overlay, keeping the file modes: scripts in `etc/init.d`, `etc/uci-defaults`,
   `etc/hotplug.d/*`, `lib/netifd/proto`, `usr/bin` and `usr/sbin` must be
   executable (`chmod 755`); the rest stay `644`. In the build tree
   (`/work/owrt/files`) the overlay is merged into the root filesystem, so
   `lib/netifd/proto/wwan.sh` replaces the stock WWAN protocol script.
5. Configure the target:

   ```text
   Target: ath79
   Subtarget: generic
   Target profile: 3Q P1-T01
   ```

   Enable at least the USB/WWAN and zram packages listed above, plus LuCI.
   `CONFIG_TARGET_ath79_generic_DEVICE_3q_p1-t01=y` and
   `CONFIG_TARGET_ROOTFS_INITRAMFS=y` are required for the initramfs build.
6. Build:

   ```sh
   make -j"$(nproc)"
   ```

   When building as root in a container, run `make` with
   `FORCE_UNSAFE_CONFIGURE=1` (the `tar` configure script refuses to run as
   root otherwise).

7. Repack the loader and initramfs for the vendor U-Boot's LZMA decoder, then
   generate the first-install chunks:

   ```sh
   python3 repack_loader_lz.py \
       bin/targets/ath79/generic/loader-3q_p1-t01.uImage \
       loader-3q_p1-t01.uImage

   python3 repack_initramfs_lz.py \
       bin/targets/ath79/generic/openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.bin \
       openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin

   python3 sdk/board-3q/make_install_chunks.py \
       bin/targets/ath79/generic/openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin \
       loader-3q_p1-t01.uImage \
       sdk/out/v1.2.0-install
   ```

The sysupgrade image does not need the loader/initramfs repack; those are only
for the vendor U-Boot first-install/recovery path.

The APN table is generated from Android's `apns-full-conf.xml` (AOSP,
Apache-2.0) and a few manual additions in the script:

```sh
python3 sdk/board-3q/gen_apn_list.py APNS-CONF.XML \
    > sdk/board-3q/files/usr/share/wwan/apn.list
```

---

## Notes and limitations

- The internal LM9105 is China-band-only. Do not expect it to work outside
  China or on Vietnamese B1/B3/B28 networks. Its SIM was read, its operator's
  APN was looked up, and its status, binding, retry/backoff and recovery were
  verified on hardware; a real cellular data connection could not be tested
  here, and neither could MBIM/NCM/ECM replacement cards.
- Testing had no working internet uplink and no registered cellular network,
  so `wan-watch` was only exercised in states without an uplink: the LED's
  "on" state with a live internet connection and a wired-to-cellular failover
  with real traffic were not exercised end-to-end.
- The board has only 64 MB RAM. The zram tuning helps, but heavy packages can
  still exhaust memory.
- Wi-Fi is 2.4 GHz only on this board.
- `sysupgrade -n` keeps `/etc/config`, the root password and the SSH host keys
  on OpenWrt 24.10. Use a factory reset, the reset button or
  `jffs2reset -y && reboot` for a clean first boot.
- The serial console is the most reliable recovery path. Keep a USB-TTL
  adapter and the initramfs image available.
- No warranty is provided. If you are not comfortable with U-Boot, TFTP, and
  `mtd`, ask for help before flashing.

---

## License

OpenWrt is free software; see the OpenWrt project for its licenses. The
board-specific patches and scripts in this repository retain their original
license headers where present.

`usr/share/wwan/apn.list` is derived from Android's `apns-full-conf.xml` from
AOSP (`device/sample/etc/apns-conf.xml`, Apache License 2.0,
https://android.googlesource.com/device/sample/+/refs/heads/main/etc/apns-full-conf.xml),
reduced to one internet APN per operator and extended with manual entries in
`sdk/board-3q/gen_apn_list.py`.

