#!/usr/bin/env bash
set -euo pipefail

image=${1:?Usage: verify-openresty.sh IMAGE}
docker run --rm --network none -i "$image" sh -eu <<'VERIFY'
binary=/usr/local/openresty/nginx/sbin/nginx
test "$(readlink /usr/local/bin/nginx)" = "$binary"
test -s /usr/local/openresty/nginx/conf/mime.types
test -s /usr/local/openresty/nginx/conf/fastcgi_params

build=$(nginx -V 2>&1)
printf '%s\n' "$build"
for module in ngx_brotli ngx_http_geoip2_module headers-more-nginx-module \
    --with-stream --with-http_v2_module --with-http_v3_module --with-http_realip_module --with-http_stub_status_module
do
    printf '%s\n' "$build" | grep -Fq -- "$module" || {
        echo "Missing OpenResty module: $module" >&2
        exit 1
    }
done
ldd "$binary" | grep -F 'libmaxminddb.so'
luajit -e 'assert(jit.status())'
nginx -t

cat >/tmp/verify.conf <<'NGINX'
user nginx;
events {}
stream {}
http {
    include /usr/local/openresty/nginx/conf/mime.types;
    brotli on;
    brotli_static on;
    more_set_headers "X-Engine: OpenResty";
    init_by_lua_block { require "resty.core" }
    server {
        listen 8080;
        http2 on;
        location /status { stub_status; }
        location /php {
            include /usr/local/openresty/nginx/conf/fastcgi_params;
            fastcgi_pass unix:/tmp/php-fpm.sock;
        }
    }
}
NGINX
nginx -t -c /tmp/verify.conf
VERIFY
