# Changelog: istio-ambient-crds

All notable changes to this chart are documented here. This chart follows semantic
versioning independently of `appVersion` (the Istio release the CRDs track).

## [0.1.0] - 2026-12-21

### Added
- Initial release. The 15 Istio API CRDs for **Istio 1.32.2**, from
  `istio/istio@1.32.2` `manifests/charts/base/files/crd-all.gen.yaml`, unchanged.
  Only `metadata.labels` and `metadata.annotations` are templated.
- `keepCRDs` (default `true`) stamps `helm.sh/resource-policy: keep` so
  `helm uninstall` never deletes live Istio resources.
- `excludedCRDs` to skip CRDs that another tool owns.
- `commonLabels` / `commonAnnotations` (for example, an ArgoCD sync-wave).
- JSON Schema for all values.
