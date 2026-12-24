#!/usr/bin/env bash
set -euo pipefail

# Mirror BlueBuild's GitHub tags for this recipe (numeric version, no alt-tags).
version=$(yq -r '.["image-version"]' "${RECIPE}")
name=$(yq -r '.name' "${RECIPE}")
image="ghcr.io/${GITHUB_REPOSITORY_OWNER,,}/${name}"
if [[ "${GITHUB_EVENT_NAME}" == pull_request ]]; then
  tags=("pr-${PR_NUMBER:?}-${version}")
elif [[ "${GITHUB_REF}" == refs/heads/main ]]; then
  date=$(date -u +%Y%m%d)
  tags=(latest "${date}" "${version}" "${date}-${version}")
else
  tags=("br-${GITHUB_REF_NAME//\//_}-${version}")
fi
tags+=("${GITHUB_SHA::7}-${version}")

work="${RUNNER_TEMP}/chunkah"
if [[ $1 == chunkah ]]; then
  # With squash enabled and push disabled, the action leaves the
  # platform image in Podman. Only Chunkah's OCI layout goes to GHCR.
  exec bash .github/scripts/chunkah.sh "${image}:${tags[0]}_linux_amd64" "${work}"
elif [[ $1 == build ]]; then
  echo "Uploading OCI index and layers to ${image}:${tags[0]}"
  skopeo copy --all --preserve-digests --retry-times 2 --image-parallel-copies 16 \
    --dest-creds "${GITHUB_ACTOR}:${REGISTRY_TOKEN}" --digestfile "${work}/digest" \
    "oci:${work}/oci" "docker://${image}:${tags[0]}"
  DIGEST=$(cat "${work}/digest")
  [[ "${DIGEST}" == "sha256:$(sha256sum "${work}/index.json" | cut -d' ' -f1)" ]]
  tags=("${tags[@]:1}")
else
  [[ $1 == promote && "${IMAGE:?}" == "${image}" && "${GITHUB_REF}" == refs/heads/main ]]
fi

# Reuse exactly the bytes published for this digest for all remaining tags.
[[ "${DIGEST}" =~ ^sha256:[0-9a-f]{64}$ ]]
echo "Tagging ${image}@${DIGEST}"
repo=${image#*/}
token=$(curl -fsS -u "${GITHUB_ACTOR}:${REGISTRY_TOKEN}" \
  "https://ghcr.io/token?scope=repository:${repo}:pull,push" | jq -er .token)
accept='application/vnd.oci.image.index.v1+json,application/vnd.oci.image.manifest.v1+json'
accept+=',application/vnd.docker.distribution.manifest.list.v2+json,application/vnd.docker.distribution.manifest.v2+json'
manifest="${RUNNER_TEMP}/manifest.json"
url="https://ghcr.io/v2/${repo}/manifests"
media_type=$(curl -fsS -H "Authorization: Bearer ${token}" -H "Accept: ${accept}" \
  -o "${manifest}" -w '%header{content-type}' "${url}/${DIGEST}")
[[ "${DIGEST}" == "sha256:$(sha256sum "${manifest}" | cut -d' ' -f1)" ]]
for tag in "${tags[@]}"; do
  echo "Tagging ${image}:${tag}"
  curl -fsS -X PUT -H "Authorization: Bearer ${token}" -H "Content-Type: ${media_type}" \
    --data-binary "@${manifest}" "${url}/${tag}"
done
echo "image=${image}" >> "${GITHUB_OUTPUT}"
echo "digest=${DIGEST}" >> "${GITHUB_OUTPUT}"
