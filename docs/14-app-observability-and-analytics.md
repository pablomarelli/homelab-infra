# Per-Application Observability & Analytics

Standard checklist for instrumenting any first-party homelab application with **Prometheus metrics**, **Loki logs**, **Grafana dashboards**, **Umami web analytics**, and **Uptime Kuma** checks.

For initial cluster deployment (namespace, manifests, ArgoCD, DNS, IngressRoute), start with [04 — Adding a Service](04-adding-a-service.md). For the underlying observability stack architecture, see [07 — Monitoring & Alerting](07-monitoring.md).

---

## 1. Prometheus Metrics (Backend)

Prometheus (`kube-prometheus-stack`) discovers `ServiceMonitor` and `PrometheusRule` resources across **all namespaces** as long as they carry the label `release: kube-prometheus-stack`.

### Convention: Dedicated internal metrics port (`9091`)

Serve `/metrics` on a separate internal port (recommended: **`9091`**) instead of the public HTTP port (`8000` / `8080`). That way:
- Traefik `IngressRoute` never exposes `/metrics` to the public internet.
- `NetworkPolicy` restricts port `9091` strictly to Prometheus pods in the `monitoring` namespace.

### Standard HTTP metric names

Using uniform metric names makes every app appear automatically in the shared **Application HTTP Metrics** Grafana dashboard (`manifests/grafana-dashboards/configmap-application-metrics.yaml`):

| Metric | Type | Labels | Purpose |
|---|---|---|---|
| `http_requests_total` | Counter | `app`, `method`, `route`, `status` | Request throughput and 4xx/5xx error rate |
| `http_request_duration_seconds` | Histogram | `app`, `method`, `route` | Latency percentiles (`p50`, `p95`, `p99`) |
| `http_requests_in_progress` | Gauge | `app`, `method` | Current in-flight concurrency |

> **Cardinality rule:** Always set `route` to the matched route template (e.g. `/api/progress/sync`, `spa`), never raw user IDs or arbitrary URLs.

Add app-specific domain counters prefixed with `<app>_` (for example `geolingo_sync_requests_total{outcome}`, `geolingo_auth_logins_total{outcome}`).

### Reference implementation (Python / FastAPI)

See `pablomarelli/geolingo` (`backend/metrics.py` + `backend/api.py`):
1. Add `prometheus-client` to `pyproject.toml`.
2. Mount a lightweight middleware recording `http_requests_total`, `http_request_duration_seconds`, and `http_requests_in_progress`.
3. In FastAPI `lifespan`, call `prometheus_client.start_http_server(metrics_port, addr="0.0.0.0")` when `METRICS_PORT > 0` (leave `0` in unit tests) and shut it down on exit.

### Reference implementation (Go)

Use `github.com/prometheus/client_golang/prometheus/promhttp` on a dedicated `http.Server{Addr: ":9091", Handler: mux}` with `mux.Handle("/metrics", promhttp.Handler())`.

### Kubernetes manifests (`manifests/<app>/`)

1. **Deployment (`deployment.yaml`)**: expose the `metrics` port and set the env var:
   ```yaml
   ports:
     - name: http
       containerPort: 8000
     - name: metrics
       containerPort: 9091
   env:
     - name: MYAPP_METRICS_PORT
       value: "9091"
   ```
2. **Service (`service.yaml`)**: add the named `metrics` port:
   ```yaml
   ports:
     - name: http
       port: 8000
       targetPort: http
     - name: metrics
       port: 9091
       targetPort: metrics
   ```
3. **NetworkPolicy (`network-policy.yaml`)**: allow Prometheus from `monitoring` on port `9091`:
   ```yaml
   ingress:
     - from:
         - namespaceSelector:
             matchLabels:
               kubernetes.io/metadata.name: kube-system
           podSelector:
             matchLabels:
               app.kubernetes.io/name: traefik
       ports:
         - protocol: TCP
           port: 8000
     - from:
         - namespaceSelector:
             matchLabels:
               kubernetes.io/metadata.name: monitoring
           podSelector:
             matchLabels:
               app.kubernetes.io/name: prometheus
       ports:
         - protocol: TCP
           port: 9091
   ```
4. **ServiceMonitor (`servicemonitor.yaml`)**:
   ```yaml
   apiVersion: monitoring.coreos.com/v1
   kind: ServiceMonitor
   metadata:
     name: my-app
     namespace: my-app
     labels:
       release: kube-prometheus-stack
   spec:
     selector:
       matchLabels:
         app.kubernetes.io/name: my-app
     endpoints:
       - port: metrics
         path: /metrics
         interval: 30s
   ```
5. **Alerts (`prometheus-rule.yaml`)** — optional baseline alerts routed to Discord via Alertmanager:
   ```yaml
   apiVersion: monitoring.coreos.com/v1
   kind: PrometheusRule
   metadata:
     name: my-app-alerts
     namespace: my-app
     labels:
       release: kube-prometheus-stack
   spec:
     groups:
       - name: my-app.rules
         rules:
           - alert: MyAppTargetDown
             expr: up{namespace="my-app", job="my-app"} == 0
             for: 5m
             labels:
               severity: critical
             annotations:
               summary: "my-app metrics target is down"
           - alert: MyAppHighErrorRate
             expr: |
               sum(rate(http_requests_total{app="my-app",status=~"5.."}[5m]))
               / clamp_min(sum(rate(http_requests_total{app="my-app"}[5m])), 1) > 0.05
               and sum(rate(http_requests_total{app="my-app"}[5m])) > 0.05
             for: 5m
             labels:
               severity: warning
             annotations:
               summary: "my-app 5xx error rate above 5% for 5 minutes"
   ```

### Live verification

Confirm Prometheus discovered and scraped the target (uses the Kubernetes API service proxy since Prometheus runs distroless):
```bash
kubectl get --raw '/api/v1/namespaces/monitoring/services/kube-prometheus-stack-prometheus:9090/proxy/api/v1/query?query=up%7Bnamespace%3D%22my-app%22%7D'
```
Expect `"value":[...,"1"]`. Also confirm `https://<app>.pablomarelli.dev/metrics` does **not** return raw Prometheus metrics.

---

## 2. Logs & Grafana Dashboards

### Logs (automatic)

Grafana Alloy automatically collects `stdout`/`stderr` from every pod in every namespace and ships them to Loki with labels `namespace`, `pod`, `container`, and `node`.

- Write concise single-line logs (plain or structured JSON with a `level` field). Never log secrets, cookies, or tokens.
- The **Application Logs** dashboard (`manifests/grafana-dashboards/configmap-application-logs.yaml`) dynamically discovers all application namespaces from Loki — no manual edit is required when adding a new app.

### Dashboards

- **Shared HTTP dashboard**: Any app exposing `http_requests_total` and `http_request_duration_seconds` automatically appears in **Application HTTP Metrics** (`manifests/grafana-dashboards/configmap-application-metrics.yaml`).
- **Custom app dashboard**: To add an app-specific dashboard (e.g. business KPIs), create a `ConfigMap` in `manifests/grafana-dashboards/` with label `grafana_dashboard: "1"` and annotation `grafana_folder: "Applications"`.

---

## 3. Web Analytics (Umami)

Umami runs in `monitoring` with two endpoints:
- **Admin UI**: `https://analytics.pablomarelli.dev` (protected by Authentik / Umami login)
- **Public collector**: `https://analytics-collector.pablomarelli.dev/script.js` (public, no auth)

### Step 1: Register the website in Umami

In `https://analytics.pablomarelli.dev` → **Settings → Websites → Add website**:
- **Name**: Display name (e.g. `GeoLingo`)
- **Domain**: Production hostname (e.g. `geolingo.pablomarelli.dev`)
- Copy the generated **Website ID** UUID.

*(Website IDs are public client identifiers — safe to store in deployment manifests or HTML, not secrets.)*

### Step 2: Inject the tracker script (production-only)

Prefer **runtime injection** (for backend-served SPAs like GeoLingo) or an environment-driven Vite variable so `localhost` never pollutes production analytics:

```html
<script
  defer
  src="https://analytics-collector.pablomarelli.dev/script.js"
  data-website-id="<WEBSITE_UUID>"
  data-domains="<app>.pablomarelli.dev"
></script>
```

For FastAPI/Go apps serving `frontend/dist/index.html`, pass `UMAMI_WEBSITE_ID` and `UMAMI_SCRIPT_URL` in `manifests/<app>/deployment.yaml` and inject the `<script>` tag into `<head>` only when `UMAMI_WEBSITE_ID` is non-empty.

### Step 3: Track privacy-safe custom events

Wrap `window.umami?.track(...)` in a safe no-op helper (`frontend/src/engine/analytics.ts`) so offline PWA usage or content blockers never throw:

```ts
export function trackEvent(
  eventName: string,
  data?: Record<string, string | number | boolean>,
): void {
  try {
    window.umami?.track?.(eventName, data)
  } catch {
    // Ignore analytics errors
  }
}
```

> **Privacy rule:** Never send emails, user IDs, names, or free-text inputs in Umami event payloads. Stick to coarse product signals (`lesson_complete`, `language_switch`, `quiz_mode`, `accuracy`, etc.).

### Live verification

```bash
curl -fsS https://<app>.pablomarelli.dev/ | grep -i 'data-website-id'
```
Then visit the site once and confirm the pageview appears in `https://analytics.pablomarelli.dev`.

---

## 4. Uptime Monitoring (Uptime Kuma)

Uptime Kuma (`https://status.pablomarelli.dev`) is currently managed via UI rather than declarative manifests:
1. Add an HTTP(S) monitor targeting `https://<app>.pablomarelli.dev/api/health` (or `/` for static apps).
2. Set interval to `60s`, expected status `200`, and attach the Discord notification channel.

---

## Summary Checklist (per app)

- [ ] Backend exposes `/metrics` on internal port `9091` with `http_requests_total`, `http_request_duration_seconds`, and `http_requests_in_progress`
- [ ] `Service` exposes named port `metrics` (`9091`); `IngressRoute` routes only `http` (`8000`)
- [ ] `NetworkPolicy` allows Prometheus (`monitoring` / `app.kubernetes.io/name: prometheus`) on TCP `9091`
- [ ] `ServiceMonitor` (and optional `PrometheusRule`) added with label `release: kube-prometheus-stack`
- [ ] Verified `up{namespace="<app>"} == 1` in Prometheus and verified `/metrics` is not exposed publicly
- [ ] Verified logs appear in Grafana **Application Logs** and HTTP panels appear in **Application HTTP Metrics**
- [ ] Website registered in Umami (`analytics.pablomarelli.dev`) and script configured with `data-domains` (production only)
- [ ] Privacy-safe custom events wired via `trackEvent(...)` where helpful
- [ ] Uptime Kuma monitor created for `/api/health`
