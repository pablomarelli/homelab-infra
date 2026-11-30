# Finance Manager deployment

The ArgoCD application is defined in `apps/finance-manager.yaml` and runs in
namespace `finance`. The source repository and container package are private.
This repository contains only deployment configuration and secret references.

## Host storage prerequisite

Create the local data directory on the battery-backed node
(`pablo-ideapad-l340-17irh-gaming`) before the pod starts:

```sh
sudo install -d -o 10001 -g 10001 -m 0700 /srv/finance-manager/data
```

The deployment uses one replica and `Recreate` updates because SQLite uses a
local disk. The PV has `Retain` policy and is excluded from ArgoCD pruning and
deletion.

## Authentik configuration

- Application slug: `finance-manager`.
- OAuth2/OIDC provider: confidential client, authorization code flow.
- Exact redirect URI: `https://finance.pablomarelli.dev/auth/callback`.
- Issuer mode: per-provider, giving
  `https://auth.pablomarelli.dev/application/o/finance-manager/`.
- Select an asymmetric signing key (such as RSA/RS256). Keep encryption disabled.
- Include `openid`, `profile`, and `email` scope mappings with a stable subject
  identifier.
- Restrict application access in Authentik policy bindings to the intended user(s)
  or group.

## Secret references

Create this item in the `homelab-secrets` 1Password vault:

| Item | Fields | Use |
| --- | --- | --- |
| `Finance Manager OIDC` | `client-id`, `client-secret` | Authentik confidential client |

Image pulls reuse the shared read-only `Family Manager GHCR/dockerconfigjson`
credential via the `finance-manager-ghcr` ExternalSecret.

## Optional post-deploy data seeding

Once the pod is running, seed Monotributo Category G bounds and daily USD/ARS
exchange rates:

```sh
kubectl -n finance exec deployment/finance-manager -- python /app/scripts/seed_monotributo_categories.py
kubectl -n finance exec deployment/finance-manager -- python /app/scripts/sync_exchange_rates.py
```

## Release pipeline

Set `DEPLOY_ENABLED=true` and configure `INFRA_REPO_TOKEN` in the
`pablomarelli/finance-manager` repository once the initial deployment is
verified so subsequent merges to `main` update
`manifests/finance-manager/deployment.yaml` automatically.
