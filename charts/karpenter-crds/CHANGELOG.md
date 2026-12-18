# Changelog — karpenter-crds

All notable changes to this chart are documented here. This chart follows semantic
versioning independently of the `appVersion` (the Karpenter release the CRDs track).

## [0.1.1] — 2026-12-18

### Changed
- Track Karpenter **1.14.5** (`appVersion`). Pair with `karpenter` chart 0.1.1.
- CRD schemas are **unchanged** between upstream `v1.14.0` and `v1.14.5`: every CRD
  `spec` was compared against the upstream `karpenter-crd` 1.14.5 chart and is
  identical, and `pkg/apis/crds/` has no diff between the two tags. Only the
  source-tag comments at the top of each CRD template now point at `v1.14.5`.
  Upgrading from 0.1.0 does not change any CRD schema.

## 0.1.0

- Initial release.
- Karpenter **1.14.0** CRDs vendored verbatim from upstream
  (`aws/karpenter-provider-aws` `v1.14.0`):
  - `nodepools.karpenter.sh` (v1, Cluster)
  - `nodeclaims.karpenter.sh` (v1, Cluster)
  - `nodeoverlays.karpenter.sh` (v1alpha1, Cluster)
  - `ec2nodeclasses.karpenter.k8s.aws` (v1, Cluster)
  - `capacitybuffers.autoscaling.x-k8s.io` (v1beta1, Namespaced)
- CRDs are Helm-managed (templated labels/annotations only — schemas are byte-for-byte
  upstream) so they can be versioned, upgraded, and rolled back independently of the
  controller. Arieotech fix for ArgoCD CRD drift (upstream
  [#6847](https://github.com/aws/karpenter-provider-aws/issues/6847)).
- `helm.sh/resource-policy: keep` applied by default (`keepCRDs: true`) so
  `helm uninstall` never cascades into deleting live NodePools/NodeClaims and
  deprovisioning nodes.
