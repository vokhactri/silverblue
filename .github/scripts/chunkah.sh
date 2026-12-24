#!/usr/bin/env bash
# Match BlueBuild 0.9.42's Podman/Chunkah options for this single-platform recipe.
# Except gzip level 3: twice as fast as the default 6 for layers about 6% larger.
set -euo pipefail
raw=$1
work=$2
oci="${work}/oci"
mkdir -p "${work}"
podman image inspect "${raw}" > "${work}/config.json"
podman run --rm --pull=missing \
  --mount="type=image,src=${raw},destination=/chunkah" \
  --volume "${work}:${work}:Z" quay.io/coreos/chunkah:latest build \
  --compressed --compression-level 3 --config "${work}/config.json" --prune /sysroot/ --max-layers 128 \
  --label ostree.commit- --label ostree.final-diffid- \
  --tag "${raw}" --output "oci:${oci}"

# An OCI layout's index.json is a directory of refs. Copying its sole ref
# directly would lose the platform index that BlueBuild signs and promotes.
manifest=$(jq -er 'if (.manifests | length) == 1 then .manifests[0].digest else error("expected one image") end' "${oci}/index.json")
blob="${oci}/blobs/sha256/${manifest#sha256:}"
jq -e '
  .annotations["containers.bootc"] == "1" and .annotations["ostree.bootable"] == "true" and
  (.layers | length > 0 and length <= 128) and
  all(.layers[]; .annotations["org.chunkah.component"] and .annotations["org.chunkah.stability"])
' "${blob}" > /dev/null
config=$(jq -er '.config.digest' "${blob}")
jq -e '
  .architecture == "amd64" and .os == "linux" and
  (.config.Labels | .["containers.bootc"] == "1" and .["ostree.bootable"] == "true" and
    .["ostree.commit"] == null and .["ostree.final-diffid"] == null)
' "${oci}/blobs/sha256/${config#sha256:}" > /dev/null

# Wrap the unchanged manifest so skopeo --all uploads and reports the index.
index="${work}/index.json"
jq -c '{
  schemaVersion: 2, mediaType: "application/vnd.oci.image.index.v1+json",
  manifests: [.manifests[0] | {mediaType, digest, size, platform: {os:"linux", architecture:"amd64"}}]
}' "${oci}/index.json" > "${index}"
hash=$(sha256sum "${index}" | cut -d' ' -f1)
cp "${index}" "${oci}/blobs/sha256/${hash}"
jq -n --arg digest "sha256:${hash}" --argjson size "$(stat -c%s "${index}")" '{
  schemaVersion: 2, manifests: [{mediaType:"application/vnd.oci.image.index.v1+json", $digest, $size}]
}' > "${oci}/index.json"
