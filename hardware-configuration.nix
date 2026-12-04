# hardware-configuration.nix
{ config, lib, pkgs, modulesPath, ... }:

{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  # 补充 nvme 控制器与 btrfs 文件系统驱动，确保 initrd 能识别 nvme0n1p3
  boot.initrd.availableKernelModules = [
    "ata_piix"
    "mptspi"
    "uhci_hcd"
    "ehci_pci"
    "ahci"
    "nvme"
    "sd_mod"
    "sr_mod"
    "btrfs"
  ];
  boot.initrd.kernelModules = [ "btrfs" ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  # 开启 Btrfs 支持（确保 initrd 打包 btrfs.ko 及相关工具）
  boot.supportedFilesystems = [ "btrfs" "ext4" ];

  system.fsPackages = [ pkgs.open-vm-tools ];

  systemd.services.mount-hgfs = {
    description = "Mount VMware HGFS Shared Folder";
    after = [ "local-fs.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig = {
      ConditionVirtualization = "vmware";
    };
    serviceConfig = {
      Type = "forking";
      ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p /mount/hgfs";
      ExecStart = "${pkgs.open-vm-tools}/bin/vmhgfs-fuse .host:/VMshare /mount/hgfs -o allow_other,uid=1000,gid=100";
      ExecStop = "${pkgs.util-linux}/bin/umount /mount/hgfs";
      Restart = "on-failure";
    };
  };

  networking.useDHCP = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
