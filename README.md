# OpenWrt for the 3Q P1-T01

Community OpenWrt 24.10.0 port for the **3Q P1-T01** router
(Atheros AR9341 rev 3, 64 MB RAM, 8 MB SPI NOR, two interchangeable
Ethernet ports, internal USB 2.0 mini-PCIe WWAN slot).

The image is built from OpenWrt 24.10.0 (`r28427-6df0e3d02a`, Linux 6.6.73,
`ath79/generic`) and is intended to be installed permanently while keeping the
vendor U-Boot and the original NVRAM/calibration data.

> **Warning:** This is not an official OpenWrt build. Flashing the wrong
> partition can brick the router. Read the whole document before writing to
> flash. You are responsible for your own hardware.

---

## Features

- Permanent OpenWrt installation using the vendor U-Boot boot flow.
- Dual-port **AutoWAN**: either external Ethernet jack can be the WAN, and the
  other becomes LAN. The daemon probes DHCP/PPPoE, persists the chosen roles in
  UCI, and falls back safely when no upstream is found.
- WWAN stack for common mini-PCIe cards: QMI, MBIM, NCM, ECM, RNDIS and
  Huawei-NCM kernel modules, plus `uqmi`, `umbim`, `comgt` and the matching
  LuCI protocol pages.
- zram swap tuned for 64 MB RAM: 48 MiB, LZ4, `vm.swappiness=100`,
  `vm.page-cluster=0`.
- ath79 fixes for this board: EHCI/USB PHY bring-up, GPIO/pinmux cleanup, and
  the vendor flash layout.
- 2.4 GHz Wi-Fi and the original LEDs are supported.

---

## Hardware

| Item | Details |
|---|---|
| SoC | Atheros AR9341 rev 3 |
| RAM | 64 MB |
| Flash | 8 MB SPI NOR |
| Ethernet | 2 x 10/100 through an AR8229 switch |
| Wi-Fi | 2.4 GHz 802.11n |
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

### v1.0.0 checksums

| File | SHA256 |
|---|---|
| `openwrt-ath79-generic-3q_p1-t01-squashfs-sysupgrade.bin` | `abbd2881aa7c33b2b0ecdad36117f9cea1967e54f55254a62a720ff70e403b57` |
| `openwrt-ath79-generic-3q_p1-t01-initramfs-kernel.repacked.bin` | `75ee17ee6dc3b54b1b389a815cf2933bab6cf8aaf77dcc3837ecaae57bcb347c` |
| `fwconcat0.bin` | `566bf7d5a3738571d50f2e1c9625f21fcab766e60c7e8c992cf43b14004a6d74` |
| `fwconcat1.bin` | `df562831572780d67b053f39feae69976e04829d564a0cba49ceaa020c6a80aa` |
| `fwconcat2.bin` | `c0e14ffd8de287d65ab3ae76241e1f5d01819c99f92b2be05d004165a8a29313` |
| `loader.bin` | `9436a973fa18c91d6cf41d0d99116d814b55c8587ea80ddae61f9380278b7c93` |

Verify a download with:

```sh
sha256sum -c SHA256SUMS.txt
```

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

Set a root password and Wi-Fi password from LuCI before exposing the router to
the internet.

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
check the configuration. The console prompt is `root@OpenWrt:~#`.

Keep a full flash backup before experimenting. A full 8 MB dump can be restored
later from the initramfs with `mtd write`, but that procedure is outside the
scope of this README.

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

## WWAN / replacing the internal modem

The original **3Q LM9105** is a China Mobile LTE-only module. Its firmware/RF
reports only LTE B7, B34, B38, B39, and B40; it is not usable on Vietnamese
B1/B3/B28 networks, and no SIM unlock or band-preference setting changes that.
Use Ethernet WAN or replace the mini-PCIe card.

The image already contains drivers and userspace tools for common QMI, MBIM,
NCM, ECM, RNDIS, and Huawei-NCM cards:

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

After inserting a supported card, create a WAN interface in LuCI with the
matching protocol:

- **QMI** → `/dev/cdc-wdm0` (`uqmi`)
- **MBIM** → `/dev/cdc-wdm0` (`umbim`)
- **NCM** → the `wwan0`-style interface (`comgt-ncm`)

Then set the APN and PIN if required. The card should register and show signal
automatically once it is powered, unlocked, and band-compatible; the data
connection still needs the APN/protocol configuration.

If the card enumerates but no `/dev/cdc-wdm0` appears, it may be in NCM/ECM/MBIM
mode. Switch its USB mode with AT commands or use the matching protocol. Check
`lsusb`, `dmesg`, and `logread` while inserting the card.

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
sdk/board-3q/files/                     OpenWrt files/ overlay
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
   overlay.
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
       sdk/out/3qinst
   ```

The sysupgrade image does not need the loader/initramfs repack; those are only
for the vendor U-Boot first-install/recovery path.

---

## Notes and limitations

- The internal LM9105 is China-band-only. Do not expect it to work outside
  China or on Vietnamese B1/B3/B28 networks.
- The board has only 64 MB RAM. The zram tuning helps, but heavy packages can
  still exhaust memory.
- Wi-Fi is 2.4 GHz only on this board.
- The serial console is the most reliable recovery path. Keep a USB-TTL
  adapter and the initramfs image available.
- No warranty is provided. If you are not comfortable with U-Boot, TFTP, and
  `mtd`, ask for help before flashing.

---

## License

OpenWrt is free software; see the OpenWrt project for its licenses. The
board-specific patches and scripts in this repository retain their original
license headers where present.
