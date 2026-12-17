# Sourced by the official MySQL entrypoint on first initialization.
for name in FLUENTD_MYSQL_PASSWORD GRAFANA_MYSQL_PASSWORD MYSQL_EXPORTER_PASSWORD; do
    if [[ ! ${!name:-} =~ ^[A-Za-z0-9._~-]{24,}$ ]]; then
        mysql_error "$name must contain at least 24 characters from [A-Za-z0-9._~-]"
    fi
done

docker_process_sql <<SQL
CREATE USER IF NOT EXISTS 'fluentd'@'%' IDENTIFIED BY '${FLUENTD_MYSQL_PASSWORD}' REQUIRE SSL;
CREATE USER IF NOT EXISTS 'grafana'@'%' IDENTIFIED BY '${GRAFANA_MYSQL_PASSWORD}';
CREATE USER IF NOT EXISTS 'mysqld_exporter'@'%' IDENTIFIED BY '${MYSQL_EXPORTER_PASSWORD}' WITH MAX_USER_CONNECTIONS 3;

GRANT INSERT, SELECT (request_id), UPDATE (request_id) ON nginx_logs.access_log TO 'fluentd'@'%';
GRANT SELECT ON nginx_logs.access_log TO 'grafana'@'%';
GRANT PROCESS, REPLICATION CLIENT, SELECT ON *.* TO 'mysqld_exporter'@'%';
SQL
