#!/usr/bin/env bash
set -euo pipefail

# netbird's %post runs `netbird service install`, which fails without a running
# systemd and fails the whole dnf transaction. netbird.service ships in files/system.
dnf5 -y install --setopt=tsflags=noscripts \
    --repofrompath=netbird,https://pkgs.netbird.io/yum/ \
    --setopt=netbird.gpgcheck=1 \
    --setopt=netbird.repo_gpgcheck=1 \
    --setopt=netbird.gpgkey=https://pkgs.netbird.io/yum/repodata/repomd.xml.key \
    netbird netbird-ui

chmod 0600 /etc/sysconfig/netbird
