<?php

declare(strict_types=1);

// Build and describe the same set of modules. Never silently omit a failed build.
function run(string ...$command): void
{
    $process = proc_open($command, [STDIN, STDOUT, STDERR], $pipes);
    if (!$process || proc_close($process) !== 0) {
        throw new RuntimeException('Failed to run ' . implode(' ', $command));
    }
}

function prepareIgbinary(string $version): void
{
    // Install the checksummed upstream source via a local PIE path repository.
    // The first upstream tag with composer.json is still a release candidate.
    $path = '/tmp/igbinary';
    mkdir($path);
    run('tar', '-xzf', '/igbinary.tar.gz', '--strip-components=1', '-C', $path);
    if (PHP_VERSION_ID >= 80500) {
        // Backport the renamed header from igbinary/igbinary@edda7101.
        run('sed', '-i', 's|ext/standard/php_smart_string.h|Zend/zend_smart_string.h|',
            "$path/src/php7/php_igbinary.h");
    }
    file_put_contents("$path/composer.json", json_encode([
        'name' => 'igbinary/igbinary',
        'version' => $version,
        'type' => 'php-ext',
        'php-ext' => ['extension-name' => 'igbinary'],
    ], JSON_THROW_ON_ERROR));
    run('pie', 'repository:add', '--no-interaction', 'path', $path);
}

$jobs = '-j' . $argv[1];
$core = ['opcache', 'pdo_mysql', 'mysqli', 'pdo_pgsql', 'mbstring', 'gd', 'zip', 'intl', 'bcmath', 'exif'];
$bundled = [
    'sockets' => 'network', 'soap' => 'network', 'xsl' => 'data',
    'calendar' => 'system', 'gettext' => 'system', 'pcntl' => 'system',
    'gmp' => 'system', 'shmop' => 'system', 'sysvmsg' => 'system',
    'sysvsem' => 'system', 'sysvshm' => 'system', 'ldap' => 'network',
    'pgsql' => 'database',
];

// PHP 8.4 FPM enables OPcache as a shared library. Newer releases build
// it in. The 8.6 image no longer includes mbstring by default.
$missing = array_filter($core, static fn ($name) =>
    !extension_loaded($name === 'opcache' ? 'Zend OPcache' : $name));
run('docker-php-ext-install', $jobs, ...$missing);
// The official installer also enables each .so. Redirect those entries out
// of all scanned directories so every optional module can load independently.
run('docker-php-ext-install', $jobs, '--ini-name', '/tmp/optional.ini', ...array_keys($bundled));

// Stable releases only. The older releases below still use APIs removed in
// PHP 8.6 or explicitly require PHP <8.6. Build APCu last to avoid implicit
// serializer dependencies in igbinary, msgpack and zstd.
$php85OrEarlier = PHP_VERSION_ID < 80600;
$packages = [
    'redis' => ['cache', 'phpredis/phpredis', '6.4.0', true],
    'imagick' => ['media', 'imagick/imagick', '3.8.1', true],
    'memcached' => ['cache', 'php-memcached/php-memcached', '3.4.0', $php85OrEarlier],
    'igbinary' => ['data', 'igbinary/igbinary', '3.2.16', $php85OrEarlier],
    'msgpack' => ['data', 'msgpack/msgpack-php', '3.0.2', true],
    'zstd' => ['compression', 'kjdev/zstd', '0.20.0', true],
    'yaml' => ['data', 'pecl/yaml', '2.3.0', $php85OrEarlier],
    'mongodb' => ['database', 'mongodb/mongodb-extension', '2.6.0', true],
    'amqp' => ['network', 'php-amqp/php-amqp', '2.3.0', true],
    'swoole' => ['async', 'swoole/swoole', '6.3.3', $php85OrEarlier],
    'xdebug' => ['debug', 'xdebug/xdebug', '3.5.3', $php85OrEarlier],
    'xlswriter' => ['media', 'viest/xlswriter', '3.0.0', $php85OrEarlier],
    'apcu' => ['cache', 'apcu/apcu', '5.2.0', true],
];

$optional = [];
foreach ($bundled as $name => $category) {
    $optional[] = [
        'name' => $name, 'module' => $name, 'file' => "$name.so",
        'category' => $category, 'pie' => null, 'prebuilt' => true,
    ];
}
foreach ($packages as $name => [$category, $pie, $version, $prebuilt]) {
    $optional[] = [
        'name' => $name, 'module' => $name, 'file' => "$name.so",
        'category' => $category, 'pie' => $pie, 'prebuilt' => $prebuilt,
    ];
    if (!$prebuilt) {
        continue;
    }
    if ($name === 'igbinary') {
        prepareIgbinary($version);
    }
    $options = $name === 'zstd' ? ['--with-libzstd'] : [];
    $install = ['pie', 'install', $jobs, '--no-interaction', '--no-cache', '--skip-enable-extension'];
    if ($name === 'imagick' && !$php85OrEarlier) {
        // Match Imagick/imagick#795 without changing flags for later builds.
        array_unshift($install, 'env', 'CPPFLAGS=' . getenv('PHP_CPPFLAGS') . ' -DXtOffsetOf=offsetof');
    }
    run(...[...$install, "$pie:$version", ...$options]);
}

foreach ($optional as $item) {
    $path = ini_get('extension_dir') . '/' . $item['file'];
    if (is_file($path) !== $item['prebuilt']) {
        throw new RuntimeException("Unexpected extension inventory for $path");
    }
}
$manifest = json_encode(compact('core', 'optional'), JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_PRETTY_PRINT);
if (file_put_contents(getenv('PHP_INI_DIR') . '/available-extensions.json', $manifest . "\n") === false) {
    throw new RuntimeException('Cannot write PHP extension manifest');
}
