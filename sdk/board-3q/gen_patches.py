#!/usr/bin/env python3
"""Generate 3Q P1-T01 kernel patches and OpenWrt source edits.

Defaults match the documented Docker build (OpenWrt tree in /work/owrt,
pristine kernel sources in /work/k6, this repo mounted at /host); every
path can be overridden from the environment:
  OWRT, KERNEL_SRC, BOARD_DIR.
The kernel patches are exact-context edits against Linux 6.6.73 (the
OpenWrt 24.10.0 kernel): every anchor is asserted, so a different kernel
fails loudly instead of producing a half-applied patch.  Files are
written atomically (temporary file, then rename).
"""
import os
import shutil
import difflib

OWRT = os.environ.get("OWRT", "/work/owrt")
KERNEL_SRC = os.environ.get("KERNEL_SRC", "/work/k6/linux-6.6.73")
BOARD_DIR = os.environ.get("BOARD_DIR", "/host/board-3q")
PATCHES = f"{OWRT}/target/linux/ath79/patches-6.6"
EHCI_SRC = f"{KERNEL_SRC}/drivers/usb/host/ehci-hcd.c"
LOG = []


def write_atomic(path, text):
    tmp = f"{path}.tmp"
    with open(tmp, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def log(msg):
    print(msg)
    LOG.append(msg)


def extract_added_file(patch_text, path):
    marker = f"+++ b/{path}\n"
    idx = patch_text.index(marker)
    rest = patch_text[idx + len(marker):]
    out = []
    started = False
    for line in rest.splitlines(keepends=True):
        if not started:
            if line.startswith("@@"):
                started = True
            continue
        if line.startswith("+"):
            out.append(line[1:])
        elif line.startswith("\\"):
            continue
        else:
            break
    assert out, f"no content extracted for {path}"
    return "".join(out)


def make_patch(relpath, old, new):
    diff = list(difflib.unified_diff(
        old.splitlines(keepends=True),
        new.splitlines(keepends=True),
        fromfile=f"a/{relpath}",
        tofile=f"b/{relpath}",
        n=3,
    ))
    assert diff, f"empty diff for {relpath}"
    return "".join(diff)


# ---------------------------------------------------------------------------
# 920-ehci-3q-p1-t01.patch
# ---------------------------------------------------------------------------
with open(EHCI_SRC, "r") as f:
    ehci_old = f.read()

ehci_new = ehci_old
assert "#include <linux/slab.h>\n" in ehci_new
ehci_new = ehci_new.replace(
    "#include <linux/slab.h>\n",
    "#include <linux/slab.h>\n#include <linux/of.h>\n",
    1,
)

anchor = "\tif (ehci_is_TDI(ehci))\n\t\ttdi_reset (ehci);\n"
assert anchor in ehci_old
ins = anchor + """
\t/*
\t * 3Q P1-T01 (AR9341 rev 3): the vendor bootloader leaves the EHCI
\t * controller in device mode with port power off.  Force host mode
\t * (plus the vendor SDIS bit) and power on port 0 after every reset.
\t */
\tif (of_machine_is_compatible("3q,p1-t01")) {
\t\tu32 usbmode = ehci_readl(ehci, &ehci->regs->usbmode);

\t\tif ((usbmode & 0x13) != 0x13)
\t\t\tehci_writel(ehci, usbmode | 0x13, &ehci->regs->usbmode);

\t\tif (HCS_N_PORTS(ehci->hcs_params) > 0) {
\t\t\tu32 portsc = ehci_readl(ehci,
\t\t\t\t\t\t&ehci->regs->port_status[0]);

\t\t\tif (!(portsc & PORT_POWER))
\t\t\t\tehci_writel(ehci,
\t\t\t\t\t    (portsc & ~PORT_RWC_BITS) | PORT_POWER,
\t\t\t\t\t    &ehci->regs->port_status[0]);
\t\t}
\t}
"""
ehci_new = ehci_new.replace(anchor, ins, 1)
assert ehci_new != ehci_old

write_atomic(f"{PATCHES}/920-ehci-3q-p1-t01.patch",
             make_patch("drivers/usb/host/ehci-hcd.c", ehci_old, ehci_new))
log("wrote 920-ehci-3q-p1-t01.patch")

# ---------------------------------------------------------------------------
# 921-phy-ar7200-usb-3q-p1-t01.patch (patches the file added by 700-*.patch)
# ---------------------------------------------------------------------------
with open(f"{PATCHES}/700-phy-add-ath79-usb-phys.patch", "r") as f:
    p700 = f.read()

phy_rel = "drivers/phy/phy-ar7200-usb.c"
phy_old = extract_added_file(p700, phy_rel)

phy_new = phy_old
assert "#include <linux/of_gpio.h>\n" in phy_new
phy_new = phy_new.replace(
    "#include <linux/of_gpio.h>\n",
    "#include <linux/of_gpio.h>\n#include <linux/io.h>\n#include <linux/of.h>\n",
    1,
)

struct_anchor = "struct ar7200_usb_phy {\n"
assert struct_anchor in phy_new
defs = """#define AR934X_USB_PHY_BASE\t0x18116000
#define AR934X_USB_PHY_LEN\t0x1000
#define AR934X_USB_PHY_CFG\t0x290
#define AR934X_USB_PHY_MISC\t0xc84
#define AR934X_USB_PHY_IDP\t0xc94

"""
phy_new = phy_new.replace(struct_anchor, defs + struct_anchor, 1)

fn_anchor = "static int ar7200_usb_phy_power_on(struct phy *phy)\n"
assert fn_anchor in phy_new
helper = """/*
 * 3Q P1-T01 (AR9341 rev 3) USB PHY fixups, mirroring the vendor
 * ath_usb_ehci bring-up: program the PHY configuration register and apply
 * the rev 3 PHY misc and TX-TX IDP workarounds.  Gated on the board
 * compatible only: the register values are the vendor's for this board's
 * silicon revision, other revisions are untested.
 */
static void ar7200_usb_phy_3q_fixup(void)
{
\tvoid __iomem *base;
\tu32 val;

\tbase = ioremap(AR934X_USB_PHY_BASE, AR934X_USB_PHY_LEN);
\tif (!base)
\t\treturn;

\tiowrite32(0x40802d0f, base + AR934X_USB_PHY_CFG);

\tval = ioread32(base + AR934X_USB_PHY_MISC);
\tiowrite32(val & ~0x1010, base + AR934X_USB_PHY_MISC);

\tval = ioread32(base + AR934X_USB_PHY_IDP);
\tiowrite32((val & ~(0x00c00000 | 0xff)) | 0x58,
\t\t  base + AR934X_USB_PHY_IDP);

\tiounmap(base);
}

"""
phy_new = phy_new.replace(fn_anchor, helper + fn_anchor, 1)

call_anchor = """\tif (priv->rst_phy_analog)
\t\terr |= reset_control_deassert(priv->rst_phy_analog);

\treturn err;
"""
assert call_anchor in phy_new
call_new = """\tif (priv->rst_phy_analog)
\t\terr |= reset_control_deassert(priv->rst_phy_analog);

\tif (of_machine_is_compatible("3q,p1-t01"))
\t\tar7200_usb_phy_3q_fixup();

\treturn err;
"""
phy_new = phy_new.replace(call_anchor, call_new, 1)
assert phy_new != phy_old

write_atomic(f"{PATCHES}/921-phy-ar7200-usb-3q-p1-t01.patch",
             make_patch(phy_rel, phy_old, phy_new))
log("wrote 921-phy-ar7200-usb-3q-p1-t01.patch")

# ---------------------------------------------------------------------------
# Copy DTS into the OpenWrt tree
# ---------------------------------------------------------------------------
dts_src = f"{BOARD_DIR}/ar9341_3q_p1-t01.dts"
dts_dst = f"{OWRT}/target/linux/ath79/dts/ar9341_3q_p1-t01.dts"
shutil.copyfile(dts_src, dts_dst)
log(f"copied DTS to {dts_dst}")

# ---------------------------------------------------------------------------
# generic.mk: add Device/3q_p1-t01 before Device/atheros_db120
# ---------------------------------------------------------------------------
gm_path = f"{OWRT}/target/linux/ath79/image/generic.mk"
with open(gm_path, "r") as f:
    gm = f.read()

# The full package set the image advertises is selected here, so the
# profile alone builds the WWAN stack; config.diffconfig in the repo root
# pins the rest (LuCI and friends) for a reproducible release build.
# IMAGE_SIZE leaves at least 448 KiB of overlay in the 7616 KiB firmware
# concat: a max-size image with zero overlay could not save settings.
# LOADER_FLASH_OFFS is where the loader starts scanning flash for the
# OKLI kernel: fwconcat0 at 0x50000, not the loader's own home at
# 0x580000.  Do not "correct" it to 0x580000, the kernel would not be
# found and the box would halt in the loader.
profile = """define Device/3q_p1-t01
  $(Device/loader-okli-uimage)
  SOC := ar9341
  DEVICE_VENDOR := 3Q
  DEVICE_MODEL := P1-T01
  DEVICE_PACKAGES := kmod-usb2 kmod-usb-serial kmod-usb-serial-wwan \\
\tkmod-usb-serial-option kmod-usb-net kmod-usb-net-qmi-wwan \\
\tkmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-net-cdc-ether \\
\tkmod-usb-net-cdc-eem kmod-usb-net-rndis kmod-usb-net-huawei-cdc-ncm \\
\tkmod-usb-wdm uqmi umbim comgt comgt-ncm chat wwan \\
\tluci-proto-qmi luci-proto-mbim luci-proto-ncm \\
\tzram-swap swconfig usbutils usbids
  IMAGE_SIZE := 7168k
  LOADER_FLASH_OFFS := 0x50000
  KERNEL := kernel-bin | append-dtb | lzma | uImage lzma -M 0x4f4b4c49
endef
TARGET_DEVICES += 3q_p1-t01

"""
import re
existing = re.search(
    r"define Device/3q_p1-t01\n.*?^TARGET_DEVICES \+= 3q_p1-t01\n\n",
    gm, flags=re.M | re.S)
if existing:
    if existing.group(0) != profile:
        gm = gm[:existing.start()] + profile + gm[existing.end():]
        write_atomic(gm_path, gm)
        log("updated Device/3q_p1-t01 in generic.mk")
    else:
        log("generic.mk Device/3q_p1-t01 already current")
else:
    anchor = "define Device/atheros_db120\n"
    assert anchor in gm
    gm = gm.replace(anchor, profile + anchor, 1)
    write_atomic(gm_path, gm)
    log("patched generic.mk with Device/3q_p1-t01")

# ---------------------------------------------------------------------------
# 02_network: add 3q,p1-t01 switch config before atheros,db120 case
# ---------------------------------------------------------------------------
net_path = f"{OWRT}/target/linux/ath79/generic/base-files/etc/board.d/02_network"
with open(net_path, "r") as f:
    net = f.read()

if "3q,p1-t01)" in net:
    log("02_network already has 3q,p1-t01")
else:
    anchor = "\tatheros,db120)\n"
    assert anchor in net
    # The single enabled GMAC registers as netdev eth0 (not eth1 like the
    # DB120). VN is the default regulatory domain of this Vietnamese-market
    # board; users elsewhere can change it in LuCI.
    case = """\t3q,p1-t01)
\t\tucidef_set_country "VN"
\t\tucidef_add_switch "switch0" \\
\t\t\t"0@eth0" "1:wan" "2:lan:1" "3:lan:2" "4:lan:3" "5:lan:4"
\t\t;;
"""
    net = net.replace(anchor, case + anchor, 1)
    write_atomic(net_path, net)
    log("patched 02_network with 3q,p1-t01 case")

with open(f"{BOARD_DIR}/gen_patches.log", "w") as f:
    f.write("\n".join(LOG) + "\n")
print("OK")
