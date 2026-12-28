# Homepage (Private Homelab Dashboard)

Stateless, GitOps-managed homelab dashboard listing every public (Cloudflare Tunnel) and private (Tailscale) service running in the cluster, with Kubernetes cluster/node/pod metrics and live health checks.

## Exposure & Security

- Served exclusively at `https://homelab.pablomarelli.dev` via `traefik-private` (`loadBalancerClass: tailscale`, `tag:k8s-admin`).
- TLS certificate issued automatically by `cert-manager` (`ClusterIssuer: letsencrypt-prod`) using Cloudflare DNS-01.
- `manifests/homepage/network-policy.yaml` restricts pod ingress strictly to `traefik-private`, blocking traffic from the public `kube-system` Traefik / Cloudflare Tunnel.
- Runs non-root with `readOnlyRootFilesystem: true` and a strict read-only `ClusterRole` (`homepage-readonly`, no secrets access).

## Rollout Checklist

1. Ensure namespaces exist (Argo CD also has `CreateNamespace=true` on `cert-manager` and `traefik-private`):
   ```bash
   kubectl apply -f bootstrap/namespaces.yaml
   ```
2. Wait for Argo CD to sync `cert-manager`, `cert-manager-config`, `traefik-private`, and `homepage`, then verify:
   ```bash
   kubectl get clusterissuer
   kubectl get certificate -n monitoring homepage-tls
   kubectl get svc -n traefik-private traefik-private
   ```
3. Point `homelab.pablomarelli.dev` to the Tailscale IP (`EXTERNAL-IP` of `traefik-private`) in OpenTofu:
   - Set `tailscale_private_ingress_ip` in `infrastructure/tofu/variables.tf` (or pass `-var="tailscale_private_ingress_ip=100.x.y.z"`), then run:
     ```bash
     ./scripts/tofu plan
     ./scripts/tofu apply
     ```
4. Open `https://homelab.pablomarelli.dev` from a Tailscale-connected device allowed to reach `tag:k8s-admin`.

## Adding Optional API-Key Widgets Later

To enable live authenticated widgets (e.g., ArgoCD, Jellyfin, Home Assistant, Grafana, Authentik), sync their API keys into a `homepage-secrets` Secret via External Secrets Operator, mount them via `envFrom` in `manifests/homepage/deployment.yaml` using `HOMEPAGE_VAR_*` names, and reference `{{HOMEPAGE_VAR_...}}` in `manifests/homepage/configmap.yaml`.
