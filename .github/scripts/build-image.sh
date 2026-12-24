#!/usr/bin/env bash
# Build the recipe with BlueBuild and leave the squashed image in Podman.
set -euo pipefail
work="${RUNNER_TEMP}/build"
mkdir -p "${work}"

if [[ $1 == pull ]]; then
  # Pull in the background, so the checks run during the download. A failed
  # pull is not fatal: the build and Chunkah steps pull what is missing.
  conf="${HOME}/.config/containers/containers.conf.d"
  mkdir -p "${conf}"
  printf '[engine]\nimage_parallel_copies = 16\n' > "${conf}/parallel.conf"
  base=$(yq -r '.["base-image"] + ":" + .["image-version"]' "${RECIPE}")
  {
    time podman pull --quiet --retry 5 "${base}"
    time podman pull --quiet --retry 5 quay.io/coreos/chunkah:latest
  } > "${work}/pull.log" 2>&1 &
  echo $! > "${work}/pull.pid"
  exit 0
fi

# podman build pulls the module images one at a time, so get them all first.
bluebuild generate --output "${work}/Containerfile" "${RECIPE}"
grep -oP '[-,]from=\K[^,\s]*/[^,\s]+' "${work}/Containerfile" | sort -u |
  xargs -P 6 -n 1 podman pull --quiet --retry 3 ||
  echo "::warning::Some module images were not pulled early."

echo "Waiting for the base image"
tail --pid="$(cat "${work}/pull.pid")" -f /dev/null
cat "${work}/pull.log"

bluebuild build -v --squash "${RECIPE}"
