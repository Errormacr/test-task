FROM alpine:3.22 AS build

ARG PHP_VERSION=7.2.34
ARG PHP_SHA256=409e11bc6a2c18707dfc44bc61c820ddfd81e17481470f3405ee7822d8379903
ARG PHP_BUILD_JOBS=2

# PHP 7.2 predates the stricter defaults in Alpine's GCC.
WORKDIR /build
RUN apk add --no-cache build-base ca-certificates curl linux-headers xz \
    && curl -fsSLo php.tar.xz "https://museum.php.net/php7/php-${PHP_VERSION}.tar.xz" \
    && echo "${PHP_SHA256}  php.tar.xz" | sha256sum -c - \
    && tar -xJf php.tar.xz

WORKDIR /build/php-${PHP_VERSION}
# Force the POSIX readdir_r signature on musl (PHP bug #80171).
RUN ac_cv_what_readdir_r=POSIX \
    CFLAGS="-O2 -fcommon -Wno-error=implicit-int -Wno-error=implicit-function-declaration -Wno-error=incompatible-pointer-types -Wno-error=int-conversion" \
    ./configure \
            --prefix=/usr/local \
            --with-config-file-path=/usr/local/etc/php \
            --disable-all \
            --disable-cgi \
            --disable-phpdbg \
            --disable-short-tags \
            --enable-cli \
            --enable-fpm \
            --without-pear \
    && { make -j"${PHP_BUILD_JOBS}" >/tmp/php-build.log 2>&1 || { tail -n 100 /tmp/php-build.log; exit 1; }; } \
    && strip sapi/cli/php sapi/fpm/php-fpm

FROM alpine:3.22

ARG PHP_VERSION=7.2.34
COPY --from=build /build/php-${PHP_VERSION}/sapi/cli/php /usr/local/bin/php
COPY --from=build /build/php-${PHP_VERSION}/sapi/fpm/php-fpm /usr/local/sbin/php-fpm
RUN addgroup -S php && adduser -S -D -H -G php php \
    && mkdir -p /var/www/html /var/log/php \
    && php -v && php-fpm -v

EXPOSE 9000
STOPSIGNAL SIGQUIT
CMD ["php-fpm", "-F", "-y", "/usr/local/etc/php/php-fpm.conf"]
