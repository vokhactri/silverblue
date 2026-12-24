#!/usr/bin/env bash
# Print when the packages in image $1 were installed, in seconds since the epoch.
set -euo pipefail
time=$(skopeo inspect --no-tags --retry-times 2 "docker://$1" | jq -er '
  .Labels | .["io.github.vokhactri.packages-time"] // .["org.opencontainers.image.created"]')
# images from before the label existed only have a build date
if [[ ! "${time}" =~ ^[0-9]+$ ]]; then
  time=$(date -d "${time}" +%s)
fi
echo "${time}"
