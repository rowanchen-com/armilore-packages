# Armilore Containers

[Armilore](https://armilore.com) · [中文](README_zh.md) · [Panel](https://github.com/armilore/armilore) · [App store](https://github.com/armilore/appstore)

These Linux images run the web engine and PHP pools managed by the panel. Compose definitions and persistent configuration live in the app store.

| Image | Version list | Runtime |
| --- | --- | --- |
| `ghcr.io/armilore/openresty:<version>` | [OpenResty](images/openresty/versions.json) | Nginx CLI, HTTP/2 and HTTP/3, LuaJIT, Brotli, GeoIP2 and stream |
| `ghcr.io/armilore/php:<version>-fpm` | [PHP](images/php/versions.json) | Official Debian FPM, bundled extensions, PIE and Composer |

## Modules and extensions

The [OpenResty image](images/openresty) keeps HTTP/2, HTTP/3, LuaJIT, stream and WebDAV support in the engine. Its `/usr/local/openresty/nginx/modules/manifest.json` lists five dynamic module groups. The app store loads Brotli and GeoIP2 by default. Instances can also enable RTMP, extended WebDAV and HTTP response substitutions. The image check loads the modules and validates status and TLS rejection directives.

The [PHP image](images/php) lists core and optional extensions in `/usr/local/etc/php/available-extensions.json`. Check `prebuilt` for the selected PHP version before enabling a module. PHP scans `extensions.d` for core modules, `extensions-enabled` for persistent instance choices, then `conf.d` for user settings. Custom PIE packages belong in a derived instance image. See [NOTICE](NOTICE) for upstream credits.

## Updating an image

1. Check the [OpenResty downloads](https://openresty.org/en/download.html) or the [official PHP tags](https://github.com/docker-library/official-images/blob/master/library/php) for Linux amd64 and arm64. Keep one numeric patch version per supported series. Update the checks alongside the Dockerfile.
2. Open a PR into `main` or run [CI](.github/workflows/ci.yml) manually. Both architectures build on native runners and execute the corresponding [runtime check](checks) without registry writes.
3. On `main`, dispatch [Release](.github/workflows/release.yml). Choose `all`, `openresty` or `php`. Leave `version` blank or enter one exact numeric version without the FPM suffix. Publishing defaults to off.
4. With `publish` enabled, the workflow uploads verified images to GHCR only after the entire matrix passes. It assembles a two-platform OCI index for each exact tag and its series alias (e.g. `8.5-fpm`). Set each new GitHub package to **Public** and verify anonymous pulls before updating the catalog.

The PHP build passes the read-only Actions token to PIE via a BuildKit `COMPOSER_AUTH` secret to avoid anonymous GitHub API limits. Only the publish job has package write permission. Keep the source link pointing to [armilore/containers](https://github.com/armilore/containers).

[Apache-2.0](LICENSE) applies to these build definitions. Image contents retain their upstream licenses.
