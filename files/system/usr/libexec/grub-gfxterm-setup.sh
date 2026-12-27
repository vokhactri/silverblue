#!/usr/bin/sh
# Shows the GRUB menu at full resolution with a readable font size:
# bootupd's GRUB config sources /boot/grub2/console.cfg, so write one
# that switches to gfxterm and scales the font for HiDPI displays.
set -eu

grubdir=/boot/grub2
marker="# Managed by grub-gfxterm-setup.service"
tmpfont=

cleanup() {
    if [ -n "$tmpfont" ]; then
        rm -f "$tmpfont"
    fi
}
trap cleanup EXIT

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

# Pick a font size that stays readable at native gfxmode=auto (e.g. 32px on 4K).
detect_display_height() {
    max_h=0
    for status in /sys/class/drm/card*-*/status; do
        [ -r "$status" ] || continue
        [ "$(cat "$status" 2>/dev/null)" = "connected" ] || continue
        modes="${status%/status}/modes"
        [ -r "$modes" ] || continue
        first="$(head -n 1 "$modes" 2>/dev/null || true)"
        h="${first#*x}"
        case "$h" in
            ''|*[!0-9]*) continue ;;
        esac
        if [ "$h" -gt "$max_h" ]; then
            max_h="$h"
        fi
    done
    if [ "$max_h" -eq 0 ] && [ -r /sys/class/graphics/fb0/virtual_size ]; then
        fb="$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null || true)"
        h="${fb#*,}"
        case "$h" in
            ''|*[!0-9]*) ;;
            *) max_h="$h" ;;
        esac
    fi
    echo "$max_h"
}

font_size=16
display_h="$(detect_display_height)"
if [ "$display_h" -ge 2000 ]; then
    font_size=32
elif [ "$display_h" -ge 1400 ]; then
    font_size=24
fi

font=
if [ "$font_size" -gt 16 ] && command -v grub2-mkfont >/dev/null 2>&1; then
    ttf=
    for candidate in \
        /usr/share/fonts/adwaita-mono-fonts/AdwaitaMono-Regular.ttf \
        /usr/share/fonts/nerd-fonts/JetBrainsMono/JetBrainsMonoNLNerdFont-Regular.ttf; do
        if [ -f "$candidate" ]; then
            ttf="$candidate"
            break
        fi
    done
    if [ -n "$ttf" ]; then
        tmpfont="$(mktemp /tmp/grub-unicode.XXXXXX.pf2)"
        if grub2-mkfont -s "$font_size" \
            -r 0x0020-0x007E,0x00A0-0x00FF,0x2018-0x2026,0x2190-0x2193,0x2500-0x257F \
            -o "$tmpfont" "$ttf" >/dev/null 2>&1; then
            font="$tmpfont"
        fi
    fi
fi

if [ -z "$font" ]; then
    for f in /usr/share/grub/unicode.pf2 /usr/lib/bootupd/updates/EFI/*/fonts/unicode.pf2; do
        if [ -f "$f" ]; then
            font="$f"
            break
        fi
    done
fi
if [ -z "$font" ]; then
    echo "No unicode.pf2 GRUB font found" >&2
    exit 1
fi

cfg="$(cat <<EOF
$marker
# Without a font gfxterm shows no text, so only switch when one loads.
if loadfont \$prefix/fonts/unicode.pf2; then
  insmod all_video
  insmod gfxterm
  set gfxmode=auto
  terminal_output gfxterm
elif loadfont (memdisk)/fonts/unicode.pf2; then
  # Secure Boot blocks the font above. The one built into GRUB is only 16px, so
  # use 1080p, where it looks as big as 32px on 4K.
  set gfxmode=1920x1080,auto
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
    chmod 644 "$GRUBDIR/fonts/unicode.pf2.tmp"
    mv "$GRUBDIR/fonts/unicode.pf2.tmp" "$GRUBDIR/fonts/unicode.pf2"
    printf "%s\n" "$CFG" > "$GRUBDIR/console.cfg.tmp"
    mv "$GRUBDIR/console.cfg.tmp" "$GRUBDIR/console.cfg"
    sync -f "$GRUBDIR/console.cfg"
'
echo "Wrote $grubdir/console.cfg and $grubdir/fonts/unicode.pf2 (${font_size}px)"
