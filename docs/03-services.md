# Services Catalog

Full list of services running in the cluster, their namespaces, public URLs, and auth status.

## Infrastructure layer

| Service | Namespace | URL | Auth | Notes |
|---|---|---|---|---|
| ArgoCD | `argocd` | `argocd.pablomarelli.dev` | ArgoCD native | GitOps controller |
| Traefik | `kube-system` | — | — | k3s default ingress; no public UI |
| cloudflared | `infrastructure` | — | — | Cloudflare Tunnel daemon; no public UI |
| External Secrets Operator | `external-secrets` | — | — | Syncs secrets from 1Password |
| Sealed Secrets controller | `kube-system` | — | — | Decrypts Sealed Secrets |
| Tailscale Operator | `tailscale` | — | Tailscale OAuth (ESO) | Exposes private Ingress/LoadBalancer services on tailnet |
| cert-manager | `cert-manager` | — | Cloudflare DNS-01 (ESO) | Issues Let's Encrypt TLS certificates for private `*.pablomarelli.dev` domains |
| Traefik (private) | `traefik-private` | `traefik-private.<tailnet>.ts.net` | Tailscale only (`tag:k8s-admin`) | Dedicated Ingress controller (`traefik-private`) isolated from Cloudflare Tunnel |

## Auth layer

| Service | Namespace | URL | Auth | Notes |
|---|---|---|---|---|
| Authentik server | `monitoring` | `auth.pablomarelli.dev` | Self | IdP for SSO and forward auth |
| Authentik outpost | `monitoring` | — | — | Embedded proxy for Traefik forward auth |

## Monitoring & observability

| Service | Namespace | URL | Auth | Notes |
|---|---|---|---|---|
| Grafana | `monitoring` | `grafana.pablomarelli.dev` | Authentik OAuth2 | Dashboards, logs, metrics |
| Prometheus | `monitoring` | — | — | Metrics scraping; no public UI |
| Alertmanager | `monitoring` | — | — | Routes alerts to Discord |
| Loki | `monitoring` | — | — | Log storage; no public UI |
| Grafana Alloy | `monitoring` | — | — | DaemonSet log collector |
| Dozzle | `monitoring` | `dozzle.pablomarelli.dev` | Authentik forward auth | Live Kubernetes pod log viewer |
| Headlamp | `monitoring` | `headlamp.<tailnet>.ts.net` | Tailscale only (`tag:k8s-admin`) | Read-only Kubernetes dashboard (no secrets access) |
| Homepage | `monitoring` | `homelab.pablomarelli.dev` | Tailscale only (`tag:k8s-admin`) | Private homelab dashboard cataloging all public & Tailscale services |
| ntfy | `monitoring` | `ntfy.pablomarelli.dev` | ntfy native token/user auth | Private push notification service |
| Uptime Kuma | `monitoring` | `status.pablomarelli.dev` | Mixed (see below) | Public status page + protected admin |
| Umami dashboard | `monitoring` | `analytics.pablomarelli.dev` | Cloudflare Access + Umami native | Private web analytics UI |
| Umami collector | `monitoring` | `analytics-collector.pablomarelli.dev` | None (public) | Public script and event ingestion endpoint for tracked sites |

### Uptime Kuma auth split

The status page uses route-level auth splitting via Traefik IngressRoutes:

| Path | Public / Protected |
|---|---|
| `/` | Redirects to public status page |
| `/status/*` (except `/status/internal`) | Public |
| `/dashboard`, `/settings`, `/manage-status-page`, `/add-status-page`, `/setup`, `/maintenance`, `/status/internal` | Protected — Authentik forward auth |

## Applications

| Service | Namespace | URL | Auth | Source |
|---|---|---|---|---|
| dev-portfolio | `portfolio` | `portfolio.pablomarelli.dev` | None (public) | `manifests/dev-portfolio/` |
| Data Library | `data-library` | `data.pablomarelli.dev` | None (public) | `manifests/data-library/` |
| finance-manager | `finance` | `finance.pablomarelli.dev` | App-level | `github.com/PabloMarelli/finance-manager` |
| Forgejo | `forgejo` | `git.pablomarelli.dev` | Forgejo native | `manifests/forgejo/` |
| Home Assistant | `home-assistant` | `home.pablomarelli.dev` | App-level | `manifests/home-assistant/` |
| Easy Media Share | `media-share` | `share.pablomarelli.dev` | Mixed: Authentik owners, public token links | `manifests/easy-media-share/` |
| Family Manager | `family-manager` | `family.pablomarelli.dev` | App-level (OIDC) | `manifests/family-manager-frontend/`, `manifests/family-manager-backend/` |
| RepBook | `repbook` | `repbook.pablomarelli.dev` | App-level (OIDC) | `manifests/workout-tracker/` |
| Architecture Firm Manager | `architecture-firm-manager` | `arq.pablomarelli.dev` | App-level (OIDC) + Authentik admin | `manifests/architecture-firm-manager-*` |
| GeoLingo | `geolingo` | `geolingo.pablomarelli.dev` | App-level (OIDC) | `manifests/geolingo/` |
| Jellyfin | `jellyfin` | `jellyfin.<tailnet>.ts.net` | Tailscale (`tag:k8s-media`) + Jellyfin native | `manifests/jellyfin/` |

## Database

| Service | Namespace | URL | Notes |
|---|---|---|---|
| PostgreSQL 16 | `monitoring` | Internal only | Shared instance hosting `authentik` and `umami` databases |

### PostgreSQL databases

| Database | User | Consumer |
|---|---|---|
| `authentik` | `authentik` | Authentik server |
| `umami` | `umami` | Umami analytics |

The init script (`manifests/postgresql/configmap.yaml`) creates both databases, users, and grants on first boot.
