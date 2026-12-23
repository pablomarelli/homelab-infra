# Monitoring & Alerting

The observability stack follows the **PLG** pattern: Prometheus (metrics) + Loki (logs) + Grafana (visualization), with Grafana Alloy as the unified collector. All components run in the `monitoring` namespace.

For the step-by-step checklist to wire Prometheus metrics, Grafana dashboards, Umami analytics, and Uptime Kuma for a new application, see [14 — App Observability & Analytics](14-app-observability-and-analytics.md).

---

## Stack overview

```
Pods (all namespaces)
   │  stdout/stderr logs
   ▼
Grafana Alloy (DaemonSet)
   │  scrapes pod logs via Kubernetes SD
   │  normalizes log levels
   ▼
Loki (single-binary, filesystem storage)
   │
   └──► Grafana (Loki datasource)

Node / kube-state-metrics / cAdvisor
   │  Prometheus metrics
   ▼
Prometheus (15d retention, 10Gi PVC)
   │
   ├──► Grafana (Prometheus datasource)
   └──► Alertmanager
              │
              ▼
           Discord webhooks
```

---

## Prometheus

Deployed via `kube-prometheus-stack` (Helm chart v82.6.0). Configuration: `manifests/kube-prometheus-stack/values.yaml`.

Key settings for a single-node homelab:
- **Retention:** 15 days
- **Storage:** 10Gi PVC
- Components disabled (not present on single-node k3s): `etcd`, `kubeScheduler`, `kubeControllerManager`, `kubeProxy`

---

## Loki

Deployed in `SingleBinary` mode (all components in one pod). Configuration: `manifests/loki/values.yaml`.

- **Storage:** Filesystem (10Gi PVC) — no object storage dependency
- **Mode:** Single binary, no gateway, no distributed components
- **Retention:** Configured via Loki's built-in compactor

Loki has no public UI — it is accessed exclusively through Grafana as a datasource.

---

## Grafana Alloy

Deployed as a `DaemonSet` — one pod per node. Configuration: `manifests/alloy/values.yaml`.

Alloy handles log collection:
1. Discovers all running pods via the Kubernetes API (Kubernetes SD).
2. Reads logs from the container runtime (CRI format).
3. Parses structured JSON logs where available.
4. Normalizes log level labels (maps variants like `warn`, `WARNING`, `Warn` → `warning`).
5. Ships logs to Loki with labels: `namespace`, `pod`, `container`, `node`.

---

## Alertmanager

Configuration: `manifests/alertmanager-config/alertmanager-main.yaml`.

### Routing

| Severity | Action |
|---|---|
| `critical` | Posted to Discord |
| `warning` | Posted to Discord |
| `info` | Silenced |
| `none` | Silenced |

### Inhibition rules

Critical alerts suppress their corresponding warning alerts to reduce noise.

### Discord integration

Two webhook aliases are configured; aliases are not Discord channel names:

| Webhook alias | Discord channel | Label | Used for |
|---|---|---|---|
| `discord-main` | `#notificaciones-infra` | `notifications.argocd/channel: main` | Application deployments |
| `discord-infra` | `#notificaciones-infra` | `notifications.argocd/channel: infra` | Infrastructure changes |

The Discord webhook URLs are stored in the `homelab-secrets` 1Password vault, in the `argocd-notifications` item. Keep the exact field names `discord-main-webhook-url` and `discord-infra-webhook-url`; change their values when replacing webhooks, not their names. External Secrets copies them into the `argocd/argocd-notifications-secret` Kubernetes Secret hourly. Webhook display names and destination channels are configured in Discord; record their non-secret names here, never their URLs.

Both fields currently contain the same working webhook URL. They are separate routing aliases, not duplicate fields to remove: the current configuration requires both. Delivery tests for both aliases returned HTTP 204 after the missing main field was restored.

### ntfy deploy notifications

Argo CD Notifications also posts deploy status updates directly to the in-cluster `ntfy` service (`http://ntfy.monitoring.svc.cluster.local`) on the `deploys` topic:

- **Triggers:** `on-sync-succeeded` (synced and `Healthy`) and `on-sync-failed` (`Error` / `Failed`).
- **Scope:** All Applications labeled `notifications.argocd/channel: main` + `notifications.argocd/profile: app`, plus any Application explicitly labeled `notifications.argocd/ntfy: deploys` (such as `home-assistant`).
- **Secret:** Store the `ntfy-publisher` token in 1Password (`homelab-secrets` vault, `argocd-notifications` item, field `ntfy-publisher-token`). External Secrets syncs it into `argocd/argocd-notifications-secret`.

### Custom disk alerts

`manifests/alertmanager-config/custom-disk-alerts.yaml` adds `PrometheusRule` resources for disk space:

| Alert | Threshold | Severity |
|---|---|---|
| `DiskSpaceLow` | < 30% free | `warning` |
| `DiskSpaceLow` | < 20% free | `warning` |
| `DiskSpaceCritical` | < 10% free | `critical` |

---

## Grafana

Deployed as part of `kube-prometheus-stack`. Access: `grafana.pablomarelli.dev`.

### Authentication

Grafana uses Authentik as its OAuth2 provider (native integration, not Traefik forward auth). Configuration is in `manifests/kube-prometheus-stack/values.yaml` under `grafana.grafana.ini.auth.generic_oauth`.

### Dashboards as code

Dashboards are stored as `ConfigMap` resources in `manifests/grafana-dashboards/`. Grafana's sidecar container discovers them automatically via the label `grafana_dashboard: "1"`.

`Homelab Overview` is configured as Grafana's default home dashboard (`grafana.ini` → `dashboards.default_home_dashboard_path: /tmp/dashboards/homelab-overview.json`), showing an Uptime Kuma-style status grid for all applications and platform services as soon as you open Grafana.

| Dashboard | File | Purpose |
|---|---|---|
| Homelab Overview (Home) | `configmap-homelab-overview.yaml` | Default landing page: cluster vitals, UP/DEGRADED/DOWN status grid for all apps and infra, Traefik traffic, Loki errors, backups, and Argo CD snapshot |
| Application logs | `configmap-application-logs.yaml` | Loki logs across all application namespaces (discovered dynamically) |
| Application HTTP metrics | `configmap-application-metrics.yaml` | Shared Prometheus HTTP throughput, 5xx rate, p50/p95/p99 latency, and pod CPU/memory for instrumented apps |
| Error overview | `configmap-error-overview.yaml` | Error-level log aggregation across all namespaces |
| Infrastructure logs | `configmap-infrastructure-logs.yaml` | Logs from `kube-system`, `argocd`, `infrastructure`, and `external-secrets` |
| Observability logs | `configmap-observability-logs.yaml` | Logs from the `monitoring` namespace (including Dozzle and ntfy) |
| Traefik Ingress | `configmap-traefik.yaml` | Global HTTP traffic, 4xx/5xx error rates, latency percentiles, and open connections across all routed services |
| Backups & Storage | `configmap-backups-storage.yaml` | Backup CronJob freshness/failures, Easy Media Share storage usage vs 250 GiB threshold, PVC utilization, and node disks |
| PostgreSQL | `configmap-postgresql.yaml` | Shared PostgreSQL health, connections, database sizes, cache hit ratio, transactions, and deadlocks (`postgres-exporter` sidecar) |
| Argo CD (GitOps) | `configmap-argocd.yaml` | Application sync/health status table, sync activity, and controller reconciliation latency |
| Edge & Auth | `configmap-edge-auth.yaml` | Cloudflare Tunnel HA connections/requests/errors and Authentik HTTP responses/latency |

To add a new dashboard:
1. Export the JSON from Grafana UI (Dashboard → Share → Export).
2. Create a new `ConfigMap` in `manifests/grafana-dashboards/` with the label `grafana_dashboard: "1"`.
3. Embed the JSON in the `data` field.
4. Commit — ArgoCD syncs the ConfigMap and Grafana's sidecar picks it up automatically.

---

## Datasources

Both datasources are configured in the `kube-prometheus-stack` Helm values:

| Datasource | URL |
|---|---|
| Prometheus | `http://kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090` |
| Loki | `http://loki.monitoring.svc.cluster.local:3100` |
