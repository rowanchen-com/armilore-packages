# Armilore 容器镜像

[官网](https://armilore.com) · [English](README.md) · [面板](https://github.com/armilore/armilore) · [应用商店](https://github.com/armilore/appstore)

本仓库为面板提供 Linux Web 引擎和 PHP 运行时。应用商店维护 Compose 清单和持久化配置。

| 镜像 | 版本清单 | 运行环境 |
| --- | --- | --- |
| `ghcr.io/armilore/openresty:<version>` | [OpenResty](images/openresty/versions.json) | Nginx 命令行、HTTP/2 与 HTTP/3、LuaJIT、Brotli、GeoIP2 和 stream |
| `ghcr.io/armilore/php:<version>-fpm` | [PHP](images/php/versions.json) | 官方 Debian FPM、预装扩展、PIE 与 Composer |

## 动态模块与扩展

[OpenResty 镜像](images/openresty)保留 HTTP/2、HTTP/3、LuaJIT、stream 和 WebDAV 支持。`/usr/local/openresty/nginx/modules/manifest.json` 列出五组动态模块。商店默认启用 Brotli 与 GeoIP2，实例还可选用 RTMP、WebDAV 扩展和 HTTP 响应内容替换。镜像检查会加载模块并校验连接状态与拒绝 TLS 握手指令。

[PHP 镜像](images/php)在 `/usr/local/etc/php/available-extensions.json` 列出核心与可选扩展。启用前请按 PHP 版本查看 `prebuilt` 标记。PHP 依次读取 `extensions.d` 中的核心模块、`extensions-enabled` 中持久化的实例选择和 `conf.d` 中的用户配置。自定义 PIE 包在实例派生镜像中安装。上游署名见 [NOTICE](NOTICE)。

## 更新镜像

1. 在 [OpenResty 下载页](https://openresty.org/en/download.html) 或 [PHP 官方清单](https://github.com/docker-library/official-images/blob/master/library/php)核对 Linux amd64 和 arm64 的版本。每个支持系列只保留一个数字补丁版本。同步更新 Dockerfile 和校验脚本。
2. 面向 `main` 提交 PR 或手动运行 [CI](.github/workflows/ci.yml)。两个架构分别在原生运行器上构建并执行[运行时检查](checks)，不写入镜像仓库。
3. 在 `main` 手动运行 [Release](.github/workflows/release.yml)。选择 `all`、`openresty` 或 `php`。版本留空表示全选，也可填写不含 FPM 后缀的完整数字版本。默认关闭发布。
4. 开启 `publish` 后，全部构建和校验通过才会将验证过的镜像上传到 GHCR，为精确版本和系列别名（如 `8.5-fpm`）合并双架构 OCI 索引。首次发布时将对应的 GitHub Packages 设为 **Public**，确认可匿名拉取再更新商店。

PHP 构建通过 BuildKit 的 `COMPOSER_AUTH` 密钥向 PIE 传递 Actions 临时只读令牌，避免触发 GitHub 匿名 API 限流。仅发布任务具有软件包写权限。镜像来源指向 [armilore/containers](https://github.com/armilore/containers)。

构建文件采用 [Apache-2.0](LICENSE)，镜像内软件遵循各自的上游许可证。
