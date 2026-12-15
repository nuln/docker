# EasyTier

基于官方预编译静态二进制打包的 EasyTier 多架构精简镜像（Alpine + `tini` + `tzdata` + `ca-certificates`），包含 `easytier-core`、`easytier-cli`、`easytier-web` 和 `easytier-web-embed`，默认入口为 `easytier-core`，可直接作为官方镜像的替代使用。

## 镜像与标签

- 镜像地址：`ghcr.io/nuln/easytier`
- 架构支持：`linux/amd64`、`linux/arm64`
- 标签策略：
  - `ghcr.io/nuln/easytier:latest`：最新稳定版
  - `ghcr.io/nuln/easytier:<version>`：对应 EasyTier 稳定版本号（如 `2.6.4`）

## 快速开始

使用 `docker-compose.yml`（推荐，默认 `network_mode: host` + TUN 设备）：

```bash
docker compose up -d
```

查看节点与对端状态：

```bash
docker exec -it easytier easytier-cli node info
docker exec -it easytier easytier-cli peer
```

如需运行 `easytier-web-embed` 等其他二进制，可覆盖 `entrypoint`：

```bash
docker run -d --name easytier-web \
  --entrypoint /sbin/tini \
  -p 11211:11211 \
  ghcr.io/nuln/easytier:latest -- easytier-web-embed
```

## 本地构建

```bash
# 默认构建最新稳定版
docker build -t easytier:local easytier

# 构建指定版本
docker build --build-arg EASYTIER_VERSION=2.6.4 -t easytier:2.6.4 easytier
```
