# Jellyfin deployment

Jellyfin runs as a single stateful replica on `homelab-desktop-01`, exposed privately over Tailscale (`https://jellyfin.pablomarelli.dev`) via `traefik-private` (`loadBalancerClass: tailscale`, `tag:k8s-admin`) and `cert-manager`. It is intentionally **not** exposed through Cloudflare Tunnel.

## Prerequisites

Complete these steps before syncing the `jellyfin` Argo CD Application:

1. Ensure `tailscale-operator`, `cert-manager`, and `traefik-private` Applications are synced and healthy (`kubectl get ingressclass traefik-private`).
2. Apply namespaces so `jellyfin` exists:
   ```bash
   kubectl apply -f bootstrap/namespaces.yaml
   ```
3. Create the local directories on `homelab-desktop-01` owned by UID/GID `1000`:
   ```bash
   sudo mkdir -p /srv/jellyfin/config /srv/jellyfin/cache /srv/jellyfin/media/movies /srv/jellyfin/media/tv
   sudo chown -R 1000:1000 /srv/jellyfin
   ```

`/srv/jellyfin/media` is mounted read-only (`/media`) inside the Jellyfin pod. You can back `/srv/jellyfin/media` with local files, a dedicated drive, or an SMB/NFS mount from another machine without changing Kubernetes manifests.

## Transferring media from another PC

```bash
rsync -avP "/path/to/Movie Name (2024).mkv" pablo@homelab-desktop-01:/srv/jellyfin/media/movies/
```

For clean metadata matching, organize files as:
- `/srv/jellyfin/media/movies/Movie Name (2024)/Movie Name (2024).mkv`
- `/srv/jellyfin/media/tv/Show Name (2024)/Season 01/Show Name - S01E01.mkv`

## Hardware transcoding (future)

Initial deployment uses Direct Play / CPU transcoding. To enable NVIDIA NVENC on `homelab-desktop-01` (`homelab/gpu=nvidia-1660ti`) later, install `nvidia-container-toolkit` + the Kubernetes NVIDIA device plugin on the worker node and request `nvidia.com/gpu: 1` in `deployment.yaml`.
