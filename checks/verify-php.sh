#!/usr/bin/env bash
set -euo pipefail

image=${1:?Usage: verify-php.sh IMAGE}
docker run --rm --network none "$image" php-fpm -t

# Exercise mounted overrides without starting a service or writing host files.
docker run --rm -i --network none \
    --tmpfs /usr/local/etc/php/conf.d --tmpfs /usr/local/etc/php-fpm.d \
    "$image" sh -eu <<'CHECK'
cat > /usr/local/etc/php-fpm.d/www.conf <<'POOL'
[global]
error_log = /proc/self/fd/2
[www]
user = www-data
group = www-data
pm = static
pm.max_children = 1
listen = /run/php-fpm.sock
listen.mode = 0666
POOL
pool="$(php-fpm -tt 2>&1)" || { echo "$pool" >&2; exit 1; }
echo "$pool" | grep -F 'listen = /run/php-fpm.sock'
echo "$pool" | grep -F 'listen.mode = 0666'
echo 'memory_limit = 192M' > "$PHP_INI_DIR/conf.d/local.ini"
pie --version
composer --version
php <<'PHP'
<?php
if (ini_get('memory_limit') !== '192M') {
    throw new RuntimeException('PHP ignored conf.d/local.ini');
}
$required = [
    'pdo_mysql', 'mysqli', 'pdo_pgsql', 'gd', 'zip', 'intl', 'bcmath', 'exif',
    'Zend OPcache', 'sockets', 'soap', 'xsl', 'calendar', 'gettext', 'curl',
    'mbstring', 'xml', 'fileinfo', 'openssl', 'redis', 'imagick',
];
$missing = array_filter($required, static fn ($name) => !extension_loaded($name));
if ($missing) {
    file_put_contents('php://stderr', 'Missing PHP extensions: ' . implode(', ', $missing) . PHP_EOL);
    exit(1);
}
foreach (['FreeType Support', 'JPEG Support', 'PNG Support', 'WebP Support'] as $feature) {
    if (empty(gd_info()[$feature])) {
        throw new RuntimeException("GD lacks $feature");
    }
}
printf("PHP %s loaded all required extensions.\n", PHP_VERSION);
PHP
CHECK
