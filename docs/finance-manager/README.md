# Finance Manager deployment

The ArgoCD application is defined in `apps/finance-manager.yaml` and runs in
namespace `finance`. The source repository and container package are private.
This repository contains only deployment configuration and secret references.

## Database (shared PostgreSQL)

Finance Manager uses the cluster's shared PostgreSQL service at
`postgresql.monitoring.svc.cluster.local:5432` (database `finance`, user
`finance`). It is automatically included in the `pg-backup` CronJob (14 retained
dumps).

After creating the `Finance Manager DB` item in 1Password and verifying that
`secret/finance-manager-db` has synced into the `finance` namespace, provision
the database and role once using the synced secret (no password printed or typed):

```sh
DB_PASS=$(kubectl -n finance get secret finance-manager-db -o jsonpath='{.data.password}' | base64 -d)
kubectl -n monitoring exec -i deployment/postgresql -- env FINANCE_PW="$DB_PASS" sh -c '
  psql -v ON_ERROR_STOP=1 -U postgres -v pw="$FINANCE_PW" <<-"EOSQL"
    DO $$
    BEGIN
      IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = '\''finance'\'') THEN
        CREATE USER finance;
      END IF;
    END $$;
    ALTER USER finance WITH PASSWORD :'\''pw'\'';
EOSQL
  psql -U postgres -tc "SELECT 1 FROM pg_database WHERE datname = '\''finance'\''" | grep -q 1 || \
    psql -v ON_ERROR_STOP=1 -U postgres -c "CREATE DATABASE finance OWNER finance;"
  psql -v ON_ERROR_STOP=1 -U postgres -d finance -c "GRANT ALL ON SCHEMA public TO finance;"
'
unset DB_PASS
```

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

Create these items in the `homelab-secrets` 1Password vault:

| Item | Fields | Use |
| --- | --- | --- |
| `Finance Manager OIDC` | `client-id`, `client-secret` | Authentik confidential client |
| `Finance Manager DB` | `password` | PostgreSQL password for user `finance` |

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
