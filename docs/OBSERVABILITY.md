# Observability

## 1. Overview

DevBoard separates observability into three signals:

| Signal | Question answered | Components |
|---|---|---|
| Metrics | What is happening, and how much? | Prometheus, ServiceMonitors, PrometheusRules, Grafana |
| Logs | What did the application or platform report? | Grafana Alloy, Loki, Grafana |
| Traces | Which services handled a request, and where was time spent? | OpenTelemetry instrumentation/Collector, Tempo, Grafana |

The repository keeps the detailed configuration alongside each signal:

```text
observability/
├── metrics/
├── logging/
└── tracing/
```

## 2. Metrics

The metrics configuration includes:
- ServiceMonitor resources for the Go backend and Python AI service.
- PrometheusRule definitions for DevBoard alerts.
- Grafana dashboards for backend, AI service and infrastructure.
- Prometheus/Grafana installation values in the Terraform add-ons configuration.

A ServiceMonitor tells Prometheus Operator how to discover and scrape a matching Kubernetes Service endpoint. The ServiceMonitor selector, namespace selector, Service labels and named Service port must all match.

Prometheus stores time-series samples. Grafana queries Prometheus and displays dashboards and alert-related information.

## 3. Logging

The logging stack uses:
- Grafana Alloy to collect/forward Kubernetes logs.
- Loki to store and query log streams.
- Grafana Loki datasource and dashboard configuration.

Alloy is the collection/processing agent; Loki is the log backend. Grafana provides the query and visualization interface.

Inspect the Alloy and Loki values files before changing discovery, labels, retention, storage or resource configuration.

## 4. Tracing

The tracing configuration includes:
- OpenTelemetry Collector deployment and configuration.
- Tempo configuration and workload.
- Grafana Tempo datasource.

The OpenTelemetry Collector receives telemetry and exports traces to Tempo. Grafana can query Tempo to explore traces.

A distributed trace is made of spans. Spans represent timed operations and are connected by trace and parent-span identifiers. Context propagation allows a request to be followed across service boundaries.

## 5. Correlation

For useful incident investigation, correlate:
1. A user-visible failure or latency report.
2. Metrics around the time of the event.
3. Application logs with useful trace/request identifiers.
4. A distributed trace showing the service path and span timings.

Metrics help identify when/where a problem is occurring; logs provide event detail; traces show request flow and latency across services.

## 6. Repository guides

- [Metrics](../observability/metrics/README.md)
- [Logging](../observability/logging/README.md)
- [Tracing](../observability/tracing/README.md)

## 7. Operational considerations

- Confirm that scrape endpoints and ServiceMonitor selectors match.
- Set retention and persistent storage based on data volume and budget.
- Monitor the telemetry pipeline itself, not only the application.
- Avoid logging passwords, tokens, personal data or full secret payloads.
- Ensure dashboard provisioning references existing ConfigMaps and datasource names.
- Test alert expressions and routing; the presence of a PrometheusRule alone does not prove notifications are delivered.
