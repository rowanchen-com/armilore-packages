#!/usr/bin/env bash
set -euo pipefail

image=${1:?Usage: verify-php.sh IMAGE}
docker run --rm --network none "$image" php-fpm -t
docker run --rm --network none "$image" sh -euc '
    test "$PHP_INI_SCAN_DIR" = "$PHP_INI_DIR/extensions.d:$PHP_INI_DIR/extensions-enabled:$PHP_INI_DIR/conf.d"
    test -z "$(find "$PHP_INI_DIR/extensions-enabled" "$PHP_INI_DIR/conf.d" -name "*.ini" -print)"
    test "$(stat -c %a "$PHP_INI_DIR/available-extensions.json")" = 444
'

# Exercise mounted overrides without starting a service or writing host files.
docker run --rm -i --network none \
    --tmpfs /usr/local/etc/php/conf.d --tmpfs /usr/local/etc/php/extensions-enabled \
    --tmpfs /usr/local/etc/php-fpm.d \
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
$manifest = json_decode(file_get_contents(getenv('PHP_INI_DIR') . '/available-extensions.json'),
    true, flags: JSON_THROW_ON_ERROR);
$core = [
    'opcache', 'pdo_mysql', 'mysqli', 'pdo_pgsql', 'mbstring', 'gd', 'zip', 'intl', 'bcmath', 'exif',
];
if ($manifest['core'] !== $core || !array_is_list($manifest['optional'])) {
    throw new RuntimeException('Unexpected PHP extension manifest');
}
foreach ([...$core, 'curl', 'xml', 'fileinfo', 'openssl'] as $name) {
    if (!extension_loaded($name === 'opcache' ? 'Zend OPcache' : $name)) {
        throw new RuntimeException("Missing core PHP extension $name");
    }
}
foreach (['FreeType Support', 'JPEG Support', 'PNG Support', 'WebP Support'] as $feature) {
    if (empty(gd_info()[$feature])) {
        throw new RuntimeException("GD lacks $feature");
    }
}

$bundled = [
    'sockets', 'soap', 'xsl', 'calendar', 'gettext', 'pcntl', 'gmp',
    'shmop', 'sysvmsg', 'sysvsem', 'sysvshm', 'ldap', 'pgsql',
];
$expected = [
    ...$bundled, 'redis', 'imagick', 'memcached', 'apcu', 'igbinary', 'msgpack',
    'zstd', 'yaml', 'mongodb', 'amqp', 'swoole', 'xdebug', 'xlswriter',
];
$unavailable = PHP_VERSION_ID >= 80600
    ? ['memcached', 'igbinary', 'yaml', 'swoole', 'xdebug', 'xlswriter']
    : [];
$names = array_column($manifest['optional'], 'name');
sort($names);
sort($expected);
if ($names !== $expected || count($manifest['optional']) !== count($expected)) {
    throw new RuntimeException('Missing, duplicate or unknown optional extension');
}
foreach ($manifest['optional'] as $item) {
    $name = $item['name'];
    $file = "$name.so";
    $prebuilt = !in_array($name, $unavailable, true);
    if ($item['module'] !== $name || $item['file'] !== $file || $item['prebuilt'] !== $prebuilt
        || !is_string($item['category']) || $item['category'] === '' || !array_key_exists('pie', $item)
        || (in_array($name, $bundled, true) ? $item['pie'] !== null
            : !preg_match('~^[a-z0-9._-]+/[a-z0-9._-]+$~D', $item['pie']))) {
        throw new RuntimeException("Invalid extension metadata for $name");
    }
    $path = ini_get('extension_dir') . '/' . $file;
    if (extension_loaded($name) || is_file($path) !== $prebuilt) {
        throw new RuntimeException("Unexpected file or activation state for $name");
    }
    if (!$prebuilt) {
        continue;
    }
    $libraries = [];
    exec('LC_ALL=C ldd ' . escapeshellarg($path) . ' 2>&1', $libraries, $status);
    if ($status !== 0 || str_contains(implode("\n", $libraries), 'not found')) {
        throw new RuntimeException("Broken dependencies for $file\n" . implode("\n", $libraries));
    }
    // PHP can exit successfully after failing to load an extension. Require
    // its actual module name in a fresh process with no other optional INIs.
    $directive = $name === 'xdebug' ? 'zend_extension' : 'extension';
    $modules = [];
    exec('php -d ' . escapeshellarg("$directive=$file") . ' -m 2>&1', $modules, $status);
    if ($status !== 0 || !in_array($name, $modules, true)) {
        throw new RuntimeException("Failed to load $file\n" . implode("\n", $modules));
    }
}
printf("PHP %s verified all core and %d optional extensions.\n", PHP_VERSION, count($names) - count($unavailable));
PHP
ini="$PHP_INI_DIR/extensions-enabled/10-redis.ini"
echo 'extension=redis.so' > "$ini"
php -r 'exit(extension_loaded("redis") ? 0 : 1);'
php-fpm -t
rm "$ini"
php -r 'exit(extension_loaded("redis") ? 1 : 0);'
CHECK
