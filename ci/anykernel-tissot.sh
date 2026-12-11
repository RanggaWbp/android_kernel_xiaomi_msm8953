### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

### AnyKernel setup
# global properties
properties() { '
kernel. string=tissot-4.9.337-TanpaNama-SUSFS-CI
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=tissot
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
kernel. features=Scheduler: BORE, Cambyses, POC-selector|Memory: MGLRU, le9uo, Re-swappiness|I/O: ADIOS (default)|CPUfreq: schedutil (default), Reflex|Net: BBRv3 (default)|Sync: NTSYNC|Zram: lz4 (default), LZ4KDR|Root: BakaSU, SUSFS, NoMount (auto)|Security: Baseband-guard|Privacy: VPNHide Next (kernel, per-UID VPN hiding)|Monitor: Rekernel|Container: DroidSpaces
kernel. build_date=
'; } # end properties


### AnyKernel install
## boot files attributes
boot_attributes() {
set_perm_recursive 0 0 755 644 $RAMDISK/*
set_perm_recursive 0 0 750 750 $RAMDISK/init* $RAMDISK/sbin
} # end attributes

# boot shell variables
BLOCK=/dev/block/bootdevice/by-name/boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

### Flash-time stock/OC pick (release zips carry kernels/{stock,oc})
## ponytail: getevent only from /system/bin or /sbin or PATH; if the target
## recovery has none, add a bundled 32-bit ARM getevent/keycheck then.
## 10s window: VolUp=oc, VolDown/no key within 10s = stock (default).
pick_variant() {
local ev="" line sel=stock;
for ev in /system/bin/getevent /sbin/getevent; do
[ -x "$ev" ] && break || ev="";
done;
[ "$ev" ] || ev=$(command -v getevent 2>/dev/null);
ui_print " ";
ui_print " Select kernel variant:";
ui_print " VOLUME UP   = OC (GPU 825 MHz)";
ui_print " VOLUME DOWN = stock (GPU 650 MHz, default)";
if [ "$ev" ]; then
line=$(timeout 10 "$ev" -lqc 1 2>/dev/null | grep -m1 -E "KEY_VOLUME(UP|DOWN)[[:space:]]+DOWN");
case "$line" in
*KEY_VOLUMEUP*)   sel=oc ;;
*KEY_VOLUMEDOWN*) sel=stock ;;
esac;
fi;
ui_print " Selected: $sel";
echo "$sel";
}
SEL=stock;
[ -f "$AKHOME/kernels/stock/Image.gz-dtb" ] || [ -f "$AKHOME/kernels/oc/Image.gz-dtb" ] || SEL=single;
if [ "$SEL" != "single" ]; then
SEL=$(pick_variant);
case "$SEL" in
  oc) SRC="$AKHOME/kernels/oc/Image.gz-dtb" ;;
  *)  SRC="$AKHOME/kernels/stock/Image.gz-dtb"; SEL=stock ;;
esac;
[ -f "$SRC" ] || abort "Selected kernel image missing: $SRC";
cp -f "$SRC" "$AKHOME/Image.gz-dtb" || abort "Failed to copy selected kernel";
fi;
# Keep no other Image* at zip root / $AKHOME besides this Image.gz-dtb.

### Creator identity + kernel feature banner
## Single source of truth for the feature list is the "kernel.features" property
## above (pipe separated, one entry per bullet). Add new features there - the
## banner, the version line and any tooling reading the script all pick them up.

# wrap_print <indent> <text> [<width>]
# word-wraps <text> so every ui_print line stays inside the recovery console
wrap_print() {
local indent="$1" text="$2" width="${3:-40}" line="" word pad;
pad="$indent";
for word in $text; do
if [ -z "$line" ]; then
line="$word";
elif [ $(( ${#line} + 1 + ${#word} )) -le "$width" ]; then
line="$line $word";
else
ui_print "$pad$line";
line="$word";
pad="";
while [ ${#pad} -lt ${#indent} ]; do pad="$pad "; done;
fi;
done;
if [ -n "$line" ]; then ui_print "$pad$line"; fi;
}

# print_banner - shown after the AnyKernel3 header, before dump_boot
print_banner() {
local script_file="$AKHOME/anykernel.sh";
local ks kver rest ksubase ksuver ksha feats feat build_date;
[ -f "$script_file" ] || script_file="anykernel.sh";

ks="$(file_getprop "$script_file" "kernel. string" 2>/dev/null)";
[ -n "$ks" ] || ks="$(grep -m1 "^kernel. string=" "$script_file" 2>/dev/null | cut -d= -f2-)";
[ -n "$ks" ] || ks="unknown";

feats="$(file_getprop "$script_file" "kernel. features" 2>/dev/null)";

# Build timestamp. CI injects the real value into "kernel. build_date" at packaging
# time, so that is the authoritative path.
#
# The old fallback was `date -r "$script_file"` - the mtime of anykernel.sh as
# extracted from the zip. That is NOT the build time; it is whatever the
# recovery filesystem happens to report for the extracted file, and users were
# shown bogus years (e. 2020). Do not reintroduce an mtime fallback: if the CI
# injection is missing, say so instead of printing a wrong date.
build_date="$(file_getprop "$script_file" "kernel. build_date" 2>/dev/null)"
if [ -z "$build_date" ]; then
build_date="unknown (build timestamp not injected)"
else
# CI writes ISO-8601 UTC, e. 2026-10-25T12:45:39.123456789Z.
# Render it as "2026-10-25 12:45:39 UTC": drop fraction and Z, split on T.
_bd="${build_date%%.*}"
_bd="${_bd%Z}"
_d="${_bd%%T*}"
_t="${_bd#*T}"
if [ "$_t" != "$_d" ]; then
build_date="$_d $_t UTC"
else
build_date="$_d UTC"
fi
fi

# split "tissot-<kver>|<root base>|<root ver>|g<sha8>" with sane fallbacks
kver="${ks%%|*}";
rest="${ks#*|}";
if [ "$rest" = "$ks" ]; then rest=""; fi;
ksubase="${rest%%|*}";
rest="${rest#*|}";
if [ "$rest" = "$ksubase" ]; then rest=""; fi;
ksuver="${rest%%|*}";
rest="${rest#*|}";
if [ "$rest" = "$ksuver" ]; then rest=""; fi;
ksha="${rest%%|*}";

# Build variant (stock/oc) is chosen at flash time by pick_variant; the
# kernel.string variant field now only carries the treble mode (zip-level).
# Derive treble mode from it; clocks come from the runtime $SEL pick below.
v="${kver#tissot-}"; variant="${v#*-}";
case "$SEL" in
  oc) variant="OC-${variant}" ;;
esac;

ui_print " ";
ui_print "============================================";
ui_print " TanpaNama Kernel - tissot";
ui_print "============================================";
ui_print " Kernel by RanggaWbp";
ui_print "--------------------------------------------";
ui_print " Device : tissot (Xiaomi Mi A1)";
ui_print " Version: $kver";
ui_print " Variant: $variant";
case "$variant" in
  *treble*)
    ui_print " Mode   : Treble (system-as-root)";
    ;;
  *)
    ui_print " Mode   : Non-treble (legacy)";
    ;;
esac;
# OC here means GPU-only (825 MHz); CPU stays at the stock 2016 MHz.
case "$variant" in
  [Oo][Cc]*)
    ui_print " Clocks : CPU 2016 · GPU 825 MHz";
    ;;
  *)
    ui_print " Clocks : CPU 2016 · GPU 650 MHz";
    ;;
esac;
if [ -n "$ksubase" ]; then ui_print " Stack  : $ksubase ($ksuver)"; fi;
if [ -n "$ksha" ]; then ui_print " Commit : $ksha"; fi;
ui_print "--------------------------------------------";
ui_print " Features:";
if [ -n "$feats" ]; then
# split the pipe separated property into one wrapped bullet per entry
while [ -n "$feats" ]; do
feat="${feats%%|*}";
if [ "$feat" = "$feats" ]; then feats=""; else feats="${feats#*|}"; fi;
wrap_print " * " "$feat";
done;
else
ui_print " * (feature list unavailable)";
fi;
ui_print "--------------------------------------------";
ui_print " Built  : $build_date";
ui_print "============================================";
ui_print " ";
}

print_banner;

# boot install
dump_boot; # use split_boot to skip ramdisk unpack, e.g. for devices with init_boot ramdisk

write_boot; # use flash_boot to skip ramdisk repack, e.g. for devices with init_boot ramdisk
## end boot install