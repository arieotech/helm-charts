# Arieotech Valkey Helm Chart

Production-grade [Valkey 9.2.2](https://valkey.io) with Sentinel high availability on
by default. Valkey is the BSD-licensed, Linux Foundation fork of Redis; clients and
commands are compatible.

A default install gives you 1 primary, 2 replicas and 3 Sentinels, with password auth,
a NetworkPolicy, PodDisruptionBudgets, memory limits and metrics. The chart is built
so that the normal day-2 operations (rolling update, node drain, pod eviction) do not
drop writes the primary has already acknowledged.

## Why this chart

The official [valkey-io/valkey-helm](https://github.com/valkey-io/valkey-helm) chart
has most of the building blocks, but they are off by default and several open issues
affect failover. This chart turns them on and fixes those paths:

| Upstream issue | What happens | This chart |
|----------------|--------------|------------|
| [#344](https://github.com/valkey-io/valkey-helm/issues/344) | preStop hands the primary role back to a stale pod; acknowledged writes are lost | preStop runs `SENTINEL FAILOVER ... COORDINATED`: the primary pauses writes, waits for the chosen replica to catch up, then hands over |
| [#345](https://github.com/valkey-io/valkey-helm/issues/345) | a restarting primary comes back writable | a pod asks Sentinel who the primary is before it serves and never promotes itself |
| [#369](https://github.com/valkey-io/valkey-helm/issues/369) | a rolling update fails over twice | replicas are ready only when replication is up and the initial sync is done |
| [#387](https://github.com/valkey-io/valkey-helm/issues/387) | `OrderedReady` deadlocks with a replication-aware probe | `podManagementPolicy: Parallel` |
| [#368](https://github.com/valkey-io/valkey-helm/issues/368) | Sentinel stalls on lost DNS replies | Sentinel gets a `dnsConfig` with low `ndots`, short timeouts and `single-request-reopen` |
| [#302](https://github.com/valkey-io/valkey-helm/issues/302) | one credential for everything | separate least-privilege ACL users for the app, replication, Sentinel and the exporter |
| [#261](https://github.com/valkey-io/valkey-helm/issues/261) | `users.acl` is not persisted | the ACL file lives on the PVC; users you add with `ACL SETUSER` + `ACL SAVE` survive restarts |
| [#136](https://github.com/valkey-io/valkey-helm/issues/136) | no replica-only read endpoint | `<release>-valkey-read` Service selects replicas only |
| [#315](https://github.com/valkey-io/valkey-helm/issues/315), [#276](https://github.com/valkey-io/valkey-helm/issues/276) | no resource limits, no default user | memory limit, `maxmemory` derived from it, UID/GID 999, PSA restricted |
| [#209](https://github.com/valkey-io/valkey-helm/issues/209) | no end-to-end tests | three `helm test` pods: connection, replication, Sentinel |

## Architecture

```
                 clients (label <release>-valkey-client=true)
                     |                          |
          <release>-valkey (primary)   <release>-valkey-read (replicas)
                     |                          |
     +---------------+--------------------------+-----------+
     |  valkey-0 (primary)   valkey-1 (replica)   valkey-2   |  StatefulSet, PVC each
     |  [valkey | role-labeler | exporter]                   |
     +-----------------------------^-------------------------+
                                   | monitor, failover
               sentinel-0     sentinel-1     sentinel-2        StatefulSet, quorum 2
```

- **Sentinel is the only authority on who the primary is.** Data pods ask it on
  startup; they never decide for themselves.
- **Stable names.** Sentinel and replication use each pod's DNS name
  (`valkey-N.<release>-valkey-headless...`) instead of its IP, so a restarted pod keeps
  its identity and Sentinel never keeps stale entries.
- **Primary Service without Sentinel-aware clients.** A small `role-labeler` sidecar
  (curl image, 5m CPU) labels its own pod `valkey.arieotech.io/role=master|replica`.
  The `<release>-valkey` Service selects the primary by that label and the `-read`
  Service selects replicas. It needs `get`/`patch` on its own pods only (a Role scoped
  by `resourceNames`).
- **Sentinel-aware clients** can connect to `<release>-valkey-sentinel:26379` with
  master set `mymaster` instead. Sentinel returns DNS names, so the client must run in
  the cluster.

## Failover behaviour (measured)

Measured on a 3-node kind cluster with a client writing `SET` in a tight loop and
checking every acknowledged key afterwards. Writes that got an error were retried by
nobody and are not counted; writes that got `OK` were all read back.

| Event | Write errors | Acknowledged writes lost | Two primaries seen |
|-------|--------------|--------------------------|--------------------|
| `kubectl rollout restart` (all 3 data pods, primary included) | about 4 s | 0 | never |
| `kubectl delete pod` on the primary (drain/eviction path) | under 1 s | 0 | never |
| `valkey-server` on the primary killed with SIGKILL | about 11 s (`down-after` 5 s + failover) | 0 | never |
| Every data and Sentinel pod deleted at once | until pods are back | 0 | never |

During failover clients see `NOREPLICAS`, `READONLY` or connection errors and must
retry. No write is accepted by a pod that is about to lose it.

`kubectl delete --force --grace-period=0` on the primary is the one case that is
slower (about 25 s): Kubernetes starts the preStop failover and then kills the
container before it can finish, so Sentinel waits for that failover to time out.
Avoid force-deleting the primary.

## Prerequisites

- Kubernetes 1.30 or later
- A default StorageClass (or set `valkey.persistence.storageClass`)
- Optional: cert-manager 1.14+ for `tls.certManager`
- Optional: Prometheus Operator CRDs for `metrics.serviceMonitor` and `metrics.prometheusRule`

## Quick start

```bash
helm repo add arieotech https://charts.arieotech.com
helm repo update

helm install cache arieotech/valkey --namespace cache --create-namespace

# Password for the "default" user
kubectl get secret -n cache cache-valkey \
  -o jsonpath='{.data.default-password}' | base64 -d
```

The NetworkPolicy only lets in pods that carry the client label, so label your
application pods:

```yaml
metadata:
  labels:
    cache-valkey-client: "true"
```

Then connect to `cache-valkey.cache.svc:6379` (writes) or
`cache-valkey-read.cache.svc:6379` (reads that may be slightly stale).

## Production install

```bash
helm install cache arieotech/valkey -n cache --create-namespace -f values-prod.yaml
```

```yaml
# values-prod.yaml
image:
  digest: sha256:4f4df4329a2987d49cc51196136f523cbba2f8bd331cca23a7d85ca058e2d28d

auth:
  existingSecret: valkey-auth     # keys: default-password, replication-password,
                                  # sentinel-password, sentinel-node-password, exporter-password

tls:
  enabled: true
  certManager:
    enabled: true
    issuerRef:
      name: internal-ca
      kind: ClusterIssuer

valkey:
  resources:
    requests: { cpu: 500m, memory: 4Gi }
    limits: { cpu: "2", memory: 4Gi }
  persistence:
    size: 32Gi
    storageClass: gp3

sentinel:
  replicas: 5
  quorum: 3

metrics:
  serviceMonitor:
    enabled: true
  prometheusRule:
    enabled: true
```

See `ci/ha-values.yaml` and `ci/soc2-values.yaml` for complete examples.

## Authentication and users

Auth cannot be turned off. The chart manages these ACL users:

| User | Used by | Permissions |
|------|---------|-------------|
| `default` | your application | `auth.defaultUserPermissions` (default `~* &* +@all`) |
| `replicator` | replicas | `PSYNC`, `REPLCONF`, `PING` only |
| `sentinel` | Sentinel | the commands Sentinel sends to data nodes only |
| `exporter` | redis_exporter | read-only `INFO`/`CONFIG GET`/`LATENCY`/`SLOWLOG` and similar |

Passwords are generated on first install, kept on upgrade (`lookup`) and the Secret
is annotated `helm.sh/resource-policy: keep`. The ACL file on disk stores SHA-256
hashes, not passwords.

Add application users with `auth.extraUsers`:

```yaml
auth:
  extraUsers:
    - name: reports
      permissions: "~report:* -@all +get +mget +scan"
      existingSecret: reports-valkey
      passwordKey: password
```

Users created at runtime with `ACL SETUSER` and saved with `ACL SAVE` are kept across
restarts. The managed users above are rewritten on every start.

## TLS

`tls.enabled: true` switches every port (clients, replication, Sentinel) to TLS. Give
it a Secret with `tls.crt`, `tls.key` and `ca.crt` (`tls.existingSecret`), or let
cert-manager issue one (`tls.certManager.enabled`). For a quick test without your own
CA, `tls.certManager.selfSigned: true` creates a private CA for the release.

`tls.authClients: true` also requires client certificates (mutual TLS).

## Memory and persistence

- `maxmemory` is set to `valkey.config.maxmemoryPercent` (75%) of the container memory
  limit, leaving room for replication buffers, AOF rewrite and fragmentation.
- `maxmemoryPolicy: noeviction` is the default: Valkey returns an error when full
  instead of silently dropping data. Set `allkeys-lru` for a pure cache.
- AOF (`appendfsync everysec`) and RDB snapshots are both on. Each pod has its own PVC;
  the PVCs are kept when you uninstall or scale down (`retentionPolicy: Retain`).
- `min-replicas-to-write 1`: the primary refuses writes when no replica is in sync
  (`NOREPLICAS`). This is what stops a primary cut off by a network partition from
  accepting writes that will be thrown away. Set
  `valkey.config.minReplicasToWrite: 0` if you prefer availability over that guarantee.

### Cold start

When every pod restarts at once (for example a full-cluster restart), Sentinel has no
memory of the previous primary. The Sentinels then look for a data pod that reports
itself as primary, and if there is none they bootstrap with `valkey-0`. Replicas then
resync from that pod's dataset. If `valkey-0`'s data was older than another pod's,
the difference is lost. Keep at least one Sentinel running during maintenance to
avoid this.

## Istio Ambient

```yaml
istio:
  ambient:
    enabled: true
```

adds `istio.io/dataplane-mode: ambient` to every pod and opens port 15008 (HBONE) in
the NetworkPolicy. Sentinel and replication traffic then go through ztunnel with mTLS.
Do not combine with `tls.enabled` unless you need TLS end to end.

## Monitoring

A redis_exporter sidecar runs in every data pod on port 9121. The
`<release>-valkey-metrics` headless Service and the optional ServiceMonitor point at it.

The PrometheusRule (`metrics.prometheusRule.enabled`) has these alerts:
`ValkeyDown`, `ValkeyNoPrimary`, `ValkeyMultiplePrimaries`, `ValkeyReplicationBroken`,
`ValkeyReplicaLagHigh`, `ValkeyTooFewReplicas`, `ValkeyMemoryHigh`,
`ValkeyEvictingKeys`, `ValkeyRejectedConnections`.

## Compliance defaults

- **SOC2** (`soc2.auditLogging.enabled`, on by default): ACL log (failed auth and
  denied commands), slow log and latency monitor are on. Startup scripts log in
  `key=value` format to stdout. Turn on `tls.enabled` for encryption in transit.
- **DPDP** (`dpdp.dataResidency`): adds `arieotech.com/data-residency: <region>` to
  pods and PVCs. No personal data is put in labels or annotations.

## Migrating an existing dataset

Do not point the new primary at the old server with `REPLICAOF`: Sentinel manages
replication in this chart and will undo it. Copy the data in through the client port
instead, with a sync tool such as [RedisShake](https://github.com/tair-opensource/RedisShake)
(sync mode, which follows the source's replication stream until you cut over):

1. Install this chart.
2. Run the sync tool as a pod labelled `<release>-valkey-client: "true"`, with the
   old server as the source and `<release>-valkey:6379` as the target, logging in as
   the `default` user.
3. When the sync has caught up, stop writes to the old server, let the tool drain,
   and move your clients to `<release>-valkey`.

## Production checklist

- [ ] `auth.existingSecret` set, managed by External Secrets or your secret store
- [ ] `image.digest` pinned (also `metrics.exporter.image.digest`, `roleLabeler.image.digest`)
- [ ] `valkey.resources.limits.memory` sized for the dataset plus 25%
- [ ] `valkey.persistence.size` at least 2x the memory limit (AOF rewrite headroom)
- [ ] `valkey.persistence.storageClass` set to a zone-aware class with `WaitForFirstConsumer`
- [ ] `architecture: replication` with 3 data pods and 3 or 5 Sentinels (default)
- [ ] Pods spread across zones (default topology spread) or nodes (`ci/ha-values.yaml`)
- [ ] `networkPolicy.enabled: true` (default) and application pods labelled `<release>-valkey-client: "true"`
- [ ] `tls.enabled: true` or Istio Ambient for encryption in transit
- [ ] `metrics.serviceMonitor.enabled: true` and `metrics.prometheusRule.enabled: true`
- [ ] `valkey.config.maxmemoryPolicy` chosen on purpose (`noeviction` for data, `allkeys-lru` for cache)
- [ ] Clients retry on `NOREPLICAS`, `READONLY` and connection errors
- [ ] `helm test <release>` passes after install

## Values reference

| Parameter | Default | Description |
|-----------|---------|-------------|
| `architecture` | `replication` | `replication` (primary + replicas + Sentinel) or `standalone` |
| `image.tag` | `9.2.2` | Valkey version; `latest` is rejected by the schema |
| `image.digest` | `""` | Pin the image by digest |
| `auth.existingSecret` | `""` | Secret with all five password keys; generated when empty |
| `auth.extraUsers` | `[]` | Extra ACL users with passwords from Secrets |
| `tls.enabled` | `false` | TLS on every port |
| `tls.certManager.enabled` | `false` | Issue the certificate with cert-manager |
| `valkey.replicas` | `3` | Data pods (1 primary + replicas) |
| `valkey.config.maxmemoryPercent` | `75` | `maxmemory` as a percentage of the memory limit |
| `valkey.config.maxmemoryPolicy` | `noeviction` | Eviction policy |
| `valkey.config.minReplicasToWrite` | `1` | Replicas that must be in sync for the primary to accept writes |
| `valkey.persistence.size` | `8Gi` | PVC size per data pod |
| `valkey.readService.enabled` | `true` | Replica-only Service |
| `sentinel.replicas` | `3` | Sentinel pods |
| `sentinel.quorum` | `2` | Sentinels that must agree the primary is down |
| `sentinel.downAfterMilliseconds` | `5000` | Time before a primary is considered down |
| `metrics.enabled` | `true` | redis_exporter sidecar |
| `metrics.serviceMonitor.enabled` | `false` | ServiceMonitor |
| `metrics.prometheusRule.enabled` | `false` | PrometheusRule |
| `networkPolicy.enabled` | `true` | Deny by default, allow labelled clients |
| `networkPolicy.allowExternalClients` | `false` | Allow any pod to reach the client port |
| `istio.ambient.enabled` | `false` | Enrol pods in Istio Ambient |
| `soc2.auditLogging.enabled` | `true` | ACL log, slow log, latency monitor |
| `dpdp.dataResidency.enabled` | `false` | Data residency annotation |

`values.yaml` documents every parameter, and `values.schema.json` validates them.

## Not in this chart

Valkey Cluster (sharded) mode. For sharding, use the
[valkey-operator](https://github.com/valkey-io/valkey-operator), which manages slot
migration and resharding properly. A Helm chart cannot.

## License

Apache 2.0. Valkey itself is BSD-3-Clause.
