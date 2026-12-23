#!/usr/bin/env bash
set -euo pipefail

# Copyous fork that opens at the text cursor in XWayland and Electron apps.
# Go back to extensions.gnome.org (ID 8834) once upstream has the fix.
version=2.1.3-caret.3
sha256=bee7cfe2ea9459b432f53573c2912fce828fa92da549cf42d48cf723ea228e65

uuid=copyous@boerdereinar.dev
ext_dir="/usr/share/gnome-shell/extensions/${uuid}"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT

curl -fsSL --retry 3 -o "${tmp_dir}/copyous.zip" \
    "https://github.com/vokhactri/copyous/releases/download/v${version}/${uuid}.zip"
echo "${sha256}  ${tmp_dir}/copyous.zip" | sha256sum --check
unzip -q "${tmp_dir}/copyous.zip" -d "${tmp_dir}/copyous"

# The version is pinned, so fail when the image moves to a GNOME it doesn't support.
gnome="$(gnome-shell --version | grep -oE '[0-9]+' | head -n1)"
jq -e --arg gnome "${gnome}" '."shell-version" | index($gnome)' "${tmp_dir}/copyous/metadata.json" >/dev/null || {
    echo "Copyous ${version} does not support GNOME ${gnome}" >&2
    exit 1
}

# Same layout as the gnome-extensions module: schemas and translations are system-wide.
install -Dm644 -t /usr/share/glib-2.0/schemas "${tmp_dir}"/copyous/schemas/*.gschema.xml
mkdir -p "${ext_dir}"
cp -R "${tmp_dir}/copyous/locale/." /usr/share/locale/
rm -r "${tmp_dir}/copyous/schemas" "${tmp_dir}/copyous/locale"
cp -R "${tmp_dir}/copyous/." "${ext_dir}/"
chmod -R u=rwX,go=rX "${ext_dir}"
