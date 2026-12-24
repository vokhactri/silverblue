#!/usr/bin/env bash

# Tell build process to exit if there are any errors.
set -oue pipefail

build_extension() {
    local repo="$1"
    local commit="$2"
    local uuid="$3"
    local ext_dir="/usr/share/gnome-shell/extensions/${uuid}"
    local build_dir
    build_dir="$(mktemp -d)"

    git -C "${build_dir}" init --quiet
    git -C "${build_dir}" fetch --depth=1 "${repo}" "${commit}"
    git -C "${build_dir}" checkout --quiet FETCH_HEAD
    (cd "${build_dir}" && bash build.sh)

    mkdir -p "${ext_dir}"
    unzip -o "${build_dir}/${uuid}.shell-extension.zip" -d "${ext_dir}"

    if [ -d "${ext_dir}/schemas" ]; then
        glib-compile-schemas --strict "${ext_dir}/schemas"
    fi

    rm -rf "${build_dir}"
}

# build.sh runs as root, so pin the commits. Renovate moves them to the branch's
# latest commit.
# renovate: datasource=git-refs branch=master
build_extension "https://github.com/AlexanderVanhee/gradia-capture.git" \
    "0b7e47e1e5c1e68e234e4d2d24b307e1da1d18a9" \
    "gradia-integration@alexandervanhee.github.io"
# renovate: datasource=git-refs branch=main
build_extension "https://github.com/bazaar-org/bazaar-companion.git" \
    "0d3af1137b1b2407499c72d1e7aecc528eebccf5" \
    "bazaar-integration@kolunmi.github.io"
