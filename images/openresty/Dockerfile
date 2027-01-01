# syntax=docker/dockerfile:1
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS base

FROM base AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake libcrypt-dev libmaxminddb-dev libpcre2-dev \
        libssl-dev perl zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
ADD --checksum=sha256:27a4352dae4ba4922f9f013f3f0d02359aceeef2701872efa42849c3ba05457a \
    https://codeload.github.com/google/ngx_brotli/tar.gz/53e0fb55f250f48fe80c0ddbf6c0f7103cdbaae1 ngx_brotli.tar.gz
ADD --checksum=sha256:98d35d11a78dc453aebb7d10c3748f3f73ff78c8267c0dc697b8631f67bf7e8f \
    https://codeload.github.com/google/brotli/tar.gz/refs/tags/v1.2.1 brotli.tar.gz

# ngx_brotli looks for the encoder and common libraries in deps/brotli/out.
RUN mkdir ngx_brotli \
    && tar -xzf ngx_brotli.tar.gz -C ngx_brotli --strip-components=1 \
    && mkdir -p ngx_brotli/deps/brotli \
    && tar -xzf brotli.tar.gz -C ngx_brotli/deps/brotli --strip-components=1 \
    && cd ngx_brotli/deps/brotli \
    && cmake -S . -B out -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
        -DBUILD_SHARED_LIBS=OFF -DBROTLI_BUILD_TOOLS=OFF \
    && cmake --build out --target brotlienc --parallel "$(nproc)"

ADD --checksum=sha256:5e2113ed09cdd710908df8c6d1630616eeacb9216ef8705a06c25733394ddf28 \
    https://codeload.github.com/leev/ngx_http_geoip2_module/tar.gz/445df24ef3781e488cee3dfe8a1e111997fc1dfe geoip2.tar.gz
ARG VERSION=1.31.9.1
ADD --checksum=sha256:71d49935bdc186dafc1f4b0a8ba44dba1bf4abc8ca52d4621f2039ec8fdcc95f \
    https://openresty.org/download/openresty-${VERSION}.tar.gz openresty.tar.gz

RUN mkdir ngx_http_geoip2_module openresty \
    && tar -xzf geoip2.tar.gz -C ngx_http_geoip2_module --strip-components=1 \
    && tar -xzf openresty.tar.gz -C openresty --strip-components=1 \
    && cd openresty \
    && ./configure -j"$(nproc)" --prefix=/usr/local/openresty --user=nginx --group=nginx \
        --with-http_v2_module --with-http_v3_module --with-http_realip_module --with-http_stub_status_module \
        --with-http_gzip_static_module --with-http_sub_module --with-pcre-jit \
        --with-stream --with-stream_realip_module \
        --add-module=/src/ngx_brotli --add-module=/src/ngx_http_geoip2_module \
    && make -j"$(nproc)" && make install \
    && cd /usr/local/openresty \
    && strip nginx/sbin/nginx \
    && rm -rf luajit/include luajit/lib/pkgconfig luajit/lib/*.a luajit/share/man

FROM base AS runtime
LABEL org.opencontainers.image.source="https://github.com/armilore/containers"
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates libcrypt1 libmaxminddb0 libpcre2-8-0 libssl3t64 zlib1g \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --system --gid 101 nginx \
    && useradd --system --uid 101 --gid nginx --no-create-home --shell /usr/sbin/nologin nginx

COPY --from=build /usr/local/openresty/nginx /usr/local/openresty/nginx
COPY --from=build /usr/local/openresty/luajit /usr/local/openresty/luajit
COPY --from=build /usr/local/openresty/lualib /usr/local/openresty/lualib
RUN ln -s /usr/local/openresty/nginx/sbin/nginx /usr/local/bin/nginx \
    && ln -s /usr/local/openresty/nginx/sbin/nginx /usr/local/bin/openresty \
    && ln -s /usr/local/openresty/luajit/bin/luajit /usr/local/bin/luajit \
    && ln -sf /dev/stdout /usr/local/openresty/nginx/logs/access.log \
    && ln -sf /dev/stderr /usr/local/openresty/nginx/logs/error.log

EXPOSE 80 443
STOPSIGNAL SIGQUIT
CMD ["nginx", "-g", "daemon off;"]
