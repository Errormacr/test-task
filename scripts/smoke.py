#!/usr/bin/env python3
"""Verify the deployed stack using its four Nginx virtual hosts."""

import argparse
import base64
import json
import re
import time
import uuid
from pathlib import Path
from urllib.error import URLError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener


def retry(check, timeout=120):
    deadline = time.monotonic() + timeout
    while True:
        try:
            return check()
        except (URLError, AssertionError, TimeoutError):
            if time.monotonic() >= deadline:
                raise
            time.sleep(2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("ip", help="VM address where Nginx listens, optionally with a port")
    parser.add_argument("--env-file", type=Path, default=Path("/opt/devops-demo/.env"))
    args = parser.parse_args()
    env = dict(line.split("=", 1) for line in args.env_file.read_text().splitlines() if "=" in line)
    password = env["GRAFANA_ADMIN_PASSWORD"]
    auth = base64.b64encode(f"admin:{password}".encode()).decode()
    opener = build_opener(ProxyHandler({}))

    def request(host, path, payload=None):
        headers = {"Host": host}
        data = None
        if host == "grafana.tst":
            headers["Authorization"] = f"Basic {auth}"
        if payload is not None:
            headers.update({"Content-Type": "application/json", "Origin": f"http://{host}"})
            data = json.dumps(payload).encode()
        url = f"http://{args.ip}{path}"
        with opener.open(Request(url, data=data, headers=headers), timeout=12) as response:
            return response.read().decode()

    marker = f"smoke-{uuid.uuid4().hex}"
    hosts = {"first.tst", "second.tst"}
    for host in sorted(hosts):
        def verify_site():
            body = request(host, f"/?check={marker}")
            assert f"Virtual host: {host}" in body, body
            match = re.search(r"Execution time: ([0-9.]+) s", body)
            assert match and 1 <= float(match[1]) < 5, body

        retry(verify_site)
    print("Both PHP virtual hosts returned their names and execution times.")

    metric_queries = {
        "node_cpu_seconds_total",
        'container_cpu_usage_seconds_total{container_label_com_docker_compose_service="nginx"}',
        "nginx_up == 1",
        "mysql_up == 1",
    }

    def verify_metrics():
        for query in sorted(metric_queries):
            body = request("prometheus.tst", "/api/v1/query?" + urlencode({"query": query}))
            result = json.loads(body)
            assert result["status"] == "success" and result["data"]["result"], query

    retry(verify_metrics)
    print("Prometheus exposes samples from all four exporters.")

    retry(lambda: request("grafana.tst", "/api/dashboards/uid/infrastructure"))
    logs_dashboard = retry(lambda: json.loads(
        request("grafana.tst", "/api/dashboards/uid/nginx-access")
    ))["dashboard"]

    def verify_grafana_prometheus():
        query = urlencode({"query": "nginx_up == 1"})
        path = f"/api/datasources/proxy/uid/prometheus/api/v1/query?{query}"
        result = json.loads(request("grafana.tst", path))
        assert result["status"] == "success" and result["data"]["result"], result

    retry(verify_grafana_prometheus)

    def query_panel(panel_type):
        panel = next(panel for panel in logs_dashboard["panels"] if panel["type"] == panel_type)
        target = {**panel["targets"][0], "datasource": panel["datasource"]}
        end_ms = int(time.time() * 1000)
        payload = {
            "from": str(end_ms - 15 * 60 * 1000),
            "to": str(end_ms),
            "queries": [target],
        }
        response = json.loads(request("grafana.tst", "/api/ds/query", payload))
        result = response["results"][target["refId"]]
        assert not result.get("error"), result.get("error")
        frames = result.get("frames", [])
        assert frames, result
        return frames

    def verify_logs():
        table, *_ = query_panel("table")
        columns = dict(zip(
            (field["name"] for field in table["schema"]["fields"]),
            table["data"]["values"],
        ))
        assert {"vhost", "request", "upstream_time"} <= columns.keys(), table["schema"]
        rows = list(zip(columns["vhost"], columns["request"], columns["upstream_time"]))
        assert len(rows) <= 100, len(rows)
        seen_hosts = {
            host for host, line, upstream_time in rows
            if line and marker in line and upstream_time is not None and float(upstream_time) >= 1
        }
        assert seen_hosts == hosts, seen_hosts

        series = query_panel("timeseries")
        fields = json.dumps([frame["schema"]["fields"] for frame in series])
        assert all(host in fields for host in hosts), fields

    retry(verify_logs)
    print("Grafana returned both hosts' logs, upstream timings, and request time series.")


if __name__ == "__main__":
    main()
