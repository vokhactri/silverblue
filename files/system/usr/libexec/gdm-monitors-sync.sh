#!/usr/bin/sh
# Gives the login screen the same display setup (resolution, refresh rate,
# scale) as the desktop: copies the most recently changed monitors.xml of a
# regular user into the GDM greeter's config directory.
set -eu

gdmdir=/var/lib/gdm/seat0/config

if [ "$(id -u)" -ne 0 ]; then
    echo "Script must be run as root" >&2
    exit 1
fi

if [ ! -d "$gdmdir" ]; then
    echo "$gdmdir not found (GDM has not run yet), nothing to do"
    exit 0
fi

src=
newest=0
while IFS=: read -r _ _ uid _ _ home _; do
    [ "$uid" -ge 1000 ] && [ "$uid" -lt 60000 ] || continue
    f="$home/.config/monitors.xml"
    # Only a regular file the user owns: a link could expose another file.
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    [ "$(stat -c %u "$f")" = "$uid" ] || continue
    mtime="$(stat -c %Y "$f")"
    if [ "$mtime" -gt "$newest" ]; then
        newest="$mtime"
        src="$f"
    fi
done <<EOF
$(getent passwd)
EOF

if [ -z "$src" ]; then
    echo "No user monitors.xml found, nothing to do"
    exit 0
fi

dst="$gdmdir/monitors.xml"
if cmp -s "$src" "$dst"; then
    exit 0
fi

cp "$src" "$dst.tmp"
chown --reference="$gdmdir" "$dst.tmp"
chmod 644 "$dst.tmp"
mv "$dst.tmp" "$dst"
if command -v restorecon >/dev/null; then
    restorecon "$dst"
fi
echo "Copied $src to $dst"
