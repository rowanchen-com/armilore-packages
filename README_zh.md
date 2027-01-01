<h1 align="center">Armilore Packages</h1>

<p align="center">
  Armilore 独立预编译 Linux 运行时构建脚本与二进制分发仓库。
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/rowanchen-com/armilore-packages?color=2563eb&style=flat-square" alt="Apache-2.0" /></a>
  <a href="https://github.com/rowanchen-com/armilore-packages/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/rowanchen-com/armilore-packages/ci.yml?branch=main&label=Builder%20CI&style=flat-square" alt="Builder CI" /></a>
  <img src="https://img.shields.io/badge/Baseline-AlmaLinux%209.6%20%28glibc%202.34%29-475569?style=flat-square" alt="AlmaLinux 9.6、glibc 2.34 基线" />
  <img src="https://img.shields.io/badge/Arch-amd64%20%7C%20arm64-475569?style=flat-square" alt="Linux amd64 | arm64" />
</p>

<p align="center">
  <a href="README.md"><img alt="English" src="https://img.shields.io/badge/English-e2e8f0?style=for-the-badge" /></a>
  <a href="README_zh.md"><img alt="简体中文" src="https://img.shields.io/badge/简体中文-2563eb?style=for-the-badge" /></a>
</p>

---

## 分发内容

[Armilore](https://github.com/rowanchen-com/armilore) 在选择预编译包时下载本仓库的 Release。构建和安装使用 [armilore-appstore](https://github.com/rowanchen-com/armilore-appstore) 的同一套编译配方。每次发布固定商店提交、产品版本和源码校验值。

所有运行时都通过 [builders/build.sh](builders/build.sh) 构建，统一传入 `PRODUCT`、`VERSION`、`SOURCE_SHA256` 和 `TARGET_ARCH`。商店负责选择编译脚本，主机源码安装也使用同一套逻辑。指定 `ARMILORE_CATALOG_REF` 时，请选用 `apps/shared/scripts/build.sh` 中已提供 `source_recipe` 的商店提交。

[Runtime packages](.github/workflows/release.yml) 按需运行。选好产品和版本后，默认只构建并校验两个架构的文件，产物在 Actions 保留 7 天。需要发布到 GitHub Releases 时勾选 `publish`。

| 产品 | `product` | 默认标签 | 每种架构的压缩包 |
|---|---|---|---|
| Nginx | `nginx` | `pkg-nginx-<版本>` | `nginx-linux-<架构>.tar.gz` |
| PHP CLI 与 FPM | `php` | `pkg-php-<版本>` | `php-<版本>-linux-<架构>.tar.gz` |
| MySQL、MariaDB | `mysql`、`mariadb` | `pkg-<产品>-<版本>` | `<产品>-<版本>-linux-<架构>.tar.gz` |

每个 Release 提供 Linux `amd64` 和 `arm64` 两份压缩包，另附 `VERSION` 和 `SHA256SUMS.txt`。

两个架构都在 `almalinux:9.6` 容器中构建，BaseOS、AppStream、CRB 和 extras 固定使用 AlmaLinux 9.6 Vault 源，CRB 按需启用。安装 `patchelf` 后，Nginx、MySQL 和 MariaDB 的构建会禁用 EPEL，PHP 则保留 EPEL 以安装编译依赖。

[依赖打包脚本](builders/bundle-libs.sh) 设置相对库路径，随包附带 glibc 以外的动态依赖，包括 SQL 插件和私有库的依赖。若 ELF 文件要求的 glibc 版本高于 `GLIBC_2.34`，构建会列出文件、版本和对应的导入符号并报错退出。PHP 包保留头文件、`php-config` 和 `phpize`，可用于编译扩展。

每个 SQL 版本的两个架构都必须通过校验，压缩包内的 `lib/.armilore-glibc` 必须标记为 `GLIBC_2.34`。旧版 Ubuntu 构建缺少此标记，切换线上商店前需按版本重建并验证两种架构。

## 首次切换与后续发布

1. 先准备商店版本。每个 `apps/<应用>/versions/<版本>/data.yml` 声明三段式完整版本号和小写 `source_sha256`。校验值对应各编译配方使用的官方源码包。商店仓库须包含 Rust 校验器、`Cargo.lock` 并支持 `--require-source`。
2. 首次切换时，可在本仓库的 Actions 变量中把 `ARMILORE_CATALOG_REF` 设为公开商店仓库中已准备好的提交 SHA。[读取清单的工作流](.github/workflows/ci.yml) 默认读取 `main`，只需要读权限，无需跨仓库写入令牌。
3. 面向 `main` 的 PR 自动校验。单独检查时可手动运行 [Validate Builders](https://github.com/rowanchen-com/armilore-packages/actions/workflows/ci.yml)。需要构建时，在 `main` 手动运行 [Runtime packages](https://github.com/rowanchen-com/armilore-packages/actions/workflows/release.yml)，指定 `version` 为 `default`（默认版本）、`all` 或完整版本号。
4. 逐个确认公开 Release 中有两份压缩包、`VERSION` 和校验清单，再将商店变更合入主分支，清除临时指定的提交并同步面板。迁移期间保留旧下载地址，供仍使用旧脚本的面板使用。

[每个版本](.github/workflows/build.yml) 独立构建和发布。某个版本失败时，其他版本可以继续。只有发布任务有写权限。它会检查内外版本文件和 ELF 架构，再由[发布脚本](builders/publish.sh) 上传临时文件、核对 GitHub 返回的摘要，最后切换正式文件名。强制中断可能留下 `pending-` 或 `previous-` 文件，恢复名称或重试前请先核对运行日志和校验清单。同标签重建要求 Release 可编辑。

安装包的校验和用于发现下载内容错配，无法独立证明发布者身份。商店的 `source_sha256` 校验的是上游源码，不能用来校验编译后的安装包。

## 开源协议

Armilore Packages © 2026 Rowan Chen。本仓库的构建脚本和工作流采用 [Apache License 2.0](LICENSE)，作者署名见 [NOTICE](NOTICE)。商店配方、打包的软件和依赖沿用各自的许可证。
