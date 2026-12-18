# Changelog — karpenter

All notable changes to this chart are documented here.

## [0.1.1] — 2026-12-18

### Changed
- Bump the Karpenter controller to **1.14.5** (latest 1.14 LTS patch):
  `image.tag`, `appVersion` and the `artifacthub.io/images` annotation. The upstream
  1.14.5 image digest is
  `sha256:a53136c1e71a36a7c5f1ee71f1b2fa8dbaa61871fddebd6e07ad49eb7dfa52b1` — set
  `image.digest` to pin it in production.
- No template, values, schema or RBAC changes were needed: the upstream `karpenter`
  chart only changed the image tag and digest between 1.14.0 and 1.14.5, and the
  ClusterRole still matches upstream.

### Upgrade notes
- **Upstream 1.14.4 behaviour change:** Karpenter now ignores `EC2NodeClass` selector
  terms with an empty `tags` map, `name` or `ssmParameter`. An `EC2NodeClass` whose terms
  are all empty becomes `NotReady`; if only some terms are empty it selects fewer
  resources and nodes outside the new selection drift. An AMI term with an `owner` and an
  empty value now selects nothing (use `name: "*"` with the `owner`). Remove empty
  selector values before upgrading. See the
  [v1.14.4 release notes](https://github.com/aws/karpenter-provider-aws/releases/tag/v1.14.4).

### Fixed (upstream, 1.14.1 – 1.14.5)
- Only launch from launch templates this controller created
  ([#10025](https://github.com/aws/karpenter-provider-aws/pull/10025)).
- `SpotMaxPriceTooLow` is classified as an insufficient-capacity error, and a reclaiming
  interruptible capacity reservation is treated as unavailable capacity
  ([#9787](https://github.com/aws/karpenter-provider-aws/pull/9787)).
- Offering cache keyed on `nestedVirtualizationEnabled`
  ([#9683](https://github.com/aws/karpenter-provider-aws/pull/9683)).
- Core `sigs.k8s.io/karpenter` bumped to v1.14.4: heals stranded unlaunched NodeClaim
  entries in cluster state, relaxes `minValues` against narrowed NodeClaim requirements,
  and guards `ReleaseNodeCount` against a dropped NodePool entry.

### Security
- Upstream rebuilt on Go 1.26.11 with updated `golang.org/x` dependencies to address
  reported vulnerabilities
  ([#9711](https://github.com/aws/karpenter-provider-aws/pull/9711),
  [#9919](https://github.com/aws/karpenter-provider-aws/pull/9919)).

## 0.1.0

- Initial release — production-grade **Karpenter 1.14.0** (LTS) controller for AWS/EKS.
- **GitOps-safe CRD separation**: this chart ships **no** CRDs. Install the
  [`karpenter-crds`](../karpenter-crds) chart first. This is the fix for ArgoCD CRD
  drift, upstream [#6847](https://github.com/aws/karpenter-provider-aws/issues/6847).
- Correct for Karpenter v1: **no webhook server** (validation is CEL-in-CRD), ports are
  metrics `8080` / health `8081` only, and `FEATURE_GATES` is a single comma-separated
  env (`drift` is GA/always-on and is not a gate).
- **PSA restricted-mode** pod/container security contexts (`runAsNonRoot`,
  `readOnlyRootFilesystem`, drop ALL caps, `seccompProfile: RuntimeDefault`).
- **Least-privilege RBAC**: controller ClusterRole matching upstream 1.14.0, plus a
  namespaced leader-election `leases` Role and a `kube-dns` read Role in `kube-system`.
- **NetworkPolicy enabled by default** — DNS, Kubernetes API server (optionally
  CIDR-pinned), and AWS API (443) egress; metrics/health ingress.
- **Full `values.schema.json`** — rejects `latest` image tags, validates every value.
- PodDisruptionBudget, ServiceMonitor, and PrometheusRule (KarpenterDown,
  KarpenterReconcileErrors, KarpenterCloudProviderErrors).
- **Istio Ambient Mesh** support (dataplane label + ztunnel port exclusion).
- **SOC2** structured-JSON stdout logging and **DPDP** data-residency annotation defaults.
- IRSA / EKS Pod Identity ready via `serviceAccount.annotations`.
