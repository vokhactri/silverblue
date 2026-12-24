#!/usr/bin/env bash
set -euo pipefail

netbird_dnf=(
    dnf5 -y
    "--repofrompath=netbird,https://pkgs.netbird.io/yum/"
    --setopt=netbird.gpgcheck=1
    --setopt=netbird.repo_gpgcheck=1
    --setopt=netbird.gpgkey=https://pkgs.netbird.io/yum/repodata/repomd.xml.key
)

# NetBird can publish one package hours before the other, so install the newest
# version that both have.
version="$(
    "${netbird_dnf[@]}" repoquery --repo=netbird --arch=x86_64 \
        --queryformat='%{name} %{version}\n' netbird netbird-ui |
        sort -u |
        awk '/^netbird(-ui)? [0-9.]+$/ && seen[$2]++ { print $2 }' |
        sort -V | tail -n 1
)"
if [[ -z "${version}" ]]; then
    echo "No version has both netbird and netbird-ui" >&2
    exit 1
fi

# netbird's %post runs `netbird service install`, which fails without a running
# systemd and fails the whole dnf transaction. netbird.service ships in files/system.
"${netbird_dnf[@]}" install --setopt=tsflags=noscripts "netbird-${version}" "netbird-ui-${version}"
