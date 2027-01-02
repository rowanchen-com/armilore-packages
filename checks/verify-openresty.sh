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
for module in headers-more-nginx-module --with-stream --with-stream_realip_module \
    --with-http_v2_module --with-http_v3_module --with-http_realip_module --with-http_stub_status_module \
    --with-http_gzip_static_module --with-http_sub_module --with-http_dav_module --with-pcre-jit
do
    printf '%s\n' "$build" | grep -Fq -- "$module" || {
        echo "Missing OpenResty module: $module" >&2
        exit 1
    }
done
nginx -t

modules=/usr/local/openresty/nginx/modules
test "$(stat -c %a "$modules/manifest.json")" = 444
# The standalone LuaJIT CLI needs an explicit path to OpenResty's bundled cjson.
LUA_CPATH='/usr/local/openresty/lualib/?.so;;' luajit - "$modules" >/tmp/modules.list <<'LUA'
assert(jit.status())
local json = require "cjson"
json.decode_invalid_numbers(false)
local file = assert(io.open(arg[1] .. "/manifest.json"))
local modules = json.decode(file:read("*a")).modules
file:close()
local expected = {
    ngx_brotli = {"ngx_http_brotli_filter_module.so", "ngx_http_brotli_static_module.so"},
    geoip2 = {"ngx_http_geoip2_module.so", "ngx_stream_geoip2_module.so"},
    rtmp = {"ngx_rtmp_module.so"},
    web_dav = {"ngx_http_dav_ext_module.so"},
    http_substitutions_filter = {"ngx_http_subs_filter_module.so"},
}
local order = 0
for _, module in ipairs(modules) do
    local name = module.name
    local files = assert(expected[name], "Unknown or duplicate module: " .. tostring(name))
    expected[name] = nil
    assert(module.build_mode == "dynamic", name)
    assert(module.default_enabled == (name == "ngx_brotli" or name == "geoip2"), name)
    assert(module.load_order > order and module.load_order % 1 == 0, name)
    order = module.load_order
    for _, lang in ipairs({"zh-CN", "en"}) do
        local text = module.description[lang]
        assert(type(text) == "string" and text:match("%S"), name)
    end
    assert(#module.files == #files, name)
    for i, filename in ipairs(files) do
        assert(module.files[i] == filename, name)
        print(arg[1] .. "/" .. filename)
    end
end
assert(not next(expected), "Incomplete module manifest")
LUA

for file in "$modules"/*.so; do
    grep -Fxq "$file" /tmp/modules.list || { echo "Unlisted module: $file" >&2; exit 1; }
done

# Test every library on its own first, then load all of them in manifest order.
while IFS= read -r file; do
    echo "Checking $file"
    test -s "$file"
    deps=$(ldd "$file")
    case "$deps" in
        *"not found"*) echo "$deps" >&2; exit 1 ;;
    esac
    case "$file" in
        *_geoip2_module.so) printf '%s\n' "$deps" | grep -F 'libmaxminddb.so' ;;
    esac
    printf 'load_module %s;\n' "$file" >/tmp/one.conf
    cat /tmp/one.conf >>/tmp/verify.conf
    echo 'events {} stream {} http {}' >>/tmp/one.conf
    nginx -t -c /tmp/one.conf
done </tmp/modules.list

cat >>/tmp/verify.conf <<'NGINX'
user nginx;
events {}
stream {}
rtmp {
    server {
        listen 127.0.0.1:1935;
        application live { live on; }
    }
}
http {
    include /usr/local/openresty/nginx/conf/mime.types;
    brotli on;
    brotli_static on;
    geoip2_proxy 127.0.0.1;
    more_set_headers "X-Engine: OpenResty";
    init_by_lua_block { require "resty.core" }
    server {
        listen 127.0.0.1:8443 ssl default_server;
        ssl_reject_handshake on;
    }
    server {
        listen 127.0.0.1:8080;
        http2 on;
        location /status { stub_status; }
        location /dav {
            dav_methods PUT DELETE MKCOL COPY MOVE;
            dav_ext_methods PROPFIND OPTIONS;
        }
        location /subs { subs_filter before after; }
        location /php {
            include /usr/local/openresty/nginx/conf/fastcgi_params;
            fastcgi_pass unix:/tmp/php-fpm.sock;
        }
    }
}
NGINX
nginx -t -c /tmp/verify.conf
VERIFY
