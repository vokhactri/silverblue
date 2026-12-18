#!/usr/bin/env bash
set -euo pipefail

# The app's Wayland app id is com.t3tools.T3Code; match it so the dock shows one icon.
desktop=/usr/share/applications/t3code.desktop
grep -q '^StartupWMClass=t3code$' "$desktop"
sed -i 's/^StartupWMClass=t3code$/StartupWMClass=com.t3tools.T3Code/' "$desktop"
