# istio-ambient

Production-grade [Istio ambient mode](https://istio.io/latest/docs/ambient/) **1.32.2**
in one chart: istiod, istio-cni and ztunnel with a single `helm install`.

Upstream ships ambient mode as four charts (`base`, `istiod`, `cni`, `ztunnel`) that
you install one by one, in order, with matching `profile=ambient` flags on each. This
chart installs the control plane and both node agents together. The CRDs live in the
companion [`istio-ambient-crds`](../istio-ambient-crds) chart so they can be upgraded on
their own.

## What this chart adds

| Area | Upstream charts | This chart |
|------|-----------------|------------|
| **Install** | 4 charts, installed in order, `profile=ambient` on each | 2 charts: CRDs, then everything else |
| **NetworkPolicy** | Off by default; allow-all egress | **On by default** for istiod, ztunnel and istio-cni. istiod and istio-cni egress narrowed to DNS, Kubernetes API and HTTPS |
| **mTLS** | PERMISSIVE | **STRICT** mesh-wide PeerAuthentication (`soc2.mtls.mode`) |
| **Audit logging** | Plain-text logs | JSON logs from istiod, ztunnel and istio-cni; JSON access logs from waypoints |
| **istiod hardening** | No seccomp, no fixed UID, no memory limit | Restricted PSA: seccomp RuntimeDefault, UID 1337, memory limit, 2+ replicas, PDB, zone spread |
| **Sidecar injection webhook** | Installed (fail-closed on pod creation) | Off by default. Ambient mode does not need it |
| **Waypoints** | Create Gateways yourself | `waypoints:` list renders them |
| **Validation** | No values schema | Full `values.schema.json`; `latest` tags rejected; memory limits required |
| **Observability** | Scrape annotations only | ServiceMonitor (istiod), PodMonitors (ztunnel, istio-cni), PrometheusRule with 8 alerts |
| **Namespace** | CNI agent assumes `istio-system` | Works in any namespace (`SYSTEM_NAMESPACE` set from the release namespace) |
| **Tests** | None | `helm test` checks istiod, then enrolls a pod in ambient mode and confirms its traffic is redirected to ztunnel |

RBAC rules, container args, env, ports, capabilities and the proxy templates
(`files/injection/`) are taken unchanged from the upstream 1.32.2 charts rendered with
`profile=ambient`. Every difference from upstream is listed in
[Differences from upstream](#differences-from-upstream).

## Prerequisites

- **Kubernetes 1.30+.**
- **The [`istio-ambient-crds`](../istio-ambient-crds) chart**, installed first.
- **Pod Security level `privileged` on the install namespace.** ztunnel and istio-cni
  need host-level capabilities (NET_ADMIN, SYS_ADMIN, host paths). istiod itself meets
  the restricted profile. Your application namespaces can stay restricted: ambient mode
  injects nothing into application pods.
- **A supported CNI.** Most CNIs work as-is (istio-cni chains onto them). Some platforms
  need extra settings, notably **Cilium**, GKE, k3s, MicroK8s and minikube. Check Istio's
  [platform prerequisites](https://istio.io/latest/docs/ambient/install/platform-prerequisites/)
  before installing.
- **Kubernetes Gateway API CRDs, if you use waypoints** (L7 authorization, routing,
  retries). Istio 1.32 is built against Gateway API v1.7.0:

  ```bash
  kubectl apply --server-side -f \
    https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.0/standard-install.yaml
  ```

## Install

```bash
helm repo add arieotech https://charts.arieotech.com
helm repo update

kubectl create namespace istio-system
kubectl label namespace istio-system pod-security.kubernetes.io/enforce=privileged

# 1. CRDs
helm install istio-ambient-crds arieotech/istio-ambient-crds -n istio-system

# 2. istiod + istio-cni + ztunnel
helm install istio-ambient arieotech/istio-ambient -n istio-system --wait
```

Add a namespace to the mesh. Pods are enrolled live: no restarts, no sidecars.

```bash
kubectl label namespace my-app istio.io/dataplane-mode=ambient
```

Check it:

```bash
helm test istio-ambient -n istio-system
kubectl get pods -n my-app -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.metadata.annotations.ambient\.istio\.io/redirection}{"\n"}{end}'
# every pod should show: enabled
```

## Waypoints (L7)

ztunnel handles L4: mTLS, L4 AuthorizationPolicy, TCP telemetry. For HTTP-aware
policy and routing, add a waypoint proxy for a namespace:

```yaml
waypoints:
  - name: waypoint
    namespace: payments
    trafficType: service   # service | workload | all | none
```

The chart creates the Gateway; istiod creates the waypoint Deployment and Service.
Then point the namespace at it:

```bash
kubectl label namespace payments istio.io/use-waypoint=waypoint
```

Waypoint resources and scheduling come from the `waypoint:` block.

## Key values

| Key | Default | Description |
|-----|---------|-------------|
| `istiod.image.tag` | `1.32.2-distroless` | `digest` wins if set; `latest` is rejected. |
| `istiod.autoscaling.enabled` | `true` | HPA 2-5 replicas at 80% CPU. Needs metrics-server. |
| `istiod.replicaCount` | `2` | Used when autoscaling is off. |
| `istiod.resources` | 500m / 2Gi, limit 4Gi | No CPU limit (push bursts). |
| `ztunnel.resources` | 200m / 512Mi, limit 1Gi | No CPU limit: throttling ztunnel slows every connection on the node. |
| `cni.cniBinDir` / `cniConfDir` / `cniNetnsDir` | `/opt/cni/bin`, `/etc/cni/net.d`, `/var/run/netns` | Host paths; see values.yaml for k3s, MicroK8s and minikube. GKE is auto-detected. |
| `cni.excludeNamespaces` | `[kube-system]` | Pods here are never enrolled. |
| `meshConfig` | `{}` | Any [MeshConfig](https://istio.io/latest/docs/reference/config/istio.mesh.v1alpha1/) field, merged over the defaults. |
| `sidecarInjector.webhook.enabled` | `false` | Install the sidecar injection webhook (mixed sidecar + ambient meshes). |
| `waypoints` | `[]` | Waypoint Gateways to create. |
| `networkPolicy.enabled` | `true` | NetworkPolicies for all three components. |
| `networkPolicy.kubeApiServerCIDR` | `""` | Pin Kubernetes API egress to this CIDR. |
| `soc2.mtls.mode` | `STRICT` | `STRICT`, `PERMISSIVE`, or `""` for no mesh-wide PeerAuthentication. |
| `soc2.auditLogging.enabled` | `true` | JSON logs and JSON access logs. |
| `metrics.serviceMonitor.enabled` | `false` | ServiceMonitor + PodMonitors (Prometheus Operator). |
| `metrics.prometheusRule.enabled` | `false` | Alert rules (see below). |
| `resourceQuota.enabled` | `false` | Needed on GKE for system-node-critical pods outside kube-system. |
| `dpdp.dataResidency.enabled` | `false` | Annotate pods with `dpdp.arieotech.com/data-residency-region`. |

`values.yaml` documents every key; `values.schema.json` validates them.

## Production checklist

- [ ] **Pin image digests.** For 1.32.2-distroless:
  - `istiod.image.digest: sha256:7cb5829019fb2deca57842492375d535e8b1167a2885e9de56c63b061f7d1e5c`
  - `ztunnel.image.digest: sha256:11bcd50b992c7ef3b446d356b8b0b39259cd7e3c046e21eb3a63f204e2d6c538`
  - `cni.image.digest: sha256:b0bd3cd19a21eddb8c776d7a7f79d00eec00c71a78e4b996d7f6147f4e01e419`
- [ ] **Use your own root CA** (plug-in CA). Create Secret `cacerts` in the install
  namespace *before* installing; istiod picks it up. Otherwise istiod generates a
  self-signed root valid for 10 years, which cannot be federated or rotated cleanly.
  See [Plug in CA certificates](https://istio.io/latest/docs/tasks/security/cert-management/plugin-ca-cert/).
- [ ] **Set `networkPolicy.kubeApiServerCIDR`** to your API server's address.
- [ ] **Allow HBONE (TCP 15008) in your application NetworkPolicies.** Ambient traffic
  between pods arrives on port 15008. A default-deny policy without it drops mesh
  traffic.
- [ ] **Enable `metrics.serviceMonitor` and `metrics.prometheusRule`.**
- [ ] **Roll out STRICT mTLS deliberately.** On a cluster with existing clients outside
  the mesh, start with `soc2.mtls.mode: PERMISSIVE`, enroll namespaces, then switch.
- [ ] **Keep istiod at 2+ replicas** across zones (the default HPA minimum is 2).
- [ ] **Upgrade CRDs first**, then this chart (see Upgrading).

## Alerts (PrometheusRule)

| Alert | Severity | Fires when |
|-------|----------|------------|
| `IstiodDown` | critical | No istiod replica scrapeable for 5m |
| `IstioCSRSignErrors` | critical | The istiod CA fails to sign certificates for 5m |
| `ZtunnelDown` | critical | A ztunnel pod is down for 5m |
| `IstiodXdsPushErrors` | warning | xDS send errors for 10m |
| `IstioConfigRejected` | warning | istiod rejected Istio config in the last 10m |
| `IstioProxyConvergenceSlow` | warning | p99 config convergence above 10s for 15m |
| `IstioRootCertExpiringSoon` | warning | Mesh root certificate expires within 30 days |
| `IstioCNIDown` | warning | An istio-cni pod is down for 5m |

Metric names were checked against the Istio 1.32.2 source. Add your own rules with
`metrics.prometheusRule.additionalRules`.

## Compliance

**SOC2**
- Mutual TLS between all ambient workloads, STRICT by default.
- Structured JSON logs on stdout from every component (`soc2.auditLogging.enabled`),
  and JSON access logs from waypoints, ready for your log pipeline.
- Least-privilege NetworkPolicies on by default.
- Workload identities are SPIFFE IDs under `global.trustDomain`.

**DPDP**
- No personal data in default labels or annotations.
- Optional data-residency annotation on every pod (`dpdp.dataResidency`).
- Access logs carry request metadata (paths, headers you choose to log). Keep PII out
  of paths, or filter it in your log pipeline (see the
  [`otel-collector`](../otel-collector) chart's PII processors).

## Upgrading

Upgrade the CRDs first, then this chart:

```bash
helm upgrade istio-ambient-crds arieotech/istio-ambient-crds -n istio-system
helm upgrade istio-ambient arieotech/istio-ambient -n istio-system --wait
```

ztunnel rolls with `maxSurge: 1, maxUnavailable: 0`: the new ztunnel starts on a node
before the old one stops, and existing connections drain within
`ztunnel.terminationGracePeriodSeconds`. Long-lived connections are cut when the old
ztunnel exits; schedule upgrades accordingly. Follow Istio's
[upgrade notes](https://istio.io/latest/docs/ambient/upgrade/) for minor versions.

### Migrating from the upstream charts

This chart uses the same resource names as upstream (`istiod`, `ztunnel`,
`istio-cni-node`, `istio`, `istio-sidecar-injector`), so it cannot be installed next to
an upstream install. Uninstall the upstream `istiod`, `cni` and `ztunnel` releases, then
install this chart (expect a short mesh outage). Keep the upstream `base` release, or
adopt its CRDs into `istio-ambient-crds` (see that chart's README).

## Differences from upstream

Compared with the upstream 1.32.2 charts rendered with `profile=ambient`:

- **Added:** NetworkPolicies (on), PodDisruptionBudget, STRICT PeerAuthentication,
  ServiceMonitor/PodMonitors, PrometheusRule, waypoint Gateways, Helm tests, optional
  ResourceQuota.
- **istiod:** pod securityContext (seccomp RuntimeDefault, UID/GID 1337), memory limit
  and `GOMEMLIMIT`, 2 replicas minimum, anti-affinity, zone spread,
  `system-cluster-critical` priority, `--log_as_json`.
- **ztunnel:** memory limit, `automountServiceAccountToken: false` (it never calls the
  Kubernetes API), `LOG_FORMAT=json`.
- **istio-cni:** memory limit, `SYSTEM_NAMESPACE` env, `appArmorProfile: Unconfined` in
  securityContext (alongside upstream's annotation), `--log_as_json`.
- **Off by default:** the sidecar injection webhook.
- **Not included:** the `values` debug ConfigMap, multicluster reader RBAC
  (`istio-reader-service-account`), revision tags, remote istiod, OpenShift (multus)
  support, ingress/egress gateways. These may come in later versions.

## Security scanners

Config scanners (Trivy, Checkov, kube-score) will report ztunnel and istio-cni as
running as root with SYS_ADMIN and host paths. That is expected and required: they
program traffic redirection inside other pods' network namespaces. Ambient mode keeps
these privileges in two node agents instead of an init container in every application
pod, as sidecar mode does.

## Uninstall

```bash
helm uninstall istio-ambient -n istio-system
helm uninstall istio-ambient-crds -n istio-system   # CRDs are kept (keepCRDs: true)
```

Remove the `istio.io/dataplane-mode` label from your namespaces first, or their pods
lose mesh connectivity when ztunnel stops.

## License

Apache 2.0. Istio is a CNCF project, licensed under Apache 2.0.
