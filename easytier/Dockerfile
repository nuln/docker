# EasyTier 多架构镜像（linux/amd64 + linux/arm64）
#
# EASYTIER_VERSION 默认 latest：
#   - 本地 `docker build easytier` 不传参数 → 自动拉取最新稳定版；
#   - CI 解析最新版本号后通过 --build-arg 传入，保证镜像内容与版本 tag 一致；
#   - 复现或指定版本时可显式传入，例如 --build-arg EASYTIER_VERSION=2.6.4。
ARG ALPINE_VERSION=3.22
ARG EASYTIER_VERSION=latest

# ---- 构建阶段：拉取官方预编译二进制。下载工具不进最终镜像 ----
FROM alpine:${ALPINE_VERSION} AS build
ARG EASYTIER_VERSION
ARG TARGETARCH

RUN apk add --no-cache curl jq unzip

RUN set -eux; \
    case "$TARGETARCH" in \
      amd64) A=x86_64 ;; \
      arm64) A=aarch64 ;; \
      *) echo "unsupported arch: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    VERSION="${EASYTIER_VERSION#v}"; \
    if [ "$VERSION" = "latest" ] || [ -z "$VERSION" ]; then \
      VERSION="$(curl -fsSL --max-time 30 https://api.github.com/repos/EasyTier/EasyTier/releases/latest \
        | jq -r '.tag_name' | sed 's/^v//')"; \
    fi; \
    [ -n "$VERSION" ] && [ "$VERSION" != "null" ]; \
    NAME="easytier-linux-${A}"; \
    URL="https://github.com/EasyTier/EasyTier/releases/download/v${VERSION}/${NAME}-v${VERSION}.zip"; \
    curl -fsSL -o /tmp/easytier.zip "$URL"; \
    unzip -q /tmp/easytier.zip -d /tmp/extract; \
    mkdir -p /out; \
    for bin in easytier-core easytier-cli easytier-web easytier-web-embed; do \
      install -m755 "/tmp/extract/${NAME}/${bin}" "/out/${bin}"; \
    done

# ---- 运行阶段 ----
FROM alpine:${ALPINE_VERSION}

RUN apk add --no-cache ca-certificates tzdata tini

WORKDIR /app
COPY --from=build --chmod=755 /out/ /usr/local/bin/

ENV TZ=Asia/Shanghai

# tcp / udp / wg / ws / wss
EXPOSE 11010/tcp 11010/udp 11011/udp 11011/tcp 11012/tcp

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=5 \
  CMD ["/usr/local/bin/easytier-cli", "--rpc-portal", "127.0.0.1:15888", "--output", "json", "node", "info"]

ENTRYPOINT ["/sbin/tini", "--", "easytier-core"]
