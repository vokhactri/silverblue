#!/usr/bin/env bash
set -euo pipefail

# Cloudflare has no repo for a new Fedora release at first (45 is missing). Until then, use
# the packages for the release before it.
repo=https://pkg.cloudflareclient.com/rpm
fedora="$(rpm -E %fedora)"
if ! curl -fsSL --retry 3 -o /dev/null "${repo}/${fedora}/repodata/repomd.xml"; then
    fedora=$((fedora - 1))
fi

# /opt links to /var/opt, which the base image doesn't have
mkdir -p /var/opt

# cloudflare-warp's %post starts warp-svc, which fails without a running systemd.
# Without it, the steps below install the service.
dnf5 -y \
    "--repofrompath=cloudflare-warp,${repo}/${fedora}" \
    --setopt=cloudflare-warp.gpgcheck=1 \
    --setopt=cloudflare-warp.repo_gpgcheck=1 \
    --setopt=cloudflare-warp.gpgkey=https://pkg.cloudflareclient.com/pubkey.gpg \
    install --setopt=tsflags=noscripts cloudflare-warp

setcap cap_setuid,cap_setgid,cap_net_raw,cap_dac_read_search,cap_net_admin,cap_net_bind_service,cap_sys_ptrace+ei \
    /usr/bin/warp-svc
# /var is not part of image updates, so the unit can't stay in /opt
install -m 0644 /opt/cloudflare-warp/warp-svc.service /usr/lib/systemd/system/warp-svc.service
rm -r /opt/cloudflare-warp

# noscripts also skips the triggers that update these caches. Without them the
# browser can't open com.cloudflare.warp:// links, so logging in never finishes.
update-desktop-database /usr/share/applications
gtk-update-icon-cache --force /usr/share/icons/hicolor
