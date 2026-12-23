#!/usr/bin/sh
# Makes the login screen look and feel like the desktop. Copies from one
# regular user to the GDM greeter:
# - monitors.xml (resolution, refresh rate, scale)
# - the GNOME settings listed in $keys (text scale, fonts, pointer, ...)
# The user is the one who changed monitors.xml last, or, if nobody has one,
# the one who changed any GNOME setting last.
set -eu

gdmdir=/var/lib/gdm/seat0/config
dconfdb=/etc/dconf/db/gdm

# Only what shows on the login screen. night-light-last-coordinates is left
# out on purpose: the GDM database is readable by every user.
keys='
org/gnome/desktop/interface/accent-color
org/gnome/desktop/interface/color-scheme
org/gnome/desktop/interface/cursor-size
org/gnome/desktop/interface/cursor-theme
org/gnome/desktop/interface/font-antialiasing
org/gnome/desktop/interface/font-hinting
org/gnome/desktop/interface/font-name
org/gnome/desktop/interface/font-rgba-order
org/gnome/desktop/interface/text-scaling-factor
org/gnome/desktop/peripherals/mouse/accel-profile
org/gnome/desktop/peripherals/mouse/left-handed
org/gnome/desktop/peripherals/mouse/natural-scroll
org/gnome/desktop/peripherals/mouse/speed
org/gnome/desktop/peripherals/touchpad/accel-profile
org/gnome/desktop/peripherals/touchpad/click-method
org/gnome/desktop/peripherals/touchpad/disable-while-typing
org/gnome/desktop/peripherals/touchpad/left-handed
org/gnome/desktop/peripherals/touchpad/natural-scroll
org/gnome/desktop/peripherals/touchpad/speed
org/gnome/desktop/peripherals/touchpad/tap-to-click
org/gnome/desktop/peripherals/touchpad/two-finger-scrolling-enabled
org/gnome/settings-daemon/plugins/color/night-light-enabled
org/gnome/settings-daemon/plugins/color/night-light-schedule-automatic
org/gnome/settings-daemon/plugins/color/night-light-schedule-from
org/gnome/settings-daemon/plugins/color/night-light-schedule-to
org/gnome/settings-daemon/plugins/color/night-light-temperature
'

if [ "$(id -u)" -ne 0 ]; then
    echo "Script must be run as root" >&2
    exit 1
fi

# Prints "uid:gid:home" of the regular user whose ~/$1 changed last.
newest_user() {
    getent passwd | {
        found=
        newest=0
        while IFS=: read -r _ _ uid gid _ home _; do
            [ "$uid" -ge 1000 ] && [ "$uid" -lt 60000 ] || continue
            f="$home/$1"
            # Only a regular file the user owns: a link could expose another file.
            [ -f "$f" ] && [ ! -L "$f" ] || continue
            [ "$(stat -c %u "$f")" = "$uid" ] || continue
            mtime="$(stat -c %Y "$f")"
            if [ "$mtime" -gt "$newest" ]; then
                newest="$mtime"
                found="$uid:$gid:$home"
            fi
        done
        echo "$found"
    }
}

sync_monitors() {
    src="$home/.config/monitors.xml"
    dst="$gdmdir/monitors.xml"
    if [ ! -d "$gdmdir" ]; then
        echo "$gdmdir not found (GDM has not run yet), skipping monitors.xml"
        return
    fi
    if cmp -s "$src" "$dst"; then
        return
    fi
    cp "$src" "$dst.tmp"
    chown --reference="$gdmdir" "$dst.tmp"
    chmod 644 "$dst.tmp"
    mv "$dst.tmp" "$dst"
    if command -v restorecon >/dev/null; then
        restorecon "$dst"
    fi
    echo "Copied $src to $dst"
}

# Prints the user's own values as a dconf keyfile. Keys the user never changed
# are left out, so the greeter keeps the image default for them.
user_settings() {
    for key in $keys; do
        # As the user, not root: the database is a file the user controls.
        value="$(setpriv --reuid="$uid" --regid="$gid" --init-groups \
            env -i HOME="$home" PATH=/usr/bin dconf read "/$key")"
        [ -n "$value" ] || continue
        printf '[%s]\n%s=%s\n' "${key%/*}" "${key##*/}" "$value"
    done
}

sync_settings() {
    settings="$(user_settings)"
    mkdir -p "$dconfdb.d"
    printf '%s\n' "$settings" >"$dconfdb.d/90-user-sync"
    # Not "dconf update": it could also rewrite the other databases in /etc,
    # and ostree would then stop updating those from the image.
    dconf compile "$dconfdb" "$dconfdb.d"
    chmod 644 "$dconfdb" "$dconfdb.d/90-user-sync"
    echo "Copied the GNOME settings of $home to $dconfdb"
}

user="$(newest_user .config/monitors.xml)"
has_monitors="$user"
if [ -z "$user" ]; then
    user="$(newest_user .config/dconf/user)"
fi
if [ -z "$user" ]; then
    echo "No user settings found, nothing to do"
    exit 0
fi
IFS=: read -r uid gid home <<EOF
$user
EOF

if [ -n "$has_monitors" ]; then
    sync_monitors
fi
sync_settings
