# 构建工具

nix-build + *.nix

## 如何修改构建版本？

只需修改 build.yml 中的 NIX_CHANNEL（例如改为 nixos-26.11 或 nixos-unstable），并同步更新 image.nix 里 /usr/lib/os-release 的版本号文本即可。

# 基座

nixpkgs

# 构建产物

(1) OCI镜像

(2) 分片LiveCD

# 推送方式

(1) 本地的各个Layer Blob，直接推送到GHCR

(2) 从GHCR传输到ACR

# 部署方式

(1) 采用bootc upgrade，可增量拉取镜像层。

