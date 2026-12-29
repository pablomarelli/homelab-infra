variable "cloudflare_api_token" {
  description = "Cloudflare API token with DNS and zone rulesets edit permissions"
  type        = string
  sensitive   = true
}

variable "domain" {
  description = "Root domain"
  type        = string
  default     = "pablomarelli.dev"
}

variable "tunnel_id" {
  description = "Cloudflare Tunnel ID"
  type        = string
  default     = "adcf61e7-1183-4ff4-9f77-b25fa8fed5fd"
}

variable "subdomains" {
  description = "Subdomains to route through the tunnel"
  type        = list(string)
  default     = ["argocd", "portfolio", "finance", "home", "auth", "status", "analytics", "analytics-collector", "grafana", "dozzle", "ntfy", "git", "share", "family", "data", "repbook", "arq", "geolingo"]
}

variable "private_subdomains" {
  description = "Tailscale-only subdomains routed to the private Traefik LoadBalancer (DNS-only A records, never proxied)"
  type        = list(string)
  default     = ["homelab", "headlamp", "jellyfin"]
}

variable "tailscale_private_ingress_ip" {
  description = "Tailscale CGNAT IPv4 (100.x.y.z) assigned to the traefik-private LoadBalancer Service. Leave empty until traefik-private is provisioned."
  type        = string
  default     = "100.119.229.17"
}
