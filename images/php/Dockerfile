# syntax=docker/dockerfile:1
ARG VERSION=8.6.1

# The 3.2.16 release predates igbinary's PIE metadata.
FROM scratch AS igbinary
ADD --checksum=sha256:941f1cf2ccbecdc1c221dbfae9213439d334be5d490a2f3da2be31e8a00b0cdb \
    https://codeload.github.com/igbinary/igbinary/tar.gz/refs/tags/3.2.16 /igbinary.tar.gz

FROM php:${VERSION}-fpm

LABEL org.opencontainers.image.source="https://github.com/armilore/containers"

COPY --from=ghcr.io/php/pie:bin /pie /usr/local/bin/pie
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

RUN --mount=type=bind,source=extensions.php,target=/build-extensions.php \
    --mount=type=secret,id=composer_auth,env=COMPOSER_AUTH \
    --mount=type=bind,from=igbinary,source=/igbinary.tar.gz,target=/igbinary.tar.gz <<'BUILD'
set -eu
chmod 0755 /usr/local/bin/pie /usr/local/bin/composer
saved_packages="$(apt-mark showmanual)"
apt-get update
apt-get install -y --no-install-recommends \
    libfreetype-dev libgmp-dev libicu-dev libjpeg62-turbo-dev libldap-dev \
    libmagickwand-dev libmemcached-dev libonig-dev libpng-dev libpq-dev \
    librabbitmq-dev libsasl2-dev libssl-dev libtool libwebp-dev libxml2-dev \
    libxslt1-dev libyaml-dev libzip-dev libzstd-dev unzip zlib1g-dev

# Keep the configured LDAP sources across the separate core and optional
# install passes. The installer cleans sources it implicitly extracted.
docker-php-source extract
docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp
docker-php-ext-configure ldap --with-libdir="lib/$(dpkg-architecture -qDEB_HOST_MULTIARCH)" --with-ldap-sasl
export PIE_WORKING_DIRECTORY=/tmp/pie
php /build-extensions.php "$(nproc)"
docker-php-source delete

# Keep PIE's build tools for downstream images, plus the runtime libraries of
# every shared module, including ones that are disabled by default.
apt-mark auto '.*' >/dev/null
apt-mark manual $saved_packages libtool unzip >/dev/null
ldd "$(php-config --extension-dir)"/*.so \
    | awk '$2 == "=>" && $3 ~ /^\// { sub("^/(usr/)?", "", $3); print "*" $3 }' \
    | sort -u | xargs -r dpkg-query --search \
    | awk 'sub(":$", "", $1) { print $1 }' \
    | sort -u | xargs -r apt-mark manual
apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false
rm -rf /var/lib/apt/lists/* /tmp/* /root/.cache

# Only the official image defaults and the core extensions wrote to conf.d.
mv "$PHP_INI_DIR/conf.d" "$PHP_INI_DIR/extensions.d"
chmod 0444 "$PHP_INI_DIR/extensions.d/"*.ini "$PHP_INI_DIR/available-extensions.json"
chmod 0555 "$PHP_INI_DIR/extensions.d"
mkdir "$PHP_INI_DIR/extensions-enabled" "$PHP_INI_DIR/conf.d"
cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
BUILD

ENV PHP_INI_SCAN_DIR=/usr/local/etc/php/extensions.d:/usr/local/etc/php/extensions-enabled:/usr/local/etc/php/conf.d
CMD ["php-fpm", "-F"]
