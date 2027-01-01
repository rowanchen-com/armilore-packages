<h1 align="center">Armilore Packages</h1>

<p align="center">
  Precompiled standalone Linux runtime binary builders and release archive host for Armilore.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/rowanchen-com/armilore-packages?color=2563eb&style=flat-square" alt="Apache-2.0" /></a>
  <a href="https://github.com/rowanchen-com/armilore-packages/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/rowanchen-com/armilore-packages/ci.yml?branch=main&label=Builder%20CI&style=flat-square" alt="Builder CI" /></a>
  <img src="https://img.shields.io/badge/Baseline-AlmaLinux%209.6%20%28glibc%202.34%29-475569?style=flat-square" alt="AlmaLinux 9.6, glibc 2.34 baseline" />
  <img src="https://img.shields.io/badge/Arch-amd64%20%7C%20arm64-475569?style=flat-square" alt="Linux amd64 | arm64" />
</p>

<p align="center">
  <a href="README.md"><img alt="English" src="https://img.shields.io/badge/English-2563eb?style=for-the-badge" /></a>
  <a href="README_zh.md"><img alt="简体中文" src="https://img.shields.io/badge/简体中文-e2e8f0?style=for-the-badge" /></a>
</p>

---

## What is published

[Armilore](https://github.com/rowanchen-com/armilore) uses these releases for prebuilt installations. The workflow checks out the exact [app store](https://github.com/rowanchen-com/armilore-appstore) commit used to plan the build, including the shared recipes and source checksums.

All runtime builds call [builders/build.sh](builders/build.sh) with `PRODUCT`, `VERSION`, `SOURCE_SHA256` and `TARGET_ARCH`. The catalog selects the same build script as a local source installation. When pinning `ARMILORE_CATALOG_REF`, use a revision that provides `source_recipe` in `apps/shared/scripts/build.sh`.

[Runtime packages](.github/workflows/release.yml) runs on demand. Select a product and version. By default it builds and verifies both architectures and keeps the archives in Actions for seven days. Enable `publish` to update GitHub Releases.

| Product | `product` | Default tag | Archive per architecture |
|---|---|---|---|
| Nginx | `nginx` | `pkg-nginx-<version>` | `nginx-linux-<arch>.tar.gz` |
| PHP CLI and FPM | `php` | `pkg-php-<version>` | `php-<version>-linux-<arch>.tar.gz` |
| MySQL, MariaDB | `mysql`, `mariadb` | `pkg-<product>-<version>` | `<product>-<version>-linux-<arch>.tar.gz` |

Each release contains Linux archives for `amd64` and `arm64`, plus `VERSION` and `SHA256SUMS.txt`.

Both architectures build in `almalinux:9.6` with BaseOS, AppStream, CRB and extras pinned to AlmaLinux 9.6 Vault. The workflow enables CRB on demand. After installing `patchelf`, it disables EPEL for Nginx, MySQL and MariaDB. PHP keeps EPEL enabled for its build dependencies.

[bundle-libs.sh](builders/bundle-libs.sh) bundles non-glibc shared dependencies, including those of SQL plugins and private libraries, and sets relative library paths. If an ELF file requires a glibc version above `GLIBC_2.34`, the build reports the file, version and matching imported symbols, then fails. PHP includes headers, `php-config` and `phpize` for extension builds.

For each SQL version, verification requires `lib/.armilore-glibc` to contain `GLIBC_2.34` in both archives. Older Ubuntu builds lack this marker. Rebuild and verify both architectures before switching the live catalog.

## Publishing and initial cutover

1. Prepare the catalog revision first. Each `apps/<product>/versions/<version>/data.yml` needs an exact three-part version and the lowercase `source_sha256` of the official source archive used by that product’s recipe. The catalog revision must include the Rust validator, `Cargo.lock` and support for `--require-source`.
2. Set the Actions repository variable `ARMILORE_CATALOG_REF` here to the catalog commit SHA used for this build. By default [ci.yml](.github/workflows/ci.yml) reads `main`. The catalog job runs with read-only permissions. No cross-repository write token is required.
3. Pull requests to `main` run validation automatically. For a standalone check, run [Validate Builders](https://github.com/rowanchen-com/armilore-packages/actions/workflows/ci.yml). To build, run [Runtime packages](https://github.com/rowanchen-com/armilore-packages/actions/workflows/release.yml) manually on `main` with `version` set to `default`, `all` or one exact version.
4. Check both archives, `VERSION` and the checksums on each public release before switching the live catalog. Merge the prepared catalog revision, clear any temporary ref, and sync the panel.

[Each version](.github/workflows/build.yml) has its own two native build jobs and a publisher. A failed version does not block another. Only the publisher receives write permission. It verifies the version files and ELF architectures, then [stages the assets](builders/publish.sh) and checks GitHub's digests before replacing the previous files. A forced interruption can leave `pending-` or `previous-` assets. Check the run log and the checksums before restoring names or retrying. Rebuilding a tag requires editable releases.

The runtime checksum catches mismatched downloads. It does not authenticate the publisher independently of the release host. The catalog's `source_sha256` pins the upstream source, which differs from the final archive.

## License

Armilore Packages © 2026 Rowan Chen. The build scripts and workflows in this repository use the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for attribution. The app store recipes, packaged software and bundled dependencies retain their own licenses.
