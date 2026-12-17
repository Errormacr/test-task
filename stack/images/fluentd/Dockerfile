FROM fluentd:v1.18.0-debian-1.0

USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends gcc make libc6-dev libmariadb-dev libmariadb3 \
    && gem install mysql2 --version 0.5.6 --no-document -- --with-mysql-config=/usr/bin/mariadb_config \
    && apt-get purge -y --auto-remove gcc make libc6-dev libmariadb-dev \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -o fluent -g fluent /fluentd/state
COPY out_nginx_mysql.rb /fluentd/plugins/
USER fluent
