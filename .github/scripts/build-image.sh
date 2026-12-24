#!/usr/bin/env bash
# Build the recipe with BlueBuild and leave the squashed image in Podman.
#
# Installing the packages takes most of the build, so the daily build publishes
# them as their own image, tagged with a hash of the package list. Other builds
# start from that image and only run config.yml. Without a matching image, or
# when latest already has newer packages, they run the whole recipe.
set -euo pipefail
scripts=.github/scripts
work="${RUNNER_TEMP}/build"
final="${work}/recipe.json"
package_files=(packages.yml flatpak.yml)
mkdir -p "${work}"

name=$(yq -r '.name' "${RECIPE}")
base=$(yq -r '.["base-image"]' "${RECIPE}")
version=$(yq -r '.["image-version"]' "${RECIPE}")
image="ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/${name}"
mapfile -t package_scripts < <(
  yq -r '.modules[] | select(has("scripts")) | .scripts[]' recipes/packages.yml)
hash=$({
  echo "${base}:${version}"
  cat "${package_files[@]/#/recipes/}" "${package_scripts[@]/#/files/scripts/}" files/dnf/*
} | sha256sum)
packages_tag="packages-${version}-${hash::12}"

# recipe NAME BASE TAG TIME MODULE_FILE...
recipe() {
  yq -o=json '.' "${RECIPE}" | jq --arg name "$1" --arg base "$2" --arg tag "$3" --arg time "$4" '
    . + {
      name: $name, "base-image": $base, "image-version": $tag,
      labels: {"io.github.vokhactri.packages-time": $time},
      modules: [$ARGS.positional[] | {"from-file": .}]
    }' --args "${@:5}"
}

# build RECIPE_FILE
build() {
  # podman build pulls the module images one at a time, so get them all first.
  bluebuild generate --output "${work}/Containerfile" "$1"
  grep -oP '[-,]from=\K[^,\s]*/[^,\s]+' "${work}/Containerfile" | sort -u |
    xargs -P 6 -n 1 podman pull --quiet --retry 3 ||
    echo "::warning::Some module images were not pulled early."

  if [[ -f "${work}/pull.pid" ]]; then
    echo "Waiting for the base image"
    tail --pid="$(cat "${work}/pull.pid")" -f /dev/null
    cat "${work}/pull.log"
    rm "${work}/pull.pid"
  fi
  bluebuild build -v --squash "$1"
  df -h "${HOME}/.local/share/containers/storage"
  free -m
}

# Daily and manual builds install the packages again to get updates.
refresh=false
if [[ "${GITHUB_EVENT_NAME}" == schedule || "${GITHUB_EVENT_NAME}" == workflow_dispatch ]]; then
  refresh=true
fi

case $1 in
  pull)
    now=$(date +%s)
    recipe "${name}" "${base}" "${version}" "${now}" "${package_files[@]}" config.yml > "${final}"
    echo "${now}" > "${work}/time"
    start="${base}:${version}"
    if ! ${refresh} &&
      time=$(bash "${scripts}/packages-time.sh" "${image}:${packages_tag}") &&
      latest=$(bash "${scripts}/packages-time.sh" "${image}:latest") &&
      (( time >= latest )); then
      recipe "${name}" "${image}" "${packages_tag}" "${time}" config.yml > "${final}"
      start="${image}:${packages_tag}"

      # Writing the image to disk is the slowest part of the build, so keep
      # Podman's storage in memory when it fits: 3.8 GB of layers unpack to about
      # 11 GB, and the runner has 16. The whole recipe never fits.
      memory=$(awk '/^MemAvailable:/ { print int($2 / 1000000) }' /proc/meminfo)
      size=$(skopeo inspect --no-tags --retry-times 2 "docker://${start}" |
        jq '[.LayersData[].Size] | add / 1000000 | floor')
      echo "The image is ${size} MB, ${memory} GB of memory is available"
      if (( memory >= 13 && size <= 4300 )); then
        storage="${HOME}/.local/share/containers/storage"
        mkdir -p "${storage}"
        sudo mount -t tmpfs -o "size=14G,mode=700,uid=$(id -u),gid=$(id -g)" tmpfs "${storage}"
      fi
    fi
    echo "Building on ${start}"

    # Pull in the background, so the checks run during the download. A failed
    # pull is not fatal: the build and Chunkah steps pull what is missing.
    conf="${HOME}/.config/containers/containers.conf.d"
    mkdir -p "${conf}"
    printf '[engine]\nimage_parallel_copies = 16\n' > "${conf}/parallel.conf"
    {
      time podman pull --quiet --retry 5 "${start}"
      time podman pull --quiet --retry 5 quay.io/coreos/chunkah:latest
    } > "${work}/pull.log" 2>&1 &
    echo $! > "${work}/pull.pid"
    ;;
  packages)
    time=$(cat "${work}/time")
    recipe "${name}" "${base}" "${version}" "${time}" "${package_files[@]}" > "${work}/packages.json"
    build "${work}/packages.json"
    # the only image with this name so far; the final build replaces it
    built=$(podman images --filter "reference=${image}" --format '{{.Repository}}:{{.Tag}}' | head -n 1)
    # zstd: this image is only pulled by the builds and unpacks faster than gzip
    podman push --retry 3 --compression-format zstd --force-compression \
      --creds "${GITHUB_ACTOR}:${BB_PASSWORD}" "${built:?}" "docker://${image}:${packages_tag}"
    # only now: if anything above fails, the whole recipe is built instead
    recipe "${name}" "${image}" "${packages_tag}" "${time}" config.yml > "${final}"
    ;;
  build)
    if ${refresh}; then
      bash "$0" packages ||
        echo "::warning::The packages image was not published, building the whole recipe."
    fi
    build "${final}"
    ;;
esac
