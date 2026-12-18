# LiteLLM Chart Changelog

All notable changes to the LiteLLM Helm chart are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [0.2.0] — 2026-12-18

### Changed
- Bump LiteLLM from `v1.92.0` to `v1.114.1`, the latest upstream stable release
  (the release notes for v1.93.0 through v1.114.1 apply; v1.114.1 also fixes a
  v1.114.0 startup failure).
- Pod and container now run as UID/GID `65532` (was `1000`). Since v1.111.0
  upstream ships a single consolidated image whose built-in user is `65532`
  and whose entrypoint is `/app/docker-entrypoint.sh`; the chart's
  `--config`/`--port` arguments still select the monolithic proxy.
- The writable cache `emptyDir` is mounted at `/app/.cache` (the image's
  `HOME` is now `/app`) instead of `/.cache`.
- `values.schema.json` rejects the floating `main-latest`, `main-stable`,
  `lts` and `stable` tags in addition to `latest`.

### Added
- `LITELLM_MIGRATION_DIR=/tmp/litellm-migrations` is set when
  `database.enabled: true`, so startup Prisma migrations can copy their
  history to a writable path under the read-only root filesystem.
- README section on the image's security context and `cosign` signature
  verification.

### Fixed
- `dpdp.piiMasking.enabled` now renders `litellm_settings.redact_user_api_key_info: true`.
  The `LITELLM_REDACT_USER_API_KEY_INFO` environment variable it set before is
  not read by LiteLLM and has been removed.

## [0.1.1] — 2026-07-23

### Fixed
- Helm test pod no longer carries the workload selector labels
  (`app.kubernetes.io/name` + `instance`). Those labels made it match the
  Service selector (registering itself as a broken endpoint) and the
  NetworkPolicy podSelector, whose egress allow-list dropped the test pod's
  own traffic to port 4000 in NetworkPolicy-enabled installs.

## [0.1.0] — 2026-07-13

### Added
- Initial release — first production Helm chart for LiteLLM 1.92.0
- Deployment with 2 replicas as production default
- PSA restricted-mode compatible (non-root, read-only root filesystem, drop ALL capabilities)
- ConfigMap-based config.yaml (fully templated from values including model_list)
- Secret management for master key, Redis password, and database URL
- Provider API keys via existingSecret + keys list (External Secrets Operator compatible)
- Service with HTTP (4000) and UI (4001) ports
- Ingress template with TLS support
- NetworkPolicy: deny-all with explicit egress to LLM provider APIs (HTTPS 443)
- PodDisruptionBudget (gated on pdb.enabled and replicaCount > 1)
- HPA (gated on autoscaling.enabled)
- ServiceMonitor template (Prometheus Operator)
- SOC2 audit logging via structured JSON logs to stdout (`JSON_LOGS=True` + `LITELLM_LOG=INFO`) —
  deliberately not `--detailed_debug`, which logs raw request/response bodies (PII leak) and degrades performance
- Fail-fast render-time validation: `masterKey.value` or `masterKey.existingSecret` is required
- PrometheusRule with alerts: LiteLLMDown, LiteLLMHighErrorRate, LiteLLMHighLatency, LiteLLMHighTokenUsage
- DPDP PII-stripping enabled by default (first LiteLLM chart with DPDP support)
- SOC2: structured JSON logging, TLS enforcement
- Istio Ambient Mesh label and port exclusion support
- `values.schema.json` with full validation (rejects `latest` tag, validates booleans)
- Helm test: liveness + readiness health endpoint checks
- ci/default-values.yaml, ci/ha-values.yaml
- Redis integration (external — points to existing Redis cluster)
- PostgreSQL integration (external — connection string via Secret)
