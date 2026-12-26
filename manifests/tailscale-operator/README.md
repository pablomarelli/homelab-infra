# Tailscale Kubernetes Operator

Exposes private cluster services directly on the tailnet with automatic MagicDNS and Let's Encrypt HTTPS certificates (`*.ts.net`), and supports private `LoadBalancer` services (`loadBalancerClass: tailscale`) without exposing ports to the public internet.

## Prerequisites

Complete these one-time steps before syncing the `tailscale-operator` Argo CD Application:

1. **Apply namespaces** so `tailscale` exists:
   ```bash
   kubectl apply -f bootstrap/namespaces.yaml
   ```
2. **Enable MagicDNS and HTTPS Certificates** in the Tailscale Admin Console under **DNS**.
3. **Define tag owners** in the Tailscale Admin Console under **Access Controls** (policy file):
   ```json
   "tagOwners": {
     "tag:k8s-operator": [],
     "tag:k8s":          ["tag:k8s-operator"],
     "tag:k8s-admin":    ["tag:k8s-operator"],
     "tag:k8s-media":    ["tag:k8s-operator"]
   }
   ```
   Use ACLs/Grants to restrict `tag:k8s-admin` (Headlamp, future admin UIs) to your personal devices only, while allowing household media devices to reach `tag:k8s-media` (Jellyfin).
4. **Create an OAuth client** in the Tailscale Admin Console under **Settings → Trust credentials → Credential → OAuth**:
   - **Devices Core**: Write
   - **Auth Keys**: Write
   - **Services**: Write
   - **Tags**: `tag:k8s-operator`
5. **Store credentials in 1Password** inside the `homelab-secrets` vault as an item titled `tailscale-operator` with fields:
   - `client_id`
   - `client_secret`

External Secrets Operator syncs those fields into the `operator-oauth` Secret in the `tailscale` namespace (`manifests/tailscale-operator/manifests/oauth.external.yaml`).

## Validation

```bash
kubectl get externalsecret,secret -n tailscale
kubectl get pods -n tailscale
kubectl get ingressclass tailscale
```
