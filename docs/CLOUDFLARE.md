# ☁️ Cloudflare

Everything on the Cloudflare side of the cluster: what was set up by hand in the dashboard (enough to rebuild it),
the zone's edge settings, and how the tunnel runs. The tunnel's ingress rules are in git
(`infrastructure/configs/cloudflared/configmap.yaml`), and so are the [security rules](#-rules), in HomeLab. Publishing a service is
[ADDING_A_SERVICE.md](ADDING_A_SERVICE.md) §6.

**Quick links:** [📋 Setup](#-cloudflare-setup-manual) · [🔒 Edge settings](#-cloudflare-edge-settings) · [🧱 Rules](#-rules) ·
[🚇 Tunnel](#-tunnel)

---

## 📋 Cloudflare setup (manual)

Everything on the Cloudflare side that isn't in git, enough to rebuild it from scratch. Zone: `green-tech-hub.com`.
Update this table whenever the dashboard changes.

| What | Where in the dashboard | Value | Used by |
|---|---|---|---|
| API token | My Profile → API Tokens | Custom token: Zone · DNS · Edit and Zone · Zone · Read, zone `green-tech-hub.com` only, expiring after a year. Rotate: [SECRETS.md](SECRETS.md) | cert-manager DNS-01 |
| Rules token | My Profile → API Tokens | Custom token: Zone · WAF · Edit and Zone · Zone · Read, zone `green-tech-hub.com` only, expiring after a year. Make or replace: [HomeLab's SECRETS_ROTATION.md](https://github.com/GreenMachine582/HomeLab/blob/main/docs/SECRETS_ROTATION.md#️-cloudflare-rules-token) | HomeLab's `cloudflare_admin.yml` |
| LAN wildcard record | green-tech-hub.com → DNS → Records | Type `A`, name `*.home`, IPv4 `192.168.50.240` (the Gateway, `infrastructure/configs/gateway/gateway.yaml`), **DNS only** (grey cloud), TTL Auto | Every `*.home.green-tech-hub.com` service |
| Apex record | DNS → Records | Type `A`, name `@`, IPv4 `192.0.2.1`, **proxied**. A reserved placeholder address: the [redirect rule](#️-main-domain-redirect) answers before anything is sent to it | The main domain, until it has a website |
| `homelab2` tunnel | Zero Trust → Networks → Tunnels | Locally managed (the dashboard shows it but its ingress rules live in `infrastructure/configs/cloudflared/configmap.yaml`). ID `56f1dce6-ed43-45d4-b76c-04793063ffc4`. Created in WSL with `cloudflared tunnel login` (writes `~/.cloudflared/cert.pem`, pick `green-tech-hub.com`) then `scripts/cloudflare-tunnel.sh create homelab2`. Credentials: [SECRETS.md](SECRETS.md) | cloudflared |
| Public `auth` record | DNS → Records | `CNAME` `auth` → `56f1dce6-ed43-45d4-b76c-04793063ffc4.cfargotunnel.com`, **proxied**. Created with `cloudflared tunnel route dns homelab2 auth.green-tech-hub.com` | Public Authentik, user paths only |
| Public `whoami` record | DNS → Records | The canary for the tunnel → Gateway path: M5.5 PR 3's test, kept (29 Oct 2026), and behind Authentik since Dec 2026. `CNAME` `whoami` → `56f1dce6-ed43-45d4-b76c-04793063ffc4.cfargotunnel.com`, proxied, from `cloudflared tunnel route dns homelab2 whoami.green-tech-hub.com` | Public whoami, `whoami-users` only |

Notes:
- The A record must stay **DNS only**. Proxied, Cloudflare would answer with its own IPs and couldn't reach a
  private address anyway.
- If the Gateway IP changes (`gateway.yaml` `spec.addresses`), change the record too.
- Certificate renewals are unaffected: DNS-01 writes TXT records at `_acme-challenge.home`, which the wildcard A
  doesn't shadow.
- Check it: `nslookup whoami.home.green-tech-hub.com 1.1.1.1` and the same against the local resolver should
  both give `192.168.50.240`. If only the local resolver returns nothing, it's dropping private-IP answers
  (DNS-rebind protection). The home ASUS router doesn't (checked 21 Oct 2026).

---

## 🔒 Cloudflare edge settings

The zone-wide settings every public host relies on (M5.5, decision 43). Check them before each new public host, and
tick them here with the date once they're set.

| Done | Setting | Where in the dashboard | Value |
|---|---|---|---|
| ☑ 31 Dec 2026 | Encryption mode | SSL/TLS → Overview | **Full (strict)** |
| ☑ 31 Dec 2026 | Minimum TLS version | SSL/TLS → Edge Certificates | **TLS 1.2** |
| ☑ 31 Dec 2026 | Always Use HTTPS | SSL/TLS → Edge Certificates | **On** |
| ☑ 31 Dec 2026 | HSTS | Not in the dashboard: each public HTTPRoute sends the header (`httproute-public.yaml`) | `max-age=15552000` (6 months), without `includeSubDomains`. The dashboard switch stays **off**: it would cover the whole zone |
| ☑ 31 Dec 2026 | Bot Fight Mode | Security → Settings, filter by Bot traffic | **On** |
| ☑ 31 Dec 2026 | DNS records | DNS → Records | One explicit proxied CNAME per public host. **No wildcard** pointing at the tunnel |

> [!NOTE]
> Full (strict) is zone-wide, and it sets how Cloudflare connects to an origin. Tunnelled hosts reach theirs through
> cloudflared, which does its own TLS (`originServerName`), so they aren't affected.

**Check them** (from anywhere):

```bash
curl -s -o /dev/null -w '%{http_code} %{redirect_url}\n' http://auth.green-tech-hub.com/        # 301, to https://
curl -s -o /dev/null -w '%{http_code}\n' --tlsv1.1 --tls-max 1.1 https://auth.green-tech-hub.com/   # 000: refused
```

### ↪️ Main domain redirect

`green-tech-hub.com` has no website yet, so a redirect rule sends it to the Authentik login (since 31 Dec 2026).

| Setting | Value |
|---|---|
| Where | **Rules** → **Overview** → **Create rule** → **Redirect Rule** |
| Expression | `(http.host eq "green-tech-hub.com")` |
| Target | Static, `https://auth.green-tech-hub.com/` |
| Status | **302**. Browsers remember a 301, and would skip the website once it exists |
| Preserve query string | Off |

**When the website is ready:** delete the rule and point the apex record at the site.

## 🧱 Rules

The security rules (M5.5 PR 4b) are in HomeLab's [`cloudflare/rules.yml`](https://github.com/GreenMachine582/HomeLab/blob/main/cloudflare/rules.yml), and its
`cloudflare_admin.yml` applies them. This table says what each one does. Free plan: up to 5 custom rules, and one rate
limiting rule with a 10 s period.

> [!WARNING]
> Edit the rules only in git, never in the dashboard. Applying replaces each list whole, so it deletes any rule that isn't
> in git.

| Rule | Type | Expression | Action |
|---|---|---|---|
| Block the Authentik admin UI | Custom rule | `(http.host eq "auth.green-tech-hub.com" and starts_with(http.request.uri.path, "/if/admin"))` | Block |
| Block API tokens on the public Authentik | Custom rule | `(http.host eq "auth.green-tech-hub.com" and starts_with(http.request.uri.path, "/api/v3/") and len(http.request.headers["authorization"]) > 0)` | Block |
| Rate-limit Authentik logins | Rate limiting rule | `(http.host eq "auth.green-tech-hub.com" and starts_with(http.request.uri.path, "/api/v3/flows/executor/"))`, counted per IP, 10 requests per 10 s | Block for 10 s |

**Adding or changing a rule:**
1. Change `cloudflare/rules.yml` in a HomeLab PR, and the table above to match.
2. Once it's merged, in WSL, check that the difference is only what you changed, then apply it:
   ```bash
   cd ~/homelab && git pull
   ansible-playbook playbooks/cloudflare_admin.yml                  # diff, changes nothing
   ansible-playbook playbooks/cloudflare_admin.yml -e confirm=true  # apply
   ```
3. Run the checks below.

Run it without `confirm` at any time to see whether someone changed a rule in the dashboard.

**Check them** (from anywhere):

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://auth.green-tech-hub.com/if/admin/
curl -s -o /dev/null -w '%{http_code}\n' -H 'Authorization: Bearer x' https://auth.green-tech-hub.com/api/v3/core/users/me/
```

- Both print `403`. Without the rules, the first gives 404 from the Gateway and the second Authentik's JSON error.
- To see that the second 403 is Cloudflare's, drop `-o /dev/null -w ...`: the block page is HTML, not JSON.
- The browser UI and the flows use cookies, never that header, so sign-in isn't affected. Tokens work on `auth.home`
  only ([AUTHENTIK.md › Admin access](AUTHENTIK.md#️-admin-access)).

**Publishing or removing a service:** see [ADDING_A_SERVICE.md](ADDING_A_SERVICE.md) §6 and §8. Add every record
created there to the [Setup](#-cloudflare-setup-manual) table.

---

## 🚇 Tunnel

- **Placement:** cloudflared must run on an Envoy node to reach the Gateway, so its one replica sits on rpi-03
  (`homelab/l7-proxy: supported`). If rpi-03 is down, public access is down. Go back to 2 replicas when another
  Envoy node can take one.
- **Protocol:** the site network drops outbound UDP 7844, so QUIC fails. The tunnel is pinned to `protocol: http2`
  over TCP 7844, which cloudflared's own pre-check also recommends. If the site firewall ever allows UDP 7844, the
  pin can go.
- **Config changes:** bump `homelab/config-rev` in `deployment.yaml` with every ConfigMap change; kustomize doesn't
  hash it, so the pod wouldn't restart otherwise.
- **Cutting it off:** [INCIDENT.md › Kill switch](INCIDENT.md#️-kill-switch).
