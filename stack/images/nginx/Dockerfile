FROM alpine:3.22 AS build

ARG NGINX_VERSION=1.30.9
ARG NGINX_SHA256=ac9d2bdee6da1f98e12eedf25775048dab2ca2253a4979f54f0402eaaf414039
ARG GEOIP_DEB_VERSION=20250401+really20191224-0+deb13u1
ARG GEOIP_DEB_SHA256=44960112c16d5637067480262bdcf5a10e0cb0b8d4f6add8a4d0af4da02c8816

WORKDIR /build
RUN apk add --no-cache binutils build-base ca-certificates curl geoip-dev linux-headers pcre2-dev xz zlib-dev \
    && curl -fsSLo nginx.tar.gz "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" \
    && echo "${NGINX_SHA256}  nginx.tar.gz" | sha256sum -c - \
    && curl -fsSLo geoip.deb "https://deb.debian.org/debian/pool/main/g/geoip-database/geoip-database_${GEOIP_DEB_VERSION}_all.deb" \
    && echo "${GEOIP_DEB_SHA256}  geoip.deb" | sha256sum -c - \
    && ar x geoip.deb data.tar.xz \
    && tar -xJf data.tar.xz ./usr/share/GeoIP/GeoIP.dat ./usr/share/doc/geoip-database/copyright \
    && tar -xzf nginx.tar.gz \
    && cd "nginx-${NGINX_VERSION}" \
    && ./configure \
        --prefix=/var/cache/nginx \
        --sbin-path=/usr/local/sbin/nginx \
        --conf-path=/etc/nginx/nginx.conf \
        --pid-path=/run/nginx.pid \
        --error-log-path=/var/log/nginx/error.log \
        --http-log-path=/var/log/nginx/access.log \
        --with-http_geoip_module \
        --with-http_stub_status_module \
    && make -j"$(nproc)" \
    && make install DESTDIR=/output

FROM alpine:3.22

RUN apk add --no-cache geoip pcre2 zlib \
    && addgroup -S nginx && adduser -S -D -H -G nginx nginx \
    && mkdir -p /var/cache/nginx /var/log/nginx

COPY --from=build /output/usr/local/sbin/nginx /usr/local/sbin/nginx
COPY --from=build /build/usr/share/GeoIP/GeoIP.dat /usr/local/share/GeoIP/GeoIP.dat
COPY --from=build /build/usr/share/doc/geoip-database/copyright /usr/local/share/GeoIP/copyright

EXPOSE 80 8080
STOPSIGNAL SIGQUIT
CMD ["nginx", "-g", "daemon off;"]
