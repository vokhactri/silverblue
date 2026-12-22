#!/usr/bin/env bash
set -euo pipefail
cosign login "${IMAGE%%/*}" -u "${GITHUB_ACTOR}" -p "${REGISTRY_TOKEN}"
# BlueBuild 0.9.42 signs both the index and platform manifest using the
# containers/image-compatible signature format. Promotion re-signs the index.
flags=()
if [[ $1 == build ]]; then
  flags=(--recursive --new-bundle-format=false --use-signing-config=false)
fi
cosign sign --yes --key env://COSIGN_PRIVATE_KEY "${flags[@]}" "${IMAGE}@${DIGEST}"
cosign verify --key cosign.pub "${IMAGE}@${DIGEST}" > /dev/null
