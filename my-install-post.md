从安装脚本跑完到 `nack` 顺利进 XFCE 桌面，整个过程一共闯过了 **5 个关卡**。按时间线复盘如下：

---

### 一、 脱离 LiveCD，首次冷启动进入新系统

安装脚本在 `sync` 和 `umount -R /mnt` 之后执行 `poweroff` 卡住，属于 VMware 下 LiveCD 卸载 ISO 时的 ACPI 挂起，硬盘数据已经完整落盘。

1. **硬断电并断开 ISO**：在 VMware 菜单执行 **关闭电源 (Power Off)**，在虚拟机设置中取消勾选 CD/DVD 的 **启动时连接**，随后开机。
2. **确认引导与镜像版本**：通过 `systemd-boot` 进入命令行，以 `root` 登录后核验当前运行的 OCI 镜像：
```bash
bootc status

```


确认已正式运行在阿里云 ACR 的 `:latest` 镜像上。

---

### 二、 系统健康体检与 `/boot/efi` 挂载排查

进入系统后，先检查后台服务与关键挂载点状态：

1. **检查失败服务与三大挂载点**：
```bash
systemctl --failed
for p in /boot /boot/efi /var; do findmnt "$p" || echo "NOT MOUNTED: $p"; done

```


结果显示 **0 个失败服务**，`/boot` 和 `/var` 均已正确挂载，唯独 `/boot/efi` 显示 `NOT MOUNTED`。

2. **定位原因**：
```bash
cat /etc/fstab && systemctl status boot-efi.mount --no-pager

```


发现 NixOS 开机激活阶段会把 `/etc/fstab` 重置为镜像内置的静态版本，因此没有生成 `boot-efi.mount` 单元（不影响后续 `bootc upgrade`，因为 `ostree-finalize-staged` 关机同步脚本会按卷标自动挂载 ESP）。

3. **验证 EFI 分区完好性并卸载**：
```bash
mkdir -p /boot/efi && mount -L EFI /boot/efi && findmnt /boot/efi && ls /boot/efi/loader/entries
umount /boot/efi

```


确认 `/dev/nvme0n1p1`（`vfat`）可读且 `ostree-1.conf` 完好无损。

---

### 三、 排查 `display-manager` 无法启动

尝试直接拉起桌面时报错 `Unit display-manager.service is masked`：

```bash
systemctl start display-manager
systemctl list-unit-files | grep -iE 'lightdm|gdm|sddm|display-manager'

```

确认底层没有独立的 `lightdm.service`，且 `display-manager.service` 因为 `bootc-system.nix` 中的 `enable = lib.mkForce false` 被软链到了 `/dev/null`，无法通过 `systemctl` 直接启动。

---

### 四、 补建 `nack` 账号并修正 NixOS Shell 路径

准备切到普通用户手动拉起桌面时，发现镜像内尚未预置 `nack` 账号：

1. **确认现有普通用户为空**：
```bash
awk -F: '$3 >= 1000 && $3 < 65534 {print $1, $3, $4, $6}' /etc/passwd

```


2. **创建 `nack` 并对齐 `/var/home/nack` 权限**：
```bash
useradd -M -u 1000 -g 100 -G wheel -d /home/nack -s /bin/bash nack
passwd nack
mkdir -p /var/home/nack
chown -R nack:users /var/home/nack

```


3. **解决 `Cannot execute /bin/bash`**：

NixOS 的 `bash` 位于 `/run/current-system/sw/bin/bash`，不在 `/bin/bash`。修正默认 Shell 后验证切换成功：
```bash
usermod -s "$(which bash)" nack
su - nack -c "whoami && pwd"

```


成功输出 `nack` 与 `/var/home/nack`。

---

### 五、 绕过 systemd 屏蔽，直接拉起 XFCE 桌面

由于 `startx` 和 `xinit` 不在系统默认 `PATH` 中，直接查找镜像内置的图形核心二进制文件：

1. **定位底层图形组件**：
```bash
command -v lightdm Xorg X startxfce4

```


确认 `/run/current-system/sw/bin/` 下 `lightdm`、`Xorg`、`X`、`startxfce4` 全部齐全。

2. **直接启动图形登录管理器**：
```bash
lightdm &

```


绕过被 `masked` 的 systemd unit，直接在 VMware 窗口拉起 LightDM 登录界面，输入 `nack` 账号密码，顺利进入 XFCE 桌面。

---

### 后续永久固化（只需改 2 处配置）

当前手动建好的 `nack` 账号会随 OSTree `/etc` 三方合并在升级中保留；如果希望下一次构建的新镜像开箱即用、彻底告别手动补丁，只需在仓库中补上这两处改动后执行一次 `bootc upgrade && reboot`：

* **`bootc-system.nix`**：删除 `systemd.services."display-manager".enable = lib.mkForce false;`（仅保留 `systemd.defaultUnit = lib.mkForce "multi-user.target";`），即可恢复默认命令行启动 + 按需 `sudo systemctl start display-manager` 开关桌面。
* **`configuration.nix`**：显式声明 `users.users.nack`（`uid = 1000`、`group = "users"`、`extraGroups = [ "wheel" "networkmanager" ]`）。
