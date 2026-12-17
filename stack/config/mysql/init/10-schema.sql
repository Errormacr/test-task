CREATE DATABASE IF NOT EXISTS nginx_logs CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS nginx_logs.access_log (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    request_id CHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    logged_at DATETIME(3) NOT NULL,
    `timestamp` VARCHAR(40) NOT NULL,
    vhost VARCHAR(255) NOT NULL,
    request_time DECIMAL(12, 3) NULL,
    upstream_time DECIMAL(12, 3) NULL,
    remote_addr VARCHAR(45) NULL,
    remote_user TEXT NULL,
    time_local VARCHAR(40) NOT NULL,
    request TEXT NOT NULL,
    status SMALLINT UNSIGNED NOT NULL,
    body_bytes_sent BIGINT UNSIGNED NOT NULL,
    http_referer TEXT NULL,
    http_user_agent TEXT NULL,
    geoip_country_code CHAR(2) NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_access_log_request_id (request_id),
    KEY ix_access_log_time (logged_at, id),
    KEY ix_access_log_vhost_time (vhost, logged_at)
) ENGINE=InnoDB;
