# 构建工具

nix-build + *.nix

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

