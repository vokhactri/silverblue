#!/usr/bin/sh
# Creates /var/swap/swapfile, turns it on and adds it to /etc/fstab.
# setup-swap.service runs this on every boot until it succeeds once, then
# disables itself. Run it by hand with --recreate [SIZE] to rebuild the file.
set -eu

swapdir=/var/swap
swapfile="$swapdir/swapfile"

if [ "$(id -u)" -ne 0 ]; then
    echo "Script must be run as root" >&2
    exit 1
fi

recreate=false
if [ "${1:-}" = "--recreate" ]; then
    recreate=true
    shift
fi

if ! $recreate && grep -q "^$swapfile " /etc/fstab; then
    echo "$swapfile is already set up, use --recreate to recreate" >&2
    systemctl disable setup-swap.service
    exit 0
fi

# Default to the size of RAM, rounded up to a whole GiB.
size="${1:-$(awk '/^MemTotal:/ { printf "%dG", ($2 + 1048575) / 1048576 }' /proc/meminfo)}"

# IEC suffix interpretation (G=GiB) matches fallocate / btrfs mkswapfile semantics.
if ! size_bytes="$(numfmt --from=iec "$size" 2>/dev/null)"; then
    echo "Invalid size: $size" >&2
    exit 1
fi

# Not in fstab means a by-hand --recreate or a run that failed part way:
# any file left over may be unusable (e.g. copy-on-write on btrfs).
swapoff "$swapfile" 2>/dev/null || true
rm -f "$swapfile"

fstype="$(stat -f -c %T /var)"

if [ "$fstype" = btrfs ]; then
    # A plain directory left by an older version of this script: make it a
    # subvolume so /var snapshots never include the swapfile.
    if [ -d "$swapdir" ] && ! btrfs subvolume show "$swapdir" >/dev/null 2>&1; then
        rmdir "$swapdir"
    fi
    [ -e "$swapdir" ] || btrfs subvolume create "$swapdir"
    # NOCOW directory attr: required for swap on btrfs; inherited by new files.
    chattr +C "$swapdir"
else
    mkdir -p "$swapdir"
fi

free_bytes="$(($(stat -f --format='%a*%S' "$swapdir")))"
if [ "$free_bytes" -lt "$size_bytes" ]; then
    echo "Not enough free space on /var: have ${free_bytes}B, need ${size_bytes}B" >&2
    exit 1
fi

if [ "$fstype" = btrfs ]; then
    # btrfs-native: NOCOW + fallocate + mkswap in one step.
    btrfs filesystem mkswapfile --size "$size" "$swapfile"
else
    fallocate -l "$size" "$swapfile"
    chmod 0600 "$swapfile"
    mkswap "$swapfile"
fi

chmod 0600 "$swapfile"

semanage fcontext -a -t var_t -f d "$swapdir" 2>/dev/null || true
semanage fcontext -a -t swapfile_t -f f "$swapfile" 2>/dev/null || true
restorecon -v -r "$swapdir"

swapon "$swapfile"
grep -q "^$swapfile " /etc/fstab || echo "$swapfile swap swap sw 0 0" >> /etc/fstab

systemctl disable setup-swap.service
