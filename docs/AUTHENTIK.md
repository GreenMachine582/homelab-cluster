# 🔑 Authentik

Authentik (`https://auth.home.green-tech-hub.com`) is the cluster's single sign-on. Its config is code:
**blueprints** in `apps/base/authentik/blueprints/`. Users and their group memberships are the exception and stay
in the UI, because the repo is public.

**Quick links:** [📦 Blueprints](#-blueprints) · [🔄 How changes apply](#-how-changes-apply) ·
[🚪 Access](#-access) · [🔗 Social login](#-social-login) · [✉️ Inviting someone](#️-inviting-someone) · [➕ Adding an application](#-adding-an-application) · [🚨 Alerts](#-alerts) ·
[🌍 Public access](#-public-access) · [🛡️ Admin access](#️-admin-access) · [📣 Advisories](#-security-advisories) ·
[🩺 Troubleshooting](#-troubleshooting)

---

## 📦 Blueprints

There's one file per concern. A file may start with a `metaapplyblueprint` for a **Default** blueprint it changes,
one level deep. It never meta-applies another `homelab -` blueprint. Objects it only uses (a stage, a flow, a
group) it finds with `!Find`.

> [!IMPORTANT]
> A `metaapplyblueprint` **runs the whole nested blueprint inline**, twice: once in the parent's validate pass and
> again in its apply pass, and the nested blueprint's own meta-applies do the same. A chain of `homelab -`
> blueprints multiplies that. Until Nov 2026, `hardening.yaml` and `enrollment.yaml` chained through
> `brand.yaml` to *Default - Authentication flow*. Every run took over the worker's 10-minute limit, and two
> runs locked the same rows. Neither ever applied ([Troubleshooting](#-troubleshooting)).
>
> It also **resets whatever that default sets**. *Default - Authentication flow* sets the login title to "Welcome
> to authentik!", so only `brand.yaml` meta-applies it, then sets the title. Other files change the default
> login flow's stages by name.

**On a fresh install,** a file whose `!Find` target doesn't exist yet fails, and Authentik retries it. To speed this
up, apply them in Admin → Customization → Blueprints in this order: `brand`, `mfa`, `admins`, then the rest.

| File | Sets |
|---|---|
| `mfa.yaml` | Default login flow: users without an MFA device must enroll one (TOTP or WebAuthn) |
| `brand.yaml` | The branding, from the variables in its `context:` ([Changing the brand](#-changing-the-brand)): the default brand's title, logo and favicon, and the login page's title. The public brand for `auth.green-tech-hub.com`, with the same look and no admin or edit buttons ([Public access](#-public-access)). Also the embedded outpost's `authentik_host` = `https://auth.green-tech-hub.com` (the public name, [Public access](#-public-access)) |
| `admins.yaml` | Group `homelab-admins`: Authentik superusers, with access to every application |
| `grafana.yaml` | OAuth2 provider + application `grafana` (client secret from `authentik-grafana-oidc`), group `grafana-users`, and its access bindings |
| `hardening.yaml` | No username enumeration (`pretend_user_exists`), no "remember me", 12-hour sessions, the `homelab-reputation` block on the login flow, and security events to Discord ([Alerts](#-alerts)). Refuses admins on the public host, and says where to sign in ([Admin access](#️-admin-access)) |
| `enrollment.yaml` | The invite-only sign-up flow `homelab-invitation-enrollment`: invitation → username, name, email → password (12+ characters, Have I Been Pwned) → user in the invite's group → MFA setup → login ([Inviting someone](#️-inviting-someone)) |
| `sources.yaml` | GitHub, Google and Discord login sources (link-only, credentials from `authentik-social-sources`), the `homelab-source-authentication` flow (MFA, then login), and the buttons on the login page |
| `admin-access.yaml` | The public [admin access page](#️-admin-access), flow `admin-access`: a reminder to connect Tailscale, then a redirect to the admin interface on `auth.home`. It signs nobody in |
| `whoami.yaml` | Proxy provider + application `whoami` for `https://whoami.green-tech-hub.com`, group `whoami-users`, and its access binding. Application `whoami-home`, the admins' link to `whoami.home`. Also the embedded outpost's list of **every** proxied app ([An app with no login of its own](#-an-app-with-no-login-of-its-own)) |
| `playground.yaml` | Group `playground-users`. The provider, application and bindings come with M5.5 PR 6 |

- **Change them in git, not the UI.** UI edits to objects a blueprint defines are reverted on the next apply.
- **Syntax:** the [blueprint docs](https://docs.goauthentik.io/customize/blueprints/).
  - `!Find` looks up an existing object.
  - `!KeyOf` refers to an entry's `id` in the same file.
  - **A policy binding's `target`** is the object's policy binding model id. `!KeyOf` converts to it, but `!Find` on
    a flow returns the flow's own pk, so the binding is never matched and every re-apply fails on a duplicate. To
    bind to a flow from another file, find the binding model:
    `!Find [authentik_policies.policybindingmodel, [flow__slug, <slug>]]`.
  - `!Env` reads the worker's environment, which is how secrets reach a blueprint.
  - `!Context` reads a variable from the file's `context:` block, and `!Format` builds a string from values
    (`%s` placeholders).

### 🎨 Changing the brand

Edit the `context:` block at the top of `brand.yaml`, and nothing else:

| Variable | Used for |
|---|---|
| `brand_name` | The brand title (browser tab) and the login page's "Welcome to …!" |
| `ui_commit` | The `greentechhub-ui` commit the images come from. Bump it to pick up a new logo |
| `logo_path`, `favicon_path` | The image paths inside that repo |

The variables live in the blueprint file, not in the worker's environment, so a change restarts the worker by itself.
Authentik re-applies a blueprint when its file or one of its `!Env` values changes, but a changed Secret doesn't restart
the worker. After the merge the worker restarts and applies it. Check the login page in both light and dark mode.

If the login page says "Welcome to authentik!" again, something re-applied the default login flow after
`brand.yaml`, for example an Authentik upgrade that changed that default. Re-apply the brand: Admin →
Customization → Blueprints → `homelab - Brand and outpost host` → Apply.

## 🔄 How changes apply

No Ansible play or manual step is needed. The path is git → Flux → ConfigMap → worker:
1. kustomize builds two ConfigMaps from the same files (`apps/base/authentik/kustomization.yaml`):
   - `authentik-blueprints`, which the chart mounts on the worker at `/blueprints/mounted/cm-authentik-blueprints/`.
   - `authentik-blueprints-hash`, which isn't mounted and exists only for its content-hashed name.
2. `kustomizeconfig.yaml` writes that hashed name into the worker's pod annotation `homelab-blueprints`. Any
   blueprint edit changes it, so Helm rolls the worker. The old worker stops before the new one starts
   (`maxSurge: 0` in `helmrelease.yaml`), because any running worker can take a queued task, and the old one may
   not have the new files. Background tasks wait a minute or two; sign-in runs on the server and isn't affected.
3. At start, the worker's discovery task registers every file and applies those whose content changed. Discovery also
   runs every hour, as a backstop.

> [!NOTE]
> `authentik-blueprints` keeps a fixed name on purpose. Authentik records each blueprint by its file path and
> its `metadata.name`, and the name must be unique. A hashed mount path would look like a new file with a name
> that's already taken, and discovery would fail.

**Check they applied:** go to Admin interface → Customization → Blueprints. Each `homelab - …` entry should show
**successful**, with a recent *last applied*.

## 🚪 Access

An application with **no** policy bindings is open to every Authentik user. So every application here gets
bindings:

| Group | Who | Bound to |
|---|---|---|
| `homelab-admins` | You, and anyone who administers the homelab. Authentik superusers | Every application, order 0, except public proxied apps: they get a [private link](#-an-app-with-no-login-of-its-own) instead |
| `<slug>-users` (e.g. `grafana-users`) | Anyone who may use that one application | That application, order 10 |

- The policy engine mode is `any`, so being in either group is enough. Everyone else gets *access denied* from
  Authentik before the app sees them.
- **Membership is managed in the UI:** Admin interface → Directory → Groups → the group → Users → Add existing user.
  Blueprints never set `users`, so they leave memberships alone.
- **Roles inside an app**, such as Grafana Viewer, Editor or Admin, come from the `groups` claim in the ID token
  (the `profile` scope). The app maps them in its own config. For example, Grafana's `role_attribute_path`
  (`apps/base/monitoring/helmrelease.yaml`) maps `homelab-admins` to Admin and everyone else to Viewer.

## 🔗 Social login

The login page has GitHub, Google and Discord buttons (`sources.yaml`). They're **link-only**:
- No source has an enrollment flow, and users match by the provider's account ID, never by email. A social account
  that isn't linked to an Authentik user is refused, and no user is created.
- A social login still asks for the user's Authentik MFA device. Its flow, `homelab-source-authentication`, runs the
  default MFA stage before logging in.
- `akadmin` keeps password + MFA as the break-glass login. Don't link it.

**Linking an account:** sign in with your password, open your user settings (the gear icon) → Connected services,
and connect each provider. From then on that button signs you in.

**Unlinking:** the same page, or Admin interface → Directory → Users → the user → Connected services.

<details>
<summary>🛠️ <b>Creating the provider apps</b></summary>

Every provider gets the callback `https://auth.green-tech-hub.com/source/oauth/callback/<slug>/` (public, since M5.5
PR 4b), where the slug is `github`, `google` or `discord`. Google and Discord also keep the `auth.home` callback, so the
buttons work on both names. A GitHub OAuth app has only one callback host, so GitHub login works on the public name
only.

| Provider | Where | Notes |
|---|---|---|
| GitHub | Settings → Developer settings → OAuth Apps → New OAuth app | Homepage `https://auth.home.green-tech-hub.com`; generate a client secret |
| Google | Cloud Console → a new project → Google Auth Platform | Audience *External*, then **publish** the app (Testing limits it to listed test users); data access scopes `openid`, `email`, `profile`; Clients → *Web application* with the callback as an authorized redirect URI |
| Discord | Developer Portal → New Application → OAuth2 | Add the callback under Redirects; copy the client ID and reset the secret |

Put the IDs and secrets in `authentik-social-sources` ([SECRETS.md](SECRETS.md#-authentik-social-login-sources)).

</details>

## ✉️ Inviting someone

Sign-up is invite-only (decision 41): there's no open enrollment, and social logins only link to an existing user.
Links are shared by hand until there's SMTP.

1. **Create the invite** in WSL, from the repo root. The group must be an existing `<slug>-users` group:
   ```bash
   scripts/authentik-invite.sh playground-users          # -d DAYS (default 7), -u CREATED_BY (default akadmin)
   ```
   It makes a single-use invite for `homelab-invitation-enrollment` and prints its public link. This is the way to
   invite: a link copied from the admin UI points at `auth.home`, which the person you invite can't open.
   <details><summary>Fallback: the admin UI</summary>

   On `auth.home`: Admin interface → Directory → Invitations → Create, with flow `homelab-invitation-enrollment`,
   single use on, expiry 7 days, and fixed data `invite_group: playground-users`. The UI builds the link from the
   host it's open on, so swap `auth.home.` for `auth.` before sending it:
   `https://auth.green-tech-hub.com/if/flow/homelab-invitation-enrollment/?itoken=<token>`.

   </details>
2. **Send the link.**
3. **They sign up:** username, name and email, then a password (at least 12 characters, and not in a known breach),
   then an MFA device (TOTP or WebAuthn). They're signed in at the end.
4. **They link a social login** if they want one: on `auth.green-tech-hub.com` → user settings → Connected services.

- **`playground-users` opens nothing yet.** No application is bound to it until the playground is published (M5.5
  PR 6). Everyone already in it gets access then, so invite only people you want there.
- **A bad group denies the sign-up.** A missing `invite_group`, a group that doesn't exist, or one that isn't
  `<slug>-users` (so never `homelab-admins`) stops the flow with "This invitation isn't valid". Make a new invite.
- **Opening the link uses the invite.** Authentik deletes a single-use invite as soon as the flow gets past the
  invitation stage, not when the sign-up finishes. If they give up partway or open it in another browser, make a
  new one. Don't open it yourself to test it.
- **Revoke an unused invite** by deleting it in Admin → Directory → Invitations.
- **Invited users** live under the `users/invited` path (Directory → Users), apart from the users you made by hand.

## ➕ Adding an application

1. **Blueprint:** copy the template below to `apps/base/authentik/blueprints/<slug>.yaml` and replace `<slug>`,
   `<Name>` and `<host>`. Check the redirect path in the app's OIDC docs (Grafana's is `/login/generic_oauth`).
2. **Register it:** add the file to **both** `files` lists in `apps/base/authentik/kustomization.yaml`; they share a
   YAML anchor, so in practice it's one list.
3. **Client secret:** create it in WSL from the OneDrive clone, on your branch:
   ```bash
   scripts/sops-secret.sh apps/prod/authentik/authentik-<slug>-oidc.sops.yaml authentik-<slug>-oidc authentik \
     AUTHENTIK_<SLUG>_CLIENT_SECRET=gen:64
   ```
   Then:
   - List it in `apps/prod/authentik/kustomization.yaml`.
   - Add a `secretRef` for it to the HelmRelease's `global.envFrom`.
   - Add an entry to [SECRETS.md](SECRETS.md).
   - The app gets its own copy: in its namespace, create it with `KEY=sops:apps/prod/authentik/authentik-<slug>-oidc.sops.yaml:AUTHENTIK_<SLUG>_CLIENT_SECRET`.
4. **The app's side:**
   - issuer `https://auth.home.green-tech-hub.com/application/o/<slug>/`
   - client ID `<slug>`
   - the secret from step 3
   - scopes `openid email profile`
   - **Skip the app's own login page** where it can (Grafana: `auto_login: true`), so opening the app goes straight
     to Authentik. Keep a local break-glass login reachable for when Authentik is down (Grafana:
     `/login?disableAutoLogin=true`).
   - **Sign-out** redirects to `https://auth.home.green-tech-hub.com/application/o/<slug>/end-session/` (Grafana:
     `auth.signout_redirect_url`). Without it, auto-login signs the user straight back in.
5. **After merge:**
   - The blueprint shows successful.
   - Add people to `<slug>-users` in the UI.
   - Check that a user outside both groups is denied.

For an app with no OIDC support, see [An app with no login of its own](#-an-app-with-no-login-of-its-own).

<details>
<summary>📄 <b>Template: <code>blueprints/&lt;slug&gt;.yaml</code></b></summary>

```yaml
# yaml-language-server: $schema=https://goauthentik.io/blueprints/schema.json
# <Name>'s OIDC client, and who may use it (docs/AUTHENTIK.md).
version: 1
metadata:
  name: homelab - <Name>
entries:
  - model: authentik_blueprints.metaapplyblueprint
    attrs:
      identifiers:
        name: Default - Provider authorization flow (implicit consent)
      required: false
  - model: authentik_blueprints.metaapplyblueprint
    attrs:
      identifiers:
        name: Default - Provider invalidation flow
      required: false

  - model: authentik_providers_oauth2.oauth2provider
    id: provider
    identifiers:
      name: <slug>
    attrs:
      authorization_flow: !Find [authentik_flows.flow, [slug, default-provider-authorization-implicit-consent]]
      invalidation_flow: !Find [authentik_flows.flow, [slug, default-provider-invalidation-flow]]
      client_type: confidential
      # Required: without it the provider has no grant types (troubleshooting below).
      grant_types: [authorization_code, refresh_token]
      client_id: <slug>
      client_secret: !Env AUTHENTIK_<SLUG>_CLIENT_SECRET
      redirect_uris:
        - matching_mode: strict
          url: https://<host>.home.green-tech-hub.com/<redirect path>
      signing_key: !Find [authentik_crypto.certificatekeypair, [name, authentik Self-signed Certificate]]
      property_mappings:
        - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-openid]]
        - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-email]]
        - !Find [authentik_providers_oauth2.scopemapping, [managed, goauthentik.io/providers/oauth2/scope-profile]]

  - model: authentik_core.application
    id: app
    identifiers:
      slug: <slug>
    attrs:
      name: <Name>
      provider: !KeyOf provider
      meta_launch_url: https://<host>.home.green-tech-hub.com

  # Listed by name only, so this file works whichever blueprint applies first.
  - model: authentik_core.group
    id: admins
    identifiers:
      name: homelab-admins
  - model: authentik_core.group
    id: users
    identifiers:
      name: <slug>-users
  - model: authentik_policies.policybinding
    identifiers:
      target: !KeyOf app
      group: !KeyOf admins
    attrs:
      order: 0
  - model: authentik_policies.policybinding
    identifiers:
      target: !KeyOf app
      group: !KeyOf users
    attrs:
      order: 10
```

</details>

### 🚪 An app with no login of its own

A public app without OIDC goes behind a **proxy provider** on Authentik's embedded outpost, which runs inside
authentik-server. `whoami` is the worked example:

```
browser → Cloudflare → cloudflared → Gateway → authentik-server (outpost: sign-in, access check) → app
```

Not forward-auth: Cilium's Gateway API has no filter for it.

1. **Blueprint:** copy `blueprints/whoami.yaml` to `blueprints/<slug>.yaml`, without its outpost entry, and register it
   as in step 2 above. No client secret is needed: Authentik makes its own.
2. **Outpost:** add the provider to the `providers` list in `whoami.yaml`, with
   `!Find [authentik_providers_proxy.proxyprovider, [name, <slug>]]`. An apply **replaces** the list, so a second file
   that set it would take the other apps off the outpost.
3. **Route:** copy `apps/base/whoami/httproute-public.yaml`. It's in the `authentik` namespace, with `authentik-server`
   as its backend.
4. **Network policies:** allow Authentik out to the app (`apps/base/authentik/networkpolicy.yaml`), and the app in from
   Authentik. Don't add the app to cloudflared's `allow-backends`, so the tunnel can't go around the login.

> [!WARNING]
> **List the app's paths in the route; never use a catch-all.** For a host the outpost doesn't know, and for every
> host while it starts, authentik-server answers as Authentik itself. A catch-all would then serve `/if/admin/` and
> `/api/v3/` on the app's name, where neither the Cloudflare rules nor the public admin block apply. They check for
> `auth.green-tech-hub.com`. If an app needs every path, fix that first.

- **Signing in:** on the public host, so with a daily account, not an admin one
  ([Daily and admin accounts](#-daily-and-admin-accounts)).
- **Taking access away:** removing someone from `<slug>-users` applies at their next sign-in, up to 12 hours later
  (`access_token_validity`). To cut them off now, also delete their sessions: Directory → Users → the user → Sessions.
- **Two tiles, one per kind of account.** Admin accounts can't sign in on the public host, so the public app is bound to
  `<slug>-users` only, without the usual `homelab-admins` binding. If the app has a private address, add a second
  application, `<slug>-home`: no provider, that address as `meta_launch_url`, bound to `homelab-admins`. One tile can't
  do both, because a launch URL can't depend on the group or on the host it's opened from.
- **The LAN route has no login.** `whoami.home` goes straight to the app, so it works when Authentik is down.

## 🚨 Alerts

`hardening.yaml` posts Authentik events to Discord `#security` (its own webhook, not Alertmanager's), through its Slack-format
endpoint (`<webhook>/slack`, secret [`authentik-alerts-webhook`](SECRETS.md#-authentik-alerts-webhook)):

| Rule | Events | Severity |
|---|---|---|
| `homelab-security-events` | `login_failed`, `suspicious_request` | warning |
| `homelab-error-events` | `configuration_error`, `system_exception`, `policy_exception` | alert |
| `homelab-change-events` | `model_created`, `model_updated`, `model_deleted`: changes made in the UI or API. Blueprint applies record none. Leaves out the `model_updated` that every social login records | notice |
| `homelab-admin-logins` | `login` by a superuser or `homelab-admins` member, by any method | notice |

Other users' logins don't post. They're in Admin → Events → Logs, with everything else.

**Brute force:** each failed login lowers the IP's and the username's reputation. At `-5` the login flow stops applying
to them ("Flow does not apply to current user"), before any password is checked. Scores recover over time. To let
someone back in sooner: Admin → Customization → Reputation scores → delete theirs.

**Test it** (LAN): sign in at `auth.home` with a wrong password 6 times. Each try posts a `login_failed`, and the next
try is refused. Then delete the score. A rename in the UI (for example a group's attribute) posts a change event.
An admin login posts one `login`. A daily account's login posts nothing, with a password or a social login.

## 🌍 Public access

`https://auth.green-tech-hub.com` (M5.5 PR 4b) serves only what a user needs: signing in, social login, and their own
settings (`apps/base/authentik/httproute-public.yaml`). Admins don't sign in there at all: see
[Admin access](#️-admin-access).

| Public | Not public |
|---|---|
| `/` (redirects to the login flow), `/if/flow/`, `/if/user/`, `/flows/`, `/static/`, `/media/`, `/application/` (OIDC), `/source/` (social login callbacks), `/outpost.goauthentik.io/` (proxy providers), `/api/v3/`, `/ws/` | `/if/admin/` and every other path: the Gateway answers 404, and Cloudflare blocks `/if/admin*` before it gets there |

- `/api/v3/` is open because the flow executor and the user interface call it. It checks the session's permissions,
  so a non-admin can't use the admin endpoints. An admin session could, which is why admins are denied a login on
  this host ([Admin access](#️-admin-access)).
- Cloudflare rate-limits `/api/v3/flows/executor/`, and the reputation policy ([Alerts](#-alerts)) blocks repeated
  failed logins ([CLOUDFLARE.md › Rules](CLOUDFLARE.md#-rules)).
- Grafana's OIDC stays on `auth.home`.
- **The public brand** (`brand.yaml`) has the same look as `auth.home`. It hides the *Admin interface* button
  (custom CSS) and the edit pencil on applications (`enabledFeatures.applicationEdit: false`), because neither
  works off the LAN. Brands match on the Host, which the public route keeps.
- **A user page breaks on the public name:** open the browser's dev tools → Network, find the 404 on a path outside
  the list, and add that prefix to the route in a PR.

## 🛡️ Admin access

Decision 43: Authentik administrative access is restricted to the private administration hostname, reachable through
Tailscale. Privileged administrator authentication is denied through the public hostname. Public application SSO and
normal user authentication remain available.

- **Where admins sign in:** `https://auth.home.green-tech-hub.com`, on the site LAN or, from anywhere, from your admin
  devices over laptop-01's Gateway-only Tailscale route (HomeLab `docs/REMOTE_ACCESS.md` › Admin path to auth.home).
- **Bookmark the admin access page:** `https://auth.green-tech-hub.com/if/flow/admin-access/` (`admin-access.yaml`).
  It loads without Tailscale, reminds you to connect it, and *Continue* opens the admin interface.
  - `auth.home` can't redirect you there by itself. It's a private address, so without Tailscale the browser
    reaches no server at all, and shows "This site can't be reached".
  - An expired session is different: `auth.home` still answers, with the login page.
- **The public host refuses them.** On `auth.green-tech-hub.com`, a superuser or `homelab-admins` member gets
  "Admin accounts sign in on the private address only" and the `auth.home` address (`hardening.yaml`,
  `homelab-deny-public-admin`).
  - It comes after password and MFA, so the public host doesn't reveal which usernames are admins.
  - It covers the password login (order 90 in `default-authentication-flow`) and social login (order 15 in
    `homelab-source-authentication`).
  - Admins can't use GitHub login: a GitHub app has one callback, the public one. Use your password, or Google or
    Discord, on `auth.home`.
  - An app whose OIDC goes through the public host refuses admins too. Grafana's OIDC is on `auth.home`.
- **Why:** an admin session on the public host reaches the admin API, which the public route serves under `/api/v3/`.
  The admin UI's block (`/if/admin*`) doesn't stop that.
- **Over the Tailscale route** every visit comes from laptop-01's LAN IP, so failed logins there share one reputation
  score. If the admin path stops working with "Flow does not apply to current user", clear it in
  Admin → Customization → Reputation scores (from the site LAN), or with `ak shell`.
- **After a change here:** revoke admin sessions (Admin → Directory → Users → the user → Sessions), then sign in
  again on `auth.home`.
- **API tokens:** no personal superuser tokens. Every token gets an expiry. Cloudflare blocks `/api/v3/` requests
  carrying an `Authorization` header on the public host ([CLOUDFLARE.md › Rules](CLOUDFLARE.md#-rules)).

### 👥 Daily and admin accounts

An admin has two accounts, so everyday sign-in doesn't need Tailscale:

| Account | Signs in on | Groups | Use |
|---|---|---|---|
| Daily | `auth.green-tech-hub.com`, from anywhere | `<slug>-users` only, **never** `homelab-admins` | Public apps, your own settings, social login |
| Admin | `auth.home.green-tech-hub.com`, over Tailscale or the site LAN | `homelab-admins` | The admin interface, and Grafana as Admin |

- **Create the daily account** with an invite, like anyone else's ([Inviting someone](#️-inviting-someone)). Open the
  link in a private window, so your admin session doesn't get in the way.
- **Give it its own** username, password and MFA device. If both accounts share an email, sign in by username.
- **Move your social logins to it:** disconnect them from the admin account first, then connect them on the daily
  one ([Social login](#-social-login)).
- **Grafana needs Tailscale for both**, because it and its login are on `*.home`.
- `akadmin` is neither of these. It stays the break-glass account.

## 📣 Security advisories

Once `auth.green-tech-hub.com` is public (M5.5 PR 4), Authentik's login is on the internet, so its CVE fixes can't
wait.

- **Watch:** on GitHub, [`goauthentik/authentik`](https://github.com/goauthentik/authentik) → Watch → Custom →
  **Security alerts**. Advisories also appear on the release notes.
- **Patch within days:** Renovate opens the chart bump once a release is 3 days old. For a security release,
  don't wait: approve or merge it the same day, or bump `version` in `apps/base/authentik/helmrelease.yaml` by
  hand. Read the release notes first; a minor (2026.x) can need a migration.
- **Review, not automerge:** Authentik has a Renovate rule with `automerge: false`, and M5.5 PR 6 gives the
  playground one, so every update to a public app is reviewed
  ([ADDING_A_SERVICE.md › Before going public](ADDING_A_SERVICE.md#-before-going-public)).
- **If a fix isn't out yet:** cut public access with the [kill switch](INCIDENT.md#️-kill-switch). `auth.home` keeps
  working on the LAN.

## 🩺 Troubleshooting

<details>
<summary>🔌 <b><code>auth.home</code> shows "This site can't be reached"</b></summary>

The browser has no path to the private address. In order:
1. Connect Tailscale on this device, then reload.
2. Check that the device accepts routes, and that laptop-01's Gateway-only route is still approved (HomeLab
   `docs/REMOTE_ACCESS.md` › Admin path to auth.home).
3. Check that laptop-01 and rpi-03 are up: the path needs both.

For anything that isn't admin work, use `https://auth.green-tech-hub.com` with your daily account
([Daily and admin accounts](#-daily-and-admin-accounts)).

</details>

<details>
<summary>🧩 <b>A blueprint isn't listed, or doesn't apply</b></summary>

1. Check that the worker has the file:
   `kubectl -n authentik exec deploy/authentik-worker -- ls /blueprints/mounted/cm-authentik-blueprints`
2. Validate it without applying (run it on one line):
   `kubectl -n authentik exec deploy/authentik-worker -- ak apply_blueprint --dry-run mounted/cm-authentik-blueprints/<file>.yaml`
   If it's invalid, it prints `Blueprint invalid` and the reasons.
3. Apply it by hand with the same command without `--dry-run`. This applies the file but doesn't register it in the
   Blueprints list; only discovery does that.
4. Re-run discovery by restarting the worker: `kubectl -n authentik rollout restart deploy/authentik-worker`. Then
   check the log:
   `kubectl -n authentik logs deploy/authentik-worker | grep -E 'blueprints_discovery|apply_blueprint|"level": "error"'`.
   Look for *Task started* and *Task finished*, not just *Task enqueued*.

*Task enqueued* without *Task started* can mean that another worker took the task. To see whether it ran, and how
many files it found (run it on one line):
```
kubectl -n postgres exec postgres-0 -- psql -U postgres -d authentik -c "select t.message_id, t.state, l.timestamp, l.event from authentik_tasks_task t join authentik_tasks_tasklog l on l.task_id = t.message_id where t.actor_name like '%blueprints_discovery' and l.timestamp > now() - interval '3 hours' order by l.timestamp"
```
On 30 Dec 2026 the old worker took it during a rolling update and found 54 files, without the new one. A restart
found 55. Since then only one worker runs at a time, so this shouldn't come back.

On 27 Oct 2026, the first start after the blueprints landed queued discovery but never ran it. The blueprints were
then applied by hand with step 3.

</details>

<details>
<summary>⏱️ <b>A blueprint stays at Unknown or Error, with <code>TimeLimitExceeded</code></b></summary>

The blueprint's tasks pile up in Running and Waiting to run, and the worker log shows
`Failed to process message authentik.blueprints.v1.tasks.apply_blueprint(...)` with `TimeLimitExceeded` in
`importer.validate`. Each run takes over the 10-minute task limit and is killed, then retried, forever.
Its objects never appear.

- **Count the failures:** run this on one line.
  ```
  kubectl -n postgres exec postgres-0 -- psql -U postgres -d authentik -c "select date_trunc('day', mtime), count(*) from authentik_tasks_task where state='rejected' and actor_name like '%apply_blueprint' group by 1 order by 1"
  ```
- **Look for lock waits:** two applies can block each other on the same rows. One shows as `idle in transaction`,
  the other as blocked by it.
  ```
  kubectl -n postgres exec postgres-0 -- psql -U postgres -c "select pid, state, now()-xact_start, pg_blocking_pids(pid) from pg_stat_activity where usename='authentik' and xact_start is not null"
  ```
- **Cause:** a chain of meta-applies ([Blueprints](#-blueprints)). Remove the meta-apply of any `homelab -`
  blueprint, and find what it uses with `!Find` instead.
- **Then clear the stuck runs:** `kubectl -n authentik rollout restart deploy/authentik-worker`. The restart ends
  their transactions, and the changed files apply.

Found on 8 Nov 2026. `hardening.yaml` (M5.5 PR 4a) and `enrollment.yaml` (PR 5) had never applied, with about 35
failed runs a day since 28 Oct. Nothing alerted, and the public `auth` host ran without the hardening.

</details>

<details>
<summary>🚫 <b>An app's login fails with <code>invalid_request</code></b></summary>

The app gets `error=invalid_request`, `error_description=The request is otherwise malformed` back from Authentik.
Grafana shows it as *Login provider denied login request*, and logs the real error:
`kubectl -n monitoring logs deploy/kps-grafana -c grafana | grep 'failed to login'`.

The usual cause is that the OAuth2 provider has no grant types. Since 2026.x, a provider's `grant_types` defaults to
empty, and the authorize endpoint rejects a grant type that isn't listed. Set
`grant_types: [authorization_code, refresh_token]` in its blueprint, as the template does. Check it under Admin →
Applications → Providers → the provider. Found on Grafana, 28 Oct 2026.

</details>

<details>
<summary>🔁 <b>Signing out of an app logs straight back in</b></summary>

The app skips its login page (auto-login) but its sign-out only ends its own session. The Authentik session is still
live, so the next page load goes to Authentik and straight back in. Point the app's sign-out redirect at
`https://auth.home.green-tech-hub.com/application/o/<slug>/end-session/`, as Grafana's `auth.signout_redirect_url`
does in `apps/base/monitoring/helmrelease.yaml`.

</details>

<details>
<summary>🔒 <b>Locked out</b>: a forgotten password, a lost MFA device, or too many failed sign-ins</summary>

`akadmin` is the break-glass account. Keep its password and MFA device somewhere separate from your own.

**Stop after a few failed tries.** At about five, the login flow refuses your username and your IP address, whatever the password
([Alerts](#-alerts)). Over Tailscale, everyone shares one address.

1. In WSL, make a one-time link. It skips the password, MFA and that block:
   ```bash
   scripts/authentik-recovery.sh                 # akadmin, valid for 10 minutes
   scripts/authentik-recovery.sh alex -m 30      # someone else, valid for 30
   ```
   Anyone with the link is signed in as that user, so don't paste it anywhere.
2. Open it in a private window, with Tailscale connected or on the site LAN.
3. As `akadmin`, open Admin interface → Directory → Users → the user:
   - **Password:** set a new one. For `akadmin`, use the one in your password manager.
   - **Lost MFA device:** delete it from their MFA devices. They set up a new one at the next sign-in.
4. Customization → Reputation scores: delete the entries for the username and the IP address.
5. Sign in normally in a new private window.

</details>
