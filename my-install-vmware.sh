sudo -i

cat << 'EOF' > /tmp/install-vmware.sh
#!/usr/bin/env bash
set -euxo pipefail

# 1. 指定目标磁盘（VMware SCSI 盘通常为 /dev/sda，NVMe 盘为 /dev/nvme0n1）
DISK="/dev/sda"
IMAGE_URI="docker://ghcr.io/edwardwoodhub/my-nixos-cli-bootc-vm:latest"

# 自动适配 sda1/sda2 与 nvme0n1p1/nvme0n1p2 分区命名
if [[ "$DISK" == *"nvme"* ]]; then
  P1="${DISK}p1"
  P2="${DISK}p2"
else
  P1="${DISK}1"
  P2="${DISK}2"
fi

# 2. GPT 分区与格式化（512MB FAT32 EFI + 剩余空间 ext4 root）
parted -s "$DISK" mklabel gpt
parted -s "$DISK" mkpart EFI fat32 1MiB 513MiB
parted -s "$DISK" set 1 esp on
parted -s "$DISK" mkpart primary ext4 513MiB 100%
partprobe "$DISK" || true
udevadm settle || sleep 2

mkfs.fat -F32 -n EFI "$P1"
mkfs.ext4 -F -q -L root "$P2"

mount -t ext4 "$P2" /mnt
mkdir -p /mnt/boot/efi
mount -t vfat "$P1" /mnt/boot/efi

ROOT_UUID=$(blkid -s UUID -o value "$P2")
BOOT_UUID=$(blkid -s UUID -o value "$P1")

# 3. 准备 ostree 运行时配置与 bootupctl 占位
rm -rf /etc/ostree
mkdir -p /etc/ostree /tmp/bin
printf '[composefs]\nenabled = no\n\n[root]\ntransient = true\n' > /etc/ostree/prepare-root.conf
printf '#!/bin/sh\nexit 0\n' > /tmp/bin/bootupctl
chmod +x /tmp/bin/bootupctl
export PATH="/tmp/bin:$PATH"

# 4. 拉取最新 OCI 镜像并直装到文件系统
bootc install to-filesystem \
  --source-imgref "$IMAGE_URI" \
  --stateroot nixos \
  --generic-image \
  --karg="root=UUID=${ROOT_UUID}" \
  --karg="rw" \
  --karg="init=/usr/nixos-toplevel/init" \
  --karg="console=tty0" \
  --karg="systemd.gpt_auto=0" \
  /mnt

# 5. 初始化 /var 持久化目录与修正部署 fstab/权限
mount -o remount,rw /mnt
ostree config --repo=/mnt/ostree/repo set sysroot.bootloader none

DEPLOY_DIR=$(ls -d /mnt/ostree/deploy/nixos/deploy/*.0 | head -n 1)
STATEROOT_VAR="/mnt/ostree/deploy/nixos/var"
mkdir -p "${STATEROOT_VAR}/home/nack" "${STATEROOT_VAR}/roothome" "${STATEROOT_VAR}/opt" "${STATEROOT_VAR}/srv" "${STATEROOT_VAR}/mnt/hgfs" "${STATEROOT_VAR}/usrlocal"
chown 1000:100 "${STATEROOT_VAR}/home/nack"
chmod 0700 "${STATEROOT_VAR}/home/nack" "${STATEROOT_VAR}/roothome"

chattr -R -i "${DEPLOY_DIR}" 2>/dev/null || true

rm -f "${DEPLOY_DIR}/etc/fstab"
printf 'UUID=%s / ext4 defaults 0 1\nUUID=%s /sysroot ext4 defaults 0 0\n/sysroot/boot /boot none bind,x-systemd.requires=/sysroot 0 0\nUUID=%s /boot/efi vfat umask=0077,x-systemd.requires=/boot 0 2\n' \
  "$ROOT_UUID" "$ROOT_UUID" "$BOOT_UUID" > "${DEPLOY_DIR}/etc/fstab"
chmod 0644 "${DEPLOY_DIR}/etc/fstab"

chown 0:0 "${DEPLOY_DIR}/etc/passwd" "${DEPLOY_DIR}/etc/group" "${DEPLOY_DIR}/etc/shadow"
chmod 0644 "${DEPLOY_DIR}/etc/passwd" "${DEPLOY_DIR}/etc/group"
chmod 0640 "${DEPLOY_DIR}/etc/shadow"

chattr +i "${DEPLOY_DIR}" 2>/dev/null || true

# 6. 安装 systemd-boot 并同步内核与 BLS 条目到 ESP
bootctl --esp-path=/mnt/boot/efi install

mkdir -p /mnt/boot/efi/loader/entries
cp -rf /mnt/boot/ostree /mnt/boot/efi/
cp -pf /mnt/boot/loader/entries/* /mnt/boot/efi/loader/entries/ 2>/dev/null || true

sed -i 's| /boot/ostree/| /ostree/|g' /mnt/boot/efi/loader/entries/*.conf
printf 'default ostree-1.conf\ntimeout 3\nconsole-mode max\n' > /mnt/boot/efi/loader/loader.conf

sync
umount -R /mnt
echo ">>> 安装完成！请执行 poweroff 关机，移除 ISO 后再开机。"
EOF

chmod +x /tmp/install-vmware.sh
bash /tmp/install-vmware.sh
