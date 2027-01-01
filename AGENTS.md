# Armilore 容器镜像协作约定

- 本仓库为 `armilore/containers`，仅构建和校验多架构镜像。Compose 清单与生命周期归 `armilore/appstore`，面板归 `armilore/armilore`。
- 核实上游版本与双架构支持后更新 `images/<name>/versions.json`，每个系列仅保留最新稳定补丁。同步维护 Dockerfile、`checks/` 与商店精确版本。
- OpenResty 保留 Nginx CLI、LuaJIT、Brotli、GeoIP2 与 stream。PHP 使用官方 FPM、内置扩展工具与 PHP Foundation PIE。
- 普通分支推送不触发 Actions。面向 main 的 PR 或手动运行 ci.yml 时在 amd64 和 arm64 分别构建验证，不发布。
- 仅在 main 手动运行 release.yml，默认只验证。用户明确要求发布时才开启 publish，两个架构都通过后才能向 `ghcr.io/armilore` 发布。
- 本地默认只做静态检查，构建与运行测试交给 Actions。变更工作流时同步维护中英文说明。
