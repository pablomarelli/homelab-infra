# Architecture Firm Manager (Celia Arcucci Arquitectura)

Deployment runbook for `https://arq.pablomarelli.dev` (native Authentik OIDC browser sessions + MCP OAuth 2.1 for ChatGPT + shared cluster PostgreSQL).

## Architecture

- **Namespace**: `architecture-firm-manager`
- **Backend**: `manifests/architecture-firm-manager-backend/` (Go 1.25 API + Streamable HTTP MCP server + native Authentik OIDC + MCP OAuth 2.1 DCR/PKCE)
- **Frontend**: `manifests/architecture-firm-manager-frontend/` (React + Vite + `@pablomarelli/forma-ui-library`, `nginxinc/nginx-unprivileged` on port `8080`)
- **Database**: `afm` database on shared cluster PostgreSQL (`postgresql.monitoring.svc.cluster.local:5432`), backed up twice daily by `manifests/pg-backup/cronjob.yaml`
- **Ingress**: Traefik `IngressRoute` (no forward auth — backend owns `/auth/*`, `/oauth/*`, `/.well-known/oauth-*`, `/mcp`, `/api/*`)
  - Backend priority `100`: `/api/`, `/auth/`, `/oauth/`, `/mcp`, `/.well-known/oauth-`, `/ready`, `/health`
  - Frontend priority `10`: `Host(\`arq.pablomarelli.dev\`)`

## One-Time Activation Checklist

### 1. Create the Authentik OIDC Provider & Application

In Authentik (`https://auth.pablomarelli.dev`):

1. **Applications → Providers → Create → OAuth2/OpenID Provider**:
   - **Name**: `Architecture Firm Manager`
   - **Client type**: `Confidential`
   - **Redirect URIs / Origins (Strict)**: `https://arq.pablomarelli.dev/auth/callback`
   - **Signing Key**: `authentik Self-signed Certificate`
   - **Scopes**: `openid`, `profile`
2. **Applications → Applications → Create**:
   - **Name**: `Celia Arcucci Arquitectura`
   - **Slug**: `architecture-firm-manager` (produces issuer `https://auth.pablomarelli.dev/application/o/architecture-firm-manager/`)
   - **Provider**: `Architecture Firm Manager`
   - **Policy / Group Bindings**: Restrict access to Pablo & Celia's Authentik group/users.

### 2. Create 2 Items in 1Password (`homelab-secrets` vault)

*(GHCR image pulls reuse the existing `Family Manager GHCR` item automatically.)*

1. **`Architecture Firm Manager DB`**
   - Field `password`: strong random password for the PostgreSQL `afm` role
2. **`Architecture Firm Manager OIDC`**
   - Field `client-id`: Client ID from Authentik provider
   - Field `client-secret`: Client Secret from Authentik provider

### 3. Provision the `afm` PostgreSQL Role & Database

Run against the cluster PostgreSQL pod in `monitoring` (substitute the password you saved in `Architecture Firm Manager DB/password`):

```bash
kubectl exec -it -n monitoring deploy/postgresql -- psql -U postgres -c "
CREATE ROLE afm LOGIN PASSWORD '<PASTE_DB_PASSWORD>';
CREATE DATABASE afm OWNER afm;
"
```

### 4. Configure GitHub Secrets & Publish Initial `0.1.1` Images

Add repository secrets `REPOS_TOKEN` and `INFRA_REPO_TOKEN` to both:
- `pablomarelli/architecture-firm-manager-backend`
- `pablomarelli/architecture-firm-manager-frontend`

*(Repository variables `APP_NAMESPACE=architecture-firm-manager` and `DEPLOY_ENABLED=false` are already set.)*

Trigger `Prod Deploy (ArgoCD)` manually on both repos with `bump-type: patch` and `publish-only: true` so `ghcr.io/pablomarelli/architecture-firm-manager-backend:0.1.1` and `ghcr.io/pablomarelli/architecture-firm-manager-frontend:0.1.1` are published.

### 5. Apply Cloudflare DNS for `arq.pablomarelli.dev`

`"arq"` is already added to `infrastructure/tofu/variables.tf`. Apply it:

```bash
./scripts/tofu apply
```

### 6. Enable ArgoCD Applications

Once the `0.1.1` images exist in GHCR and the 2 1Password items are created, add `apps/architecture-firm-manager.yaml` and push to `main`:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: architecture-firm-manager-backend
  namespace: argocd
  labels:
    notifications.argocd/channel: main
    notifications.argocd/profile: app
spec:
  project: default
  source:
    repoURL: https://github.com/pablomarelli/homelab-infra.git
    targetRevision: main
    path: manifests/architecture-firm-manager-backend
  destination:
    server: https://kubernetes.default.svc
    namespace: architecture-firm-manager
  syncPolicy:
    automated:
      prune: false
      selfHeal: true
    syncOptions: [CreateNamespace=false]
---
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: architecture-firm-manager-frontend
  namespace: argocd
  labels:
    notifications.argocd/channel: main
    notifications.argocd/profile: app
spec:
  project: default
  source:
    repoURL: https://github.com/pablomarelli/homelab-infra.git
    targetRevision: main
    path: manifests/architecture-firm-manager-frontend
  destination:
    server: https://kubernetes.default.svc
    namespace: architecture-firm-manager
  syncPolicy:
    automated:
      prune: false
      selfHeal: true
    syncOptions: [CreateNamespace=false]
```

After verifying `https://arq.pablomarelli.dev` signs in cleanly via Authentik and `GET /ready` returns `postgres: ready`, enable automated GitOps deploys:

```bash
gh variable set DEPLOY_ENABLED --body "true" -R pablomarelli/architecture-firm-manager-backend
gh variable set DEPLOY_ENABLED --body "true" -R pablomarelli/architecture-firm-manager-frontend
```

### 7. Connect ChatGPT MCP Connector

In ChatGPT → **Settings → Connectors / Apps → Add MCP Server**:
- **URL**: `https://arq.pablomarelli.dev/mcp`
- **Authentication**: **OAuth** (leave Client ID/Secret blank — dynamic client registration + PKCE S256 is handled automatically via `/.well-known/oauth-protected-resource` and `/.well-known/oauth-authorization-server`).
- Sign in via Authentik and click **Allow** on the **Celia Arcucci Arquitectura** consent screen.
