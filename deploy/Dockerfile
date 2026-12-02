# syntax=docker/dockerfile:1
FROM docker.io/library/composer:2 AS dependencies
WORKDIR /app
COPY composer.json composer.lock* ./
RUN --mount=type=secret,id=composer_auth,target=/tmp/composer-auth.json \
    if [ -f /tmp/composer-auth.json ]; then export COMPOSER_AUTH="$(cat /tmp/composer-auth.json)"; fi; \
    composer install --no-dev --no-interaction --no-scripts --prefer-dist

FROM docker.io/serversideup/php:8.4-fpm-apache
USER root
RUN apt-get update && apt-get install -y --no-install-recommends git openssh-client openssl \
    && apt-get clean \
    && install-php-extensions pdo_mysql \
    && mkdir -p /data/storage/framework/cache/data /data/storage/framework/sessions /data/storage/framework/views /data/storage/logs /data/storage/app/private \
    && chown -R www-data:www-data /data
WORKDIR /var/www/html
COPY --from=docker.io/library/golang:1.24-bookworm /usr/local/go /usr/local/go
COPY --chown=www-data:www-data . .
COPY --from=dependencies --chown=www-data:www-data /app/vendor ./vendor
COPY --chmod=755 deploy/entrypoint.sh /usr/local/bin/aeris-entrypoint
RUN mkdir -p bootstrap/cache && chown -R www-data:www-data bootstrap/cache
ENV APP_ENV=production \
    PATH=/usr/local/go/bin:${PATH} \
    APP_DEBUG=false \
    AERIS_STORAGE_PATH=/data/storage \
    AERIS_ACCESS_MODE=hosted \
    SESSION_SECURE_COOKIE=true \
    SESSION_HTTP_ONLY=true \
    LOG_CHANNEL=stderr \
    PHP_OPCACHE_ENABLE=1 \
    AUTORUN_ENABLED=false \
    TRUSTED_PROXY=off \
    SSL_MODE=mixed
USER www-data
RUN composer dump-autoload --no-dev --no-scripts --classmap-authoritative \
    && php artisan package:discover --ansi \
    && php artisan vendor:publish --tag=aeris-assets --force --ansi
EXPOSE 8080 8443
ENTRYPOINT ["/usr/local/bin/aeris-entrypoint"]
CMD ["/init"]
