# Changelog

All notable changes to the `otel-collector` chart will be documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).
Chart versioning follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [0.2.0] — 2026-12-18

### Changed
- Bumped the collector image to `otel/opentelemetry-collector-contrib:0.167.0`
  (from `0.154.0`); `appVersion` and Artifact Hub image metadata updated to match.
- README, NOTES and `values.yaml` examples now use the `otlp_grpc` exporter name.
  `otlp` (and `otlphttp`) are deprecated aliases upstream and log a warning.
  NOTES still recognises an endpoint set on `otlp`, `otlp_grpc` or `otlp_http`.

### Fixed
- `OtelCollectorHighDroppedSpans` and `OtelCollectorHighDroppedMetricPoints` alerts
  queried `otelcol_processor_dropped_*` metrics that the collector no longer emits, so
  they could never fire. They now use the memory_limiter refused counters, which
  collector 0.155.0 renamed to `otelcol_processor_memory_limiter_refused_*`, plus the
  exporter `otelcol_exporter_enqueue_failed_*` counters for a full sending queue.

### Deprecated
- The `batch` processor used in the default pipelines is deprecated upstream as of
  collector 0.167.0 and logs a migration warning at startup. It keeps working; the
  default pipelines will move to exporter-level batching in a later chart release.
  See the [upstream migration guide](https://opentelemetry.io/blog/2026/collector-batching-migration/).

### Upgrade notes
- No values changes are required for the chart's default configuration.
- If you run a persistent sending queue last written by a collector older than
  0.130.0, 0.167.0 no longer migrates its legacy metadata and the queue starts empty.
- 0.167.0 rejects server TLS settings that set `ca_file`/`ca_pem` without
  `client_ca_file` (feature gate `pkg.configtls.ValidateServerCAFile`). Check any
  custom TLS settings on receivers.
- Dashboards that hard-code `le` buckets for `otelcol_exporter_queue_batch_send_size_bytes`
  or `otelcol_processor_batch_batch_send_size_bytes` need updating (new power-of-two
  buckets since 0.157.0).

---

## [0.1.0] — 2026-07-22

### Added
- Initial release of the Arieotech OpenTelemetry Collector chart.
- Uses `otel/opentelemetry-collector-contrib:0.154.0` — the complete distribution
- Collector 0.129+ compatibility: no `memory_ballast` extension (removed upstream —
  use the `memory_limiter` processor and GOMEMLIMIT via extraEnv), and internal
  telemetry metrics use the `readers` syntax (`service::telemetry::metrics::address`
  was deprecated in v0.111.0)
- Default pipelines use the `debug` exporter so a fresh install starts cleanly with
  no external backend; an `otlp` exporter with an empty endpoint fails collector
  startup and is deliberately not shipped
  (fixes upstream issue #1055 which ships an incomplete default image).
- Supports both `Deployment` (central gateway) and `DaemonSet` (node agent) modes
  via the `mode` value.
- Full JSON Schema validation (`values.schema.json`) — rejects `latest` image tags.
- PSA restricted-mode security: `runAsNonRoot`, `readOnlyRootFilesystem`,
  `capabilities.drop: ALL`, `seccompProfile: RuntimeDefault`.
- NetworkPolicy enabled by default: allow OTLP (4317, 4318), metrics (8888),
  health (13133); deny-all otherwise.
- PodDisruptionBudget (enabled by default, gated on replicaCount > 1).
- HorizontalPodAutoscaler (opt-in, Deployment mode only).
- Prometheus Operator ServiceMonitor (opt-in).
- PrometheusRule with alerts: `OtelCollectorDown`, `OtelCollectorHighDroppedSpans`,
  `OtelCollectorHighDroppedMetricPoints`, `OtelCollectorExporterFailures`,
  `OtelCollectorHighMemoryUsage`.
- ConfigMap-based pipeline configuration — all OTel Collector YAML rendered via
  `values.config`; checksum annotation triggers rolling restart on config change.
- Istio Ambient Mesh support: `istio.io/dataplane-mode: ambient` pod label,
  ztunnel port exclusion annotation.
- SOC2 compliance: structured JSON logging enforced when `soc2.auditLogging.enabled`.
- DPDP compliance: PII masking toggle, data residency namespace annotation.
- `ci/default-values.yaml` — debug exporter (no backend required for ct install).
- `ci/ha-values.yaml` — 3-replica HA with autoscaling and ServiceMonitor.
- `ci/istio-ambient-values.yaml` — Istio Ambient with ztunnel exclusions.
- `helm test` suite: health check and metrics endpoint connectivity tests.
- Artifact Hub metadata complete.

[0.2.0]: https://github.com/arieotech/helm-charts/releases/tag/otel-collector-0.2.0
[0.1.0]: https://github.com/arieotech/helm-charts/releases/tag/otel-collector-0.1.0
