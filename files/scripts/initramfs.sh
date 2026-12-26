#!/usr/bin/env bash
set -euo pipefail

# Rebuild the initramfs without GPU drivers. With them it is 240 MB, 106 MB of
# that NVIDIA firmware, which GRUB and the kernel read on every boot. The root
# filesystem also had to wait about 6 s for amdgpu. Now udev loads amdgpu from
# the root filesystem while the services start, and GDM waits for the GPU.
gpu_drivers=(amdgpu radeon nouveau nova_core nova_drm i915 xe)
echo "omit_drivers+=\" ${gpu_drivers[*]} \"" > /usr/lib/dracut/dracut.conf.d/95-no-gpu-drivers.conf

# Plymouth falls back to simpledrm after 8 s without a GPU, and the switch to
# amdgpu then blanks the screen (see plymouth.use-simpledrm in config.yml).
plymouth=/usr/share/plymouth/plymouthd.defaults
grep -q '^DeviceTimeout=' "${plymouth}"
sed -i 's/^DeviceTimeout=.*/DeviceTimeout=20/' "${plymouth}"

# /root links to /var/roothome, which the base image doesn't have
mkdir -p /var/roothome

kernels=(/usr/lib/modules/*/)
if [[ ${#kernels[@]} -ne 1 ]]; then
    echo "Expected one kernel, found: ${kernels[*]}" >&2
    exit 1
fi
kver="$(basename "${kernels[0]}")"
initramfs="/usr/lib/modules/${kver}/initramfs.img"
dracut --force --no-hostonly --reproducible --add ostree --tmpdir /tmp --kver "${kver}" "${initramfs}"
chmod 0600 "${initramfs}"

# A broken initramfs doesn't boot, so check it here.
contents="$(lsinitrd "${initramfs}")"
for file in ostree-prepare-root plymouthd nvme.ko; do
    if ! grep -qF "/${file}" <<< "${contents}"; then
        echo "${file} is missing from the initramfs" >&2
        exit 1
    fi
done
for driver in "${gpu_drivers[@]}"; do
    if grep -qF "/${driver}.ko" <<< "${contents}"; then
        echo "${driver} is still in the initramfs" >&2
        exit 1
    fi
done
du -h "${initramfs}"
