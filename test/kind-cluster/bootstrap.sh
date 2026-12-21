#!/usr/bin/env bash
# Bootstrap cluster prerequisites before ct install runs.
# Called by lint-test.yaml CI workflow.
set -euo pipefail

echo "==> Installing cert-manager (required by some charts)"
helm repo add jetstack https://charts.jetstack.io --force-update
helm upgrade --install cert-manager jetstack/cert-manager \
  --namespace cert-manager \
  --create-namespace \
  --set crds.enabled=true \
  --wait --timeout 120s

echo "==> Installing Prometheus Operator CRDs (required for ServiceMonitor/PrometheusRule)"
kubectl apply --server-side -f \
  https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/main/example/prometheus-operator-crd/monitoring.coreos.com_servicemonitors.yaml
kubectl apply --server-side -f \
  https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/main/example/prometheus-operator-crd/monitoring.coreos.com_prometheusrules.yaml
kubectl apply --server-side -f \
  https://raw.githubusercontent.com/prometheus-operator/prometheus-operator/main/example/prometheus-operator-crd/monitoring.coreos.com_podmonitors.yaml

echo "==> Deploying PostgreSQL for Keycloak CI testing (namespace: keycloak-ci-db)"
kubectl create namespace keycloak-ci-db --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: keycloak-postgresql
  namespace: keycloak-ci-db
  labels:
    app: keycloak-postgresql
spec:
  replicas: 1
  selector:
    matchLabels:
      app: keycloak-postgresql
  template:
    metadata:
      labels:
        app: keycloak-postgresql
    spec:
      containers:
        - name: postgres
          image: postgres:16-alpine
          env:
            - name: POSTGRES_DB
              value: keycloak
            - name: POSTGRES_USER
              value: keycloak
            - name: POSTGRES_PASSWORD
              value: changeme-ci-only
          ports:
            - containerPort: 5432
          readinessProbe:
            exec:
              command: ["pg_isready", "-U", "keycloak"]
            initialDelaySeconds: 5
            periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata:
  name: keycloak-postgresql
  namespace: keycloak-ci-db
spec:
  selector:
    app: keycloak-postgresql
  ports:
    - port: 5432
      targetPort: 5432
EOF

echo "==> Waiting for PostgreSQL to be ready..."
kubectl wait --for=condition=available --timeout=90s deployment/keycloak-postgresql -n keycloak-ci-db

echo "==> Pre-applying KEDA CRDs (required by keda chart CI — operator crashes without them)"
# Render via `helm template` (files under templates/crds/ use Go template syntax,
# e.g. {{- with .Values.commonAnnotations }}, so kubectl can't apply them directly)
# then apply via kubectl. ct install itself excludes the keda-crds chart (see
# .github/workflows/lint-test.yaml) since its own `helm install` would otherwise
# conflict with these already-applied, Helm-unowned CRDs.
helm template keda-crds-preapply charts/keda-crds | kubectl apply --server-side -f -
echo "==> Waiting for KEDA CRDs to reach Established..."
# The full upstream CRD schemas (KEDA 2.21+) are large; the API server may not
# have populated .status.conditions yet when `kubectl wait` first reads a CRD,
# which makes it exit with "accessor error: <nil>". Retry until all are
# Established or 120s pass.
keda_crds="crd/scaledobjects.keda.sh crd/scaledjobs.keda.sh \
  crd/triggerauthentications.keda.sh crd/clustertriggerauthentications.keda.sh \
  crd/cloudeventsources.eventing.keda.sh crd/clustercloudeventsources.eventing.keda.sh"
for attempt in $(seq 1 12); do
  # shellcheck disable=SC2086
  if kubectl wait --for=condition=Established --timeout=10s $keda_crds; then
    break
  fi
  if [ "$attempt" -eq 12 ]; then
    echo "KEDA CRDs did not reach Established within 120s" >&2
    exit 1
  fi
  sleep 5
done

echo "==> Pre-applying Istio CRDs (required by istio-ambient chart CI)"
# Same pattern as keda-crds above: istiod needs the Istio CRDs present, and the chart's
# PeerAuthentication is an Istio CR. ct install excludes istio-ambient-crds (see
# .github/workflows/lint-test.yaml) because its own `helm install` would conflict with
# these already-applied, Helm-unowned CRDs.
helm template istio-ambient-crds-preapply charts/istio-ambient-crds | kubectl apply --server-side -f -
istio_crds=$(helm template istio-ambient-crds-preapply charts/istio-ambient-crds \
  | awk '/^kind: CustomResourceDefinition/{crd=1} crd && /^  name:/{print "crd/"$2; crd=0}')
for attempt in $(seq 1 12); do
  # shellcheck disable=SC2086
  if kubectl wait --for=condition=Established --timeout=10s $istio_crds; then
    break
  fi
  if [ "$attempt" -eq 12 ]; then
    echo "Istio CRDs did not reach Established within 120s" >&2
    exit 1
  fi
  sleep 5
done

echo "==> Bootstrap complete"
