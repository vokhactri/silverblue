#!/usr/bin/sh
# Shows the GRUB menu at full resolution: bootupd's GRUB config sources
# /boot/grub2/console.cfg, so write one that switches to gfxterm.
set -eu

grubdir=/boot/grub2
marker="# Managed by grub-gfxterm-setup.service"

if [ "$(id -u)" -ne 0 ]; then
    echo "Script must be run as root" >&2
    exit 1
fi

if [ ! -d "$grubdir" ]; then
    echo "$grubdir not found, nothing to do"
    exit 0
fi

if [ -e "$grubdir/console.cfg" ] && ! grep -qxF "$marker" "$grubdir/console.cfg"; then
    echo "$grubdir/console.cfg was not written by this service, leaving it alone"
    exit 0
fi

font=
for f in /usr/share/grub/unicode.pf2 /usr/lib/bootupd/updates/EFI/*/fonts/unicode.pf2; do
    if [ -f "$f" ]; then
        font="$f"
        break
    fi
done
if [ -z "$font" ]; then
    echo "No unicode.pf2 GRUB font found" >&2
    exit 1
fi

cfg="$(cat <<EOF
$marker
# Without the font gfxterm shows no text, so only switch when it loads.
if loadfont \$prefix/fonts/unicode.pf2; then
  insmod all_video
  insmod gfxterm
  set gfxmode=auto
  terminal_output gfxterm
fi
EOF
)"

if cmp -s "$font" "$grubdir/fonts/unicode.pf2" &&
    [ "$(cat "$grubdir/console.cfg" 2>/dev/null)" = "$cfg" ]; then
    exit 0
fi

# /boot may be read-only: remount it read-write in a private namespace.
CFG="$cfg" FONT="$font" GRUBDIR="$grubdir" unshare --mount --propagation private sh -eu -c '
    mount -o remount,rw /boot
    mkdir -p "$GRUBDIR/fonts"
    cp "$FONT" "$GRUBDIR/fonts/unicode.pf2.tmp"
    mv "$GRUBDIR/fonts/unicode.pf2.tmp" "$GRUBDIR/fonts/unicode.pf2"
    printf "%s\n" "$CFG" > "$GRUBDIR/console.cfg.tmp"
    mv "$GRUBDIR/console.cfg.tmp" "$GRUBDIR/console.cfg"
    sync -f "$GRUBDIR/console.cfg"
'
echo "Wrote $grubdir/console.cfg and $grubdir/fonts/unicode.pf2"
