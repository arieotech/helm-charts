# Changelog: valkey

All notable changes to this chart are documented here. This chart follows semantic
versioning independently of `appVersion` (the Valkey release it deploys).
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [0.1.0] - 2026-12-23

### Added
- Initial release: **Valkey 9.2.2** with replication and Sentinel on by default
  (1 primary, 2 replicas, 3 Sentinels, quorum 2), or `architecture: standalone`.
- Coordinated failover in the primary's preStop hook
  (`SENTINEL FAILOVER <set> COORDINATED`): writes pause, the chosen replica catches
  up, then the role moves. No acknowledged write was lost in rolling-restart,
  eviction, crash and full-restart tests.
- Startup asks Sentinel for the current primary and never promotes itself. A primary
  that restarts while Sentinel still names it waits through the failure-detection
  window before serving.
- Sentinel and replication identify pods by their stable DNS names
  (`resolve-hostnames`/`announce-hostnames`), so restarted pods keep their identity.
- Replication-aware readiness: replicas are ready only once the link is up and the
  initial sync is done. `podManagementPolicy: Parallel`.
- Primary (`<release>-valkey`) and replica-only (`<release>-valkey-read`) Services for
  clients without Sentinel support, kept current by a `role-labeler` sidecar with a
  Role limited to its own pods.
- Mandatory ACL auth with separate least-privilege users (`default`, `replicator`,
  `sentinel`, `exporter`) plus `auth.extraUsers`. SHA-256 hashes on disk; ACL file on
  the PVC. Generated passwords are kept across upgrades.
- `maxmemory` derived from the container memory limit (`maxmemoryPercent`, 75%),
  `noeviction` by default, AOF + RDB, `min-replicas-to-write 1`.
- Optional TLS on all ports, from an existing Secret or cert-manager (with an optional
  self-signed CA per release); optional mutual TLS.
- PSA restricted (UID/GID 999, read-only root filesystem, no capabilities, seccomp
  RuntimeDefault). NetworkPolicies on by default: clients need the
  `<release>-valkey-client: "true"` label.
- PodDisruptionBudgets for data and Sentinel pods; default zone spread and host
  anti-affinity; Sentinel `dnsConfig` tuned for fast DNS retries.
- redis_exporter sidecar, metrics Service, ServiceMonitor and a PrometheusRule with
  9 alerts.
- SOC2 defaults (ACL log, slow log, latency monitor, structured startup logs) and the
  DPDP data-residency annotation.
- Istio Ambient enrolment (`istio.ambient.enabled`).
- `values.schema.json` that rejects `latest` tags, unknown keys and resources without
  limits.
- Helm tests: connection and auth refusal, replication and read-only replicas,
  Sentinel agreement and quorum.
