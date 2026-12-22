#!/usr/bin/env bash
set -euo pipefail
cosign login "${IMAGE%%/*}" -u "${GITHUB_ACTOR}" -p "${REGISTRY_TOKEN}"
cosign sign --yes --key env://COSIGN_PRIVATE_KEY "${IMAGE}@${DIGEST}"
cosign verify --key cosign.pub "${IMAGE}@${DIGEST}" > /dev/null
