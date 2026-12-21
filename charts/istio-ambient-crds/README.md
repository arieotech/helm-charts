# istio-ambient-crds

CRD-only companion chart for [`istio-ambient`](../istio-ambient). Installs the 15 Istio
API CustomResourceDefinitions for **Istio 1.32.2** as Helm-managed resources, so they
can be versioned, upgraded and rolled back on their own schedule, separate from the
control plane and data plane.

Install this chart **first**, then `istio-ambient`.

## Why a separate CRD chart?

- **CRD upgrades are explicit.** Helm never upgrades files in a chart's `crds/`
  directory. Here the CRDs are ordinary templates, so `helm upgrade` rolls them forward.
- **GitOps works.** ArgoCD and Flux reconcile the CRDs like any other manifest. Put this
  chart at sync-wave `-1` and `istio-ambient` at `0`.
- **Uninstall can't wipe your policy.** `helm.sh/resource-policy: keep` (the default)
  stops `helm uninstall` from deleting the CRDs. Deleting an Istio CRD deletes every
  resource of that kind: all AuthorizationPolicies, all PeerAuthentications. Mesh
  traffic would be opened up or cut off at once.

## CRDs installed

| Kind | Group | Served versions |
|------|-------|-----------------|
| `AuthorizationPolicy` | `security.istio.io` | v1, v1beta1 |
| `PeerAuthentication` | `security.istio.io` | v1, v1beta1 |
| `RequestAuthentication` | `security.istio.io` | v1, v1beta1 |
| `Telemetry` | `telemetry.istio.io` | v1, v1alpha1 |
| `DestinationRule` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `Gateway` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `ServiceEntry` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `Sidecar` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `VirtualService` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `WorkloadEntry` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `WorkloadGroup` | `networking.istio.io` | v1, v1alpha3, v1beta1 |
| `ProxyConfig` | `networking.istio.io` | v1beta1 |
| `EnvoyFilter` | `networking.istio.io` | v1alpha3 |
| `WasmPlugin` | `extensions.istio.io` | v1alpha1 |
| `TrafficExtension` | `extensions.istio.io` | v1alpha1 |

All are namespaced. `files/crd-all.gen.yaml` is the upstream file from
[`istio/istio@1.32.2`](https://github.com/istio/istio/blob/1.32.2/manifests/charts/base/files/crd-all.gen.yaml),
unchanged. The template replaces only `metadata.labels` and `metadata.annotations`
(as the upstream base chart does); every `spec` is upstream's.

This chart does **not** install the Kubernetes Gateway API CRDs. Waypoints need them;
see the [`istio-ambient` README](../istio-ambient/README.md#prerequisites).

## Install

```bash
kubectl create namespace istio-system
helm install istio-ambient-crds arieotech/istio-ambient-crds -n istio-system
```

The CRDs are cluster-scoped; the namespace only holds the Helm release record.

## Values

| Key | Default | Description |
|-----|---------|-------------|
| `keepCRDs` | `true` | Stamp `helm.sh/resource-policy: keep` on every CRD. Set `false` only on ephemeral clusters. |
| `excludedCRDs` | `[]` | Full CRD names to skip, e.g. `envoyfilters.networking.istio.io`. |
| `commonLabels` | `{}` | Extra labels on every CRD. |
| `commonAnnotations` | `{}` | Extra annotations, e.g. `argocd.argoproj.io/sync-wave: "-1"`. |

## Upgrading

Istio keeps its CRDs backwards compatible, so upgrade this chart **before** the
`istio-ambient` chart:

```bash
helm upgrade istio-ambient-crds arieotech/istio-ambient-crds -n istio-system
helm upgrade istio-ambient arieotech/istio-ambient -n istio-system
```

## Adopting CRDs from an existing Istio install

If an earlier Istio install (istioctl or the upstream `base` chart) already created the
CRDs, Helm refuses to take them over. Label and annotate them first:

```bash
for crd in $(kubectl get crd -o name | grep '\.istio\.io$'); do
  kubectl label "$crd" app.kubernetes.io/managed-by=Helm --overwrite
  kubectl annotate "$crd" meta.helm.sh/release-name=istio-ambient-crds \
    meta.helm.sh/release-namespace=istio-system --overwrite
done
```

## Uninstall

```bash
helm uninstall istio-ambient-crds -n istio-system
```

With `keepCRDs: true` the CRDs and all Istio resources stay in the cluster. To remove
them for good (this deletes every Istio resource):

```bash
kubectl get crd -o name | grep '\.istio\.io$' | xargs kubectl delete
```

## License

Apache 2.0. Istio is a CNCF project, licensed under Apache 2.0.
