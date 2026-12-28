# Private Traefik Ingress (Tailscale-only)

Runs a dedicated Traefik instance in the `traefik-private` namespace exposed strictly on the tailnet via `loadBalancerClass: tailscale` (`tag:k8s-admin`), completely isolated from the public k3s Traefik in `kube-system` that receives Cloudflare Tunnel (`*.pablomarelli.dev`) traffic.

## How it works

1. The Tailscale Kubernetes Operator provisions a private `LoadBalancer` proxy (`traefik-private.<tailnet>.ts.net`) tagged with `tag:k8s-admin`.
2. `cert-manager` (`ClusterIssuer: letsencrypt-prod`) issues Let's Encrypt TLS certificates via Cloudflare DNS-01 for any `Ingress` using `ingressClassName: traefik-private`.
3. OpenTofu (`infrastructure/tofu/dns.tf`) creates DNS-only (`proxied = false`) `A` records pointing private `*.pablomarelli.dev` hostnames directly to the Tailscale CGNAT IP (`100.x.y.z`) assigned to this Service.

## First-time DNS setup

After Argo CD syncs `cert-manager`, `cert-manager-config`, and `traefik-private`:

```bash
kubectl get svc -n traefik-private traefik-private
```

Copy the `EXTERNAL-IP` (`100.x.y.z`), set `tailscale_private_ingress_ip` in `infrastructure/tofu/variables.tf` (or pass `-var="tailscale_private_ingress_ip=100.x.y.z"`), and apply OpenTofu:

```bash
./scripts/tofu plan
./scripts/tofu apply
```

## Adding future private `*.pablomarelli.dev` services

1. Create a standard Kubernetes `Ingress` with `ingressClassName: traefik-private` and annotation `cert-manager.io/cluster-issuer: letsencrypt-prod`.
2. Add the subdomain to `private_subdomains` in `infrastructure/tofu/variables.tf` and run `./scripts/tofu apply`.
