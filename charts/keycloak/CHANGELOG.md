# Changelog

All notable changes to this chart are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).
Chart versions follow [Semantic Versioning](https://semver.org/).

## [0.4.0] - 2026-12-18

### Changed

- **Keycloak bumped from 26.6.2 to 26.8.3** (`image.tag`, `appVersion`, `artifacthub.io/images`).
  This crosses two upstream minor releases (26.7, 26.8). Keycloak only supports rolling updates
  between identical versions, so scale the StatefulSet to 0 before `helm upgrade`. Back up the
  database first, because the schema migrates on first start. The README "Upgrading" section
  has the steps.
- **Upstream behaviour changes worth checking before you upgrade** (from the upstream upgrading guide):
  - 26.8.2: the Admin REST API enforces an audience check. Custom clients and service accounts
    that call it need the `kc-admin-api` client scope, or they get `401`. The built-in
    `admin-cli` and `security-admin-console` get the scope automatically.
  - 26.8.0: brute-force login-failure data is stored in the database by default
    (`login-failures:v2`). `login-failures:v1` is deprecated.
  - 26.8.0: Quarkus is upgraded from 3.33 to 3.40. Custom providers that use Quarkus
    internals should be retested.
  - 26.8.1: SMTP STARTTLS is enforced when enabled, with no plaintext fallback.
  - 26.7.3: OIDC response parameters (`state`, `code`, `session_state`) in redirect URIs are
    rejected by default.
  - 26.7.0: the default `shutdown-timeout` goes from 1s to 10s. The chart's
    `terminationGracePeriodSeconds: 60` already allows for it.
- Management port 9000, the `/health/*` paths, JGroups ports 7800/57800, the `kubernetes` cache
  stack and the container image layout (UID 1000, `/opt/keycloak/data`, `/opt/keycloak/lib/quarkus`)
  are the same as in 26.6.2. NetworkPolicy, probes, security context and the `readOnlyRootFilesystem`
  mounts need no changes.

### Added

- **`KC_CACHE_EMBEDDED_NODE_NAME` set to the pod name** through the downward API. This is the
  first-class option added in Keycloak 26.8 and is what upstream recommends for Kubernetes
  deployments that don't use the Operator. Without it, every start gets a random node name,
  which makes it hard to match Infinispan/JGroups logs and metrics across restarts. If the
  variable is already set in `keycloak.extraEnv`, the chart doesn't add its own.

### Security

- Includes all upstream security fixes released from 26.6.3 to 26.8.3. Notable ones:
  - CVE-2026-114461: authentication bypass leading to account takeover in the WebAuthn
    passwordless authenticator (26.8.3)
  - CVE-2026-112206: unauthenticated heap exhaustion through pushed authorization requests (26.8.3)
  - CVE-2026-116470: SCIM user listing returned PII without per-user view authorization (26.8.3)
  - CVE-2026-117691: SAML redirect-binding signature bypass that allowed broker login as any user (26.8.2)
  - CVE-2026-107889: stored XSS on the login page through a `kcSanitize` bypass (26.8.2)
  - CVE-2026-110932: unauthenticated disk exhaustion through the theme gzip cache (26.8.2)
  - CVE-2026-107121: SMTP STARTTLS downgrade to plaintext (26.8.1)
  - CVE-2026-101333: unbounded metric series creation through the `idp` tag on broker login (26.8.1)
  - CVE-2026-12388: admin role escalation through identity provider mappers (26.8.0)
  - CVE-2026-17526: the `impersonation` role could impersonate a realm administrator (26.7.4)
  - CVE-2026-9796: admin role rename TOCTOU that allowed realm-wide escalation from `manage-clients` (26.7.0)
  - CVE-2026-4874: server-side request forgery through OIDC token endpoint manipulation (26.6.3)

  For the full list, see the upstream release notes:
  https://github.com/keycloak/keycloak/releases

---

## [0.3.5] - 2026-07-08

### Changed

- **`arieotech-lib` dependency bumped to 0.2.0** — required so `helm dependency build` resolves
  against the library chart's new version (adds Istio Ambient helpers used by the `keda` chart).
  No functional change to this chart's rendered output.

---

## [0.3.4] - 2026-06-11

### Fixed

- **`KC_HEALTH_ENABLED` / `KC_METRICS_ENABLED` duplicate env keys** — when either variable was
  already declared in `keycloak.extraEnv`, the chart rendered a second entry for the same name.
  Kubernetes rejects pods with duplicate `env` keys with a validation error on `helm upgrade`.
  The template now collects all names from `extraEnv` first and only emits the managed variables
  when they are not already present.

---

## [0.3.3] - 2026-06-11

### Changed
- **README overhaul** — added Table of Contents, "How HA clustering works" architecture section,
  full "Installing the Chart" section with production and dry-run patterns, "Testing" section
  documenting `helm test` and smoke test coverage, "Upgrading" section with 0.3.3 migration notes,
  "Istio Ambient Mesh" section, and parameter tables for `dbchecker`, `soc2`, and `dpdp`. All
  configuration keys now have corresponding table entries; no undocumented values remain.

### Fixed

- **`readOnlyRootFilesystem` crash on startup** — Keycloak's Quarkus runtime writes
  `transformed-bytecode.jar` to `/opt/keycloak/lib/quarkus/` on every cold start when
  the env-var configuration differs from the pre-built image defaults. With
  `readOnlyRootFilesystem: true` (our PSA baseline) this caused an immediate crash loop.
  Fixed by adding an `init-quarkus` init container that copies the pre-built Quarkus lib
  into a writable `quarkus-lib` emptyDir, which the main container mounts at the same
  path. Uses `cp -r` (not `cp -rp` — `-p` fails as non-root on a root-owned emptyDir).

- **`KC_HEALTH_ENABLED` missing — all probes failed on every install** — Keycloak 26.x
  does not expose `/health/*` on port 9000 unless `KC_HEALTH_ENABLED=true` is explicitly
  set. Without it the startup, liveness, and readiness probes all returned "connection
  refused", causing the StatefulSet to never reach Ready state. `KC_HEALTH_ENABLED=true`
  is now set unconditionally. `KC_METRICS_ENABLED=true` is also added when
  `metrics.enabled=true` so the `/metrics` endpoint is actually active.

- **Management port 9000 missing from main Service** — the main ClusterIP Service only
  exposed HTTP (80) and HTTPS (443). Port 9000 (Keycloak management interface) was absent,
  so Prometheus ServiceMonitors configured with `port: management` could not scrape
  `/metrics`, and `helm test` pods could not reach `/health/*`. Port 9000 is now a named
  `management` port on the main Service.

- **Headless Service JGroups port was 7600 (wrong)** — Keycloak 25+ changed the
  Infinispan JGroups bind port from 7600/57600 to 7800/57800. The NetworkPolicy was
  updated in v0.2.0 but the headless Service still exposed 7600. Fixed to 7800 + 57800.

### Added

- **Full OIDC E2E smoke test** (`templates/tests/test-smoke.yaml`) — runs as part of
  `helm test` (and therefore `ct install` in CI). Covers:
  - Health checks on management port 9000 (`/health/ready`, `/health/live`)
  - Admin token acquisition (master realm)
  - Realm create → verify in list
  - Public OIDC client creation
  - User creation with full profile (`firstName`, `lastName`, `email`,
    `emailVerified: true` — required by KC 26.x `VERIFY_PROFILE` authenticator for
    direct grant to succeed)
  - Password set via reset-password endpoint
  - OIDC direct grant with `scope=openid` → access_token + id_token + refresh_token
  - Userinfo endpoint (HTTP 200)
  - Token refresh
  - Logout (session revocation)
  - Realm cleanup

## [0.3.2] - 2026-06-05

### Changed
- Expanded README with troubleshooting guide, performance tuning section, External Secrets Operator guide, production checklist, and full configuration reference

## [0.3.1] - 2026-06-04

### Added
- Artifact Hub category (`security`), expanded links, and `containsSecurityUpdates` annotation

## [0.3.0] - 2026-06-04

### Changed
- Track Keycloak 26.6.2 (upstream app version bump from 26.1.4)

## [0.2.1] - 2026-05-29

### Fixed
- Icon URL updated to working keycloak.org path (`icon.svg` replaces broken `keycloak_icon_64px.svg`)

## [0.2.0] - 2026-05-27

### Fixed

- **JGroups ports corrected to 7800/57800** — Keycloak 25+ changed the Infinispan
  clustering ports from 7600/57600 to 7800/57800. The NetworkPolicy and egress rules
  were updated accordingly. Clusters on Keycloak 25+ would have had silent clustering
  failures with the old port values.

- **Feature flags now wired** — `keycloak.features.tokenExchange` and
  `keycloak.features.adminFineGrainedAuthz` values existed in values.yaml but were
  never passed to the container as `KC_FEATURES`. They now correctly map to the
  `KC_FEATURES` environment variable.

- **Proxy configuration no longer hardcoded** — `KC_PROXY_HEADERS` was hardcoded to
  `xforwarded` and `KC_HOSTNAME_STRICT` was hardcoded to `false`. Both are now
  configurable via the new `proxy.*` values section.

### Added

- **Realm import** (`realmImport.enabled`) — provide realm JSON in values and the chart
  mounts it at `/opt/keycloak/data/import/` with `--import-realm` in the startup args.
  Import is idempotent — Keycloak skips realms that already exist. Pod restarts when
  realm ConfigMap changes (checksum annotation).

- **Database checker init container** (`dbchecker.enabled`) — a lightweight busybox
  init container that polls PostgreSQL on `database.host:database.port` before
  Keycloak starts. Prevents false startup failures during cluster cold-starts when
  the database pod may not be ready yet.

- **`skipInitContainers`** — set `true` to skip init containers entirely when the
  deployment environment requires it. Keycloak's own retry loop handles database
  connectivity in this case.

- **Generic secrets** (`secrets.*`) — create arbitrary `Secret` resources alongside
  the chart. Useful for LDAP bind credentials, SMTP passwords, and custom provider
  configuration without needing a separate manifest.

- **`terminationGracePeriodSeconds`** (default: 60) — configurable termination grace
  period. 60s gives Infinispan time to redistribute session ownership to surviving
  replicas before the pod exits. Increase for clusters with large session caches.

- **AZ topology spread constraint** — a second `TopologySpreadConstraint` on
  `topology.kubernetes.io/zone` with `whenUnsatisfiable: ScheduleAnyway` added to
  defaults alongside the existing node-level constraint. Pods now spread across both
  nodes and availability zones by default.

### Changed

- **Startup probe window extended to 315s** — changed from `initialDelaySeconds: 30,
  failureThreshold: 18, periodSeconds: 10` (210s max) to `initialDelaySeconds: 15,
  failureThreshold: 60, periodSeconds: 5` (315s max). Large realms with
  `--import-realm` can take 3–4 minutes on a cold start, especially on the first
  install with many clients and roles.



All notable changes to this chart are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).
Chart versions follow [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-05-19

### Added
- Initial release — production-grade Keycloak chart using official `quay.io/keycloak/keycloak` image
- HA mode with Infinispan session clustering via Kubernetes DNS discovery (JGroups `kubernetes` stack)
- StatefulSet with `Parallel` pod management for faster rolling updates
- JSON Schema validation for all values (`values.schema.json`)
- NetworkPolicy enabled by default — deny-all with explicit allow-list for HTTP, HTTPS, management, JGroups
- PSA restricted-mode compatible security contexts
- PodDisruptionBudget (enabled by default when replicaCount > 1)
- HorizontalPodAutoscaler support (autoscaling/v2)
- Prometheus Operator ServiceMonitor support
- SOC2 defaults: structured JSON audit logging, TLS enforcement option
- DPDP defaults: PII masking flag, data residency namespace annotation support
- Default pod anti-affinity to spread replicas across nodes
- TopologySpreadConstraints for even distribution
- Startup probe with 180s tolerance for large-realm cold starts
- `helm test` connection test pod
- CI test profiles: default, HA, SOC2-hardened
### Keycloak version
- Default appVersion: 25.0.6
