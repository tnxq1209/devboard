# Observability

DevBoard's observability configuration is organized by telemetry signal:

- `metrics/` — Prometheus ServiceMonitors, alert rules and Grafana dashboards.
- `logging/` — Loki, Grafana Alloy, datasource and logging dashboard configuration.
- `tracing/` — OpenTelemetry Collector, Tempo and Grafana datasource configuration.

See the [observability overview](../docs/OBSERVABILITY.md) and the signal-specific READMEs in each directory.
