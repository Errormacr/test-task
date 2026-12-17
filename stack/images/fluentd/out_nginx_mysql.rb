require 'fluent/plugin/output'
require 'mysql2'
require 'time'

module Fluent
  module Plugin
    class NginxMysqlOutput < Output
      Fluent::Plugin.register_output('nginx_mysql', self)

      config_param :host, :string, default: 'mysql'
      config_param :database, :string, default: 'nginx_logs'
      config_param :username, :string, default: 'fluentd'
      config_param :password, :string, secret: true

      INSERT_SQL = <<~SQL.freeze
        INSERT INTO access_log (
          request_id, logged_at, `timestamp`, vhost, request_time, upstream_time,
          remote_addr, remote_user, time_local, request, status, body_bytes_sent,
          http_referer, http_user_agent, geoip_country_code
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) AS incoming
        ON DUPLICATE KEY UPDATE request_id = incoming.request_id
      SQL

      def write(chunk)
        client = Mysql2::Client.new(
          host: @host,
          database: @database,
          username: @username,
          password: @password,
          encoding: 'utf8mb4',
          ssl_mode: :required,
          connect_timeout: 5,
          read_timeout: 15,
          write_timeout: 15
        )

        statement = client.prepare(INSERT_SQL)
        client.query('START TRANSACTION')
        chunk.each do |_time, record|
          timestamp = record.fetch('timestamp')
          statement.execute(
            record.fetch('request_id'),
            Time.iso8601(timestamp).utc.strftime('%F %T.%3N'),
            timestamp,
            record.fetch('vhost'),
            Float(record['request_time'], exception: false),
            Float(record['upstream_time'], exception: false),
            nullable(record['remote_addr']),
            nullable(record['remote_user']),
            record.fetch('time_local'),
            record.fetch('request'),
            record.fetch('status'),
            record.fetch('body_bytes_sent'),
            nullable(record['http_referer']),
            nullable(record['http_user_agent']),
            nullable(record['geoip_country_code'])
          )
        end
        client.query('COMMIT')
      ensure
        # Closing the connection also rolls back a partially written chunk.
        statement&.close
        client&.close
      end

      private

      def nullable(value)
        value unless value == '' || value == '-'
      end
    end
  end
end
