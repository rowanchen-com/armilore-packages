# syntax=docker/dockerfile:1
ARG VERSION=8.6.1
FROM php:${VERSION}-fpm

LABEL org.opencontainers.image.source="https://github.com/armilore/containers"

COPY --from=ghcr.io/php/pie:bin /pie /usr/local/bin/pie
COPY --from=composer:2 /usr/bin/composer /usr/local/bin/composer

RUN <<'BUILD'
set -eu
chmod 0755 /usr/local/bin/pie /usr/local/bin/composer
saved_packages="$(apt-mark showmanual)"
apt-get update
apt-get install -y --no-install-recommends \
    libfreetype-dev libicu-dev libjpeg62-turbo-dev libmagickwand-dev \
    libonig-dev libpng-dev libpq-dev libtool libwebp-dev libxml2-dev \
    libxslt1-dev libzip-dev unzip

# The 8.4 image already enables OPcache. PHP 8.5 and newer build it in.
# PHP 8.6 FPM no longer enables mbstring by default.
set -- pdo_mysql mysqli pdo_pgsql gd zip intl bcmath exif sockets soap xsl calendar gettext
if ! php -r 'exit(extension_loaded("mbstring") ? 0 : 1);'; then
    set -- "$@" mbstring
fi
docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp
docker-php-ext-install -j"$(nproc)" "$@"
docker-php-source delete

# PIE uses docker-php-ext-enable in the official PHP images.
pie install --no-interaction --no-cache phpredis/phpredis:6.4.0
case "$PHP_VERSION" in
    # Match Imagick/imagick#795 until the next stable release.
    8.6.*) export CPPFLAGS="$PHP_CPPFLAGS -DXtOffsetOf=offsetof" ;;
esac
pie install --no-interaction --no-cache imagick/imagick:3.8.1

# Retain the packages supplying the installed modules' shared libraries.
apt-mark auto '.*' >/dev/null
apt-mark manual $saved_packages >/dev/null
ldd "$(php-config --extension-dir)"/*.so \
    | awk '$2 == "=>" && $3 ~ /^\// { sub("^/(usr/)?", "", $3); print "*" $3 }' \
    | sort -u | xargs -r dpkg-query --search \
    | awk 'sub(":$", "", $1) { print $1 }' \
    | sort -u | xargs -r apt-mark manual
apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false
rm -rf /var/lib/apt/lists/* /tmp/* /root/.cache

# Keep extension activation independent of a mounted conf.d directory.
mv "$PHP_INI_DIR/conf.d" "$PHP_INI_DIR/extensions.d"
mkdir "$PHP_INI_DIR/conf.d"
cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
BUILD

ENV PHP_INI_SCAN_DIR=/usr/local/etc/php/extensions.d:/usr/local/etc/php/conf.d
CMD ["php-fpm", "-F"]
