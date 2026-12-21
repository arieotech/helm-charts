# Changelog: istio-ambient

All notable changes to this chart are documented here. This chart follows semantic
versioning independently of `appVersion` (the Istio release it deploys).

## [0.1.0] - 2026-12-21

### Added
- Initial release: istiod, istio-cni and ztunnel for **Istio 1.32.2** in one chart.
  Pair with `istio-ambient-crds` 0.1.0.
- RBAC rules, container args, env, ports, capabilities and the proxy/waypoint templates
  (`files/injection/`) taken unchanged from the upstream 1.32.2 charts rendered with
  `profile=ambient`.
- NetworkPolicies for istiod, ztunnel and istio-cni, on by default. istiod and
  istio-cni egress narrowed to DNS, Kubernetes API and HTTPS; ztunnel egress open as
  upstream.
- istiod hardening: seccomp RuntimeDefault, UID/GID 1337, memory limit with
  `GOMEMLIMIT`, HPA (2-5 replicas), PodDisruptionBudget, anti-affinity, zone spread.
- SOC2: STRICT mesh-wide PeerAuthentication (`soc2.mtls.mode`); JSON logs from all
  components and JSON access logs from waypoints (`soc2.auditLogging.enabled`).
- DPDP data-residency pod annotation (`dpdp.dataResidency`).
- `waypoints` list that renders Gateway API Gateways (class `istio-waypoint`).
- Sidecar injection webhook available but off by default.
- ServiceMonitor (istiod), PodMonitors (ztunnel, istio-cni) and a PrometheusRule with
  8 alerts.
- `SYSTEM_NAMESPACE` on istio-cni so the chart works outside `istio-system`.
- GKE support: CNI bin dir auto-detected; optional `resourceQuota` for
  system-node-critical pods.
- Helm tests: istiod connectivity, and ambient enrollment of a test pod
  (`ambient.istio.io/redirection=enabled`).
- Full `values.schema.json`: `latest` tags rejected, memory limits required.
