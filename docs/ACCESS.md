# 🪪 Access

Who can do what across the homelab, and who grants and removes each kind of access. It covers both repos:
this one and [HomeLab](https://github.com/GreenMachine582/HomeLab).

**Quick links:** [🎭 Roles](#-roles) · [🔁 Granting and removing](#-granting-and-removing) ·
[📍 Where this lives](#-where-this-lives)

---

## 🎭 Roles

| Role | Status | Authentik group | What it can do | What it can't |
|---|---|---|---|---|
| **Owner** | Live | `homelab-admins` | Cluster admin through a personal login, plus SSH to the nodes. Merges PRs, decrypts secrets, runs playbooks from the controller | |
| **Maintainer** | **Planned** | `homelab-maintainers` | Read-only cluster access without Secrets. Opens PRs and can encrypt secrets (encrypting needs only the public keys in `.sops.yaml`) | Not a superuser. No node SSH, no decrypting, no merging, no playbook runs |
| **App user** | Live | `<slug>-users` (for example `grafana-users`) | Signs in to that one application | No cluster access and no repo access |
| **Break-glass** | Live | none | Recovery when the normal path is down: see [below](#-break-glass) | Not for day-to-day use |
| **Machine** | Live | none | One account per service, with only what it needs and one credential each | Nothing a person would do by hand |

> [!NOTE]
> The Maintainer role is planned, not live. No `homelab-maintainers` group is defined in the blueprints yet, and the
> read-only cluster role it needs isn't in this repo. Until then, a collaborator works as described in
> [CONTRIBUTING.md](../CONTRIBUTING.md#-onboarding-a-co-developer): they open PRs, and the owner reviews, merges and
> runs anything against the cluster or the nodes.

### Owner

- Member of `homelab-admins`, which [`admins.yaml`](../apps/base/authentik/blueprints/admins.yaml) makes an Authentik
  superuser group with access to every application ([AUTHENTIK.md › Access](AUTHENTIK.md#-access)).
- Has a second, ordinary account for everyday sign-in, which is an [app user](#app-user) and never in
  `homelab-admins` ([AUTHENTIK.md › Daily and admin accounts](AUTHENTIK.md#-daily-and-admin-accounts)).
- Administers the cluster through their own login, not a shared one, and reaches the nodes over SSH.
- Holds the age private key, so only the owner decrypts ([SECRETS.md](SECRETS.md)).
- Merges every PR, since a merge to `main` is a deploy, and runs playbooks from the controller. The controller runs
  merged `main` only ([HomeLab CONTRIBUTING](https://github.com/GreenMachine582/HomeLab/blob/main/CONTRIBUTING.md#-onboarding-a-co-developer)).

### Maintainer (planned)

- Member of `homelab-maintainers`: not an Authentik superuser, and bound to no application by default.
- Cluster access is read-only and excludes Secrets. No SSH to the nodes.
- Works by PR. Can create secrets, because encrypting needs only the public keys in `.sops.yaml`, but can't read any
  back.

### App user

- Member of one or more `<slug>-users` groups. Each is bound to its application only
  ([AUTHENTIK.md › Access](AUTHENTIK.md#-access)), and sign-up is by invitation
  ([AUTHENTIK.md › Inviting someone](AUTHENTIK.md#️-inviting-someone), `scripts/authentik-invite.sh`).
- No access to the cluster, the repos, the controller or the nodes.

### 🆘 Break-glass

Used only to recover when the usual path is down. Each is documented where it lives:

| Credential | Use | Docs |
|---|---|---|
| `akadmin` | Authentik's break-glass account, password and MFA, kept apart from the owner's own | [AUTHENTIK.md › Locked out by MFA](AUTHENTIK.md#-troubleshooting), [INCIDENT.md](INCIDENT.md) |
| Grafana local admin | Sign in when Authentik is down | [M5_WORKLOADS.md › Grafana break-glass login](M5_WORKLOADS.md#-grafana-break-glass-login) |
| `admin.conf` | The cluster's own admin kubeconfig, on the control-plane node and the controller | [HomeLab K8S_CLUSTER.md](https://github.com/GreenMachine582/HomeLab/blob/main/docs/K8S_CLUSTER.md) |
| One-hour SSH certificate | Node SSH over the LAN when Tailscale is down | [HomeLab K8S_SITE.md › Break-glass](https://github.com/GreenMachine582/HomeLab/blob/main/docs/K8S_SITE.md#-break-glass-when-tailscale-is-down) |
| Offline recovery key | Rebuilds the SOPS keys if they're lost | [SECRETS.md › If a private key is lost](SECRETS.md#️-how-encryption-works) |

### Machine

One account per service, holding only what that service needs, with one credential each: for example the GitHub
Apps that open and release PRs, Tailscale's per-purpose OAuth clients, a scoped Cloudflare token, Flux's own age key,
and one OIDC client per application. Every credential is listed in this repo's
[rotation register](SECRETS.md#️-rotation-register) or
[HomeLab's](https://github.com/GreenMachine582/HomeLab/blob/main/docs/SECRETS_ROTATION.md#️-rotation-register). A machine account is never shared between services, and
never used by hand.

---

## 🔁 Granting and removing

The owner grants and removes every kind of access below.

| Access | Granted and removed by | How |
|---|---|---|
| GitHub collaborator | Owner | Repo → Settings → Collaborators, in each repo ([CONTRIBUTING.md › Onboarding](../CONTRIBUTING.md#-onboarding-a-co-developer)) |
| Authentik groups | Owner | Admin interface → Directory → Groups → Users. Blueprints define the groups, never their members ([AUTHENTIK.md › Access](AUTHENTIK.md#-access)) |
| Tailscale | Owner | The tailnet admin console and HomeLab's `tailscale_admin.yml` policy |
| Discord | Owner | Server roles and channel permissions |
| SOPS recipients | Owner | Edit the public keys in `.sops.yaml`, then re-encrypt ([SECRETS.md](SECRETS.md)) |
| Node SSH | Owner | The authorized keys the HomeLab playbooks install |

Removing someone means removing each row they were given, then rotating anything they could read
([SECRETS.md › Rotation register](SECRETS.md#️-rotation-register)). Removing a SOPS recipient doesn't un-share what
that key already decrypted, so rotate those values.

---

## 📍 Where this lives

- **Role definitions live in git:** the groups, their application bindings and these docs.
- **Names, emails and memberships live only in Authentik**, never in git, because both repos are public.
