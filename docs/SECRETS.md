# 🔐 Secrets

Every SOPS-encrypted file in this repo: what it holds, where the value comes from, and how to recreate it.

> [!IMPORTANT]
> A PR that adds or changes a `*.sops.yaml` updates this file in the same PR.

**Quick links:** [🗝️ How encryption works](#️-how-encryption-works) · [🛠️ Recreating a secret](#️-recreating-a-secret) ·
[🔄 Replacing a secret](#-replacing-a-secret) ·
[📒 Inventory](#-inventory) · [🗓️ Rotation register](#️-rotation-register)

---

## 🗝️ How encryption works

- 🔓 **Encrypting** needs only the age **public** keys in `.sops.yaml`, so anyone with the repo can recreate a
  secret. Only `data` / `stringData` are encrypted. Every file is encrypted to three post-quantum keys (`age1pq1…`):
  - **Flux:** `~/.config/sops/age/flux.agekey` in WSL (HomeLab `flux_age_key_file`), which HomeLab's
    `playbooks/flux_bootstrap.yml` uploads as the `sops-age` secret in `flux-system`.
  - **The owner:** `~/.config/sops/age/keys.txt` in WSL, which `sops` reads to decrypt and edit.
  - **Recovery:** offline only, passphrase-encrypted. It's used only to rebuild after losing WSL.
- 🔒 **Decrypting or editing** needs one of those private keys. Where each lives and how they're backed up:
  HomeLab [docs/K8S_CLUSTER.md › Age keys](https://github.com/GreenMachine582/HomeLab/blob/main/docs/K8S_CLUSTER.md#️-age-keys).
- 🛡️ **CI checks it:** `scripts/sops-guard.py` (the `sops-guard` check, and a pre-commit hook) fails a PR if a
  `*.sops.yaml` has any value left in plaintext, a recipient that isn't post-quantum (`age1pq1…`), or another key
  type. It also fails on a plaintext Secret, a `secretGenerator`, or a committed private key or kubeconfig.

<details>
<summary>⚠️ <b>If a private key is lost</b></summary>

**WSL lost, or your key or Flux's:** restore them from the offline backup. The backup holds the recovery key and a
copy of `keys.txt`, `flux.agekey` and `backup.agekey` (HomeLab's key for opening backups) encrypted to it:

```bash
age -d -i recovery.agekey.age working-keys-<date>.tar.age | tar -xf - -C ~/.config/sops/age   # asks for the passphrase
chmod 600 ~/.config/sops/age/*.agekey ~/.config/sops/age/keys.txt
```

Then re-run HomeLab's `flux_bootstrap.yml`. If a key may have been copied, not just lost, change it (HomeLab
[Age keys](https://github.com/GreenMachine582/HomeLab/blob/main/docs/K8S_CLUSTER.md#️-age-keys)) and replace the values
it could read.

**Every key and the recovery key lost:** nothing here can be decrypted any more. To recover:
1. Re-issue every value in the [inventory](#-inventory).
2. Generate new keys with `age-keygen`. Put the public keys in `.sops.yaml`, and Flux's in HomeLab's
   `flux_age_recipients`.
3. Re-run HomeLab's `flux_bootstrap.yml`.
4. Recreate each file.

</details>

---

## 🛠️ Recreating a secret

In WSL, from the root of the **Windows (OneDrive) clone**, on a branch made there. Commits are signed from Windows,
and WSL can't sign.

```bash
cd /mnt/c/Users/<you>/<path to the Windows clone>/homelab-cluster
scripts/sops-secret.sh <file> <secret-name> <namespace> KEY=SOURCE [KEY=SOURCE...]
```

| SOURCE | Value |
|---|---|
| `gen` / `gen:N` | random, 40 (or N) characters of `A-Za-z0-9` |
| `ask` | typed at a hidden prompt, twice |
| `file:<path>` | a file's contents, e.g. a JSON credentials file |
| `sops:<file>:<key>` | copied from another `*.sops.yaml` (needs the private key) |

The script writes each value only to a private temp directory, removed on exit, and prints just its length. It
encrypts straight into `<file>`, asks before replacing an existing one, and refuses to write the file unless every
value is `ENC[...]`. Each inventory entry below gives its exact command.

> [!TIP]
> To change one value later, run `sops "$f"`. It opens the file decrypted in your editor and re-encrypts it on save
> (needs the private key). To read one value: `sops -d --extract '["data"]["<key>"]' "$f" | base64 -d`.

<details>
<summary>Without the script</summary>

```bash
read -rs VALUE; echo; echo ${#VALUE}        # hidden prompt; prints the length only
kubectl create secret generic <name> -n <namespace> \
  --from-literal=<key>="$VALUE" --dry-run=client -o yaml \
| sops --encrypt --filename-override "$f" --input-type yaml --output-type yaml /dev/stdin > "$f"
unset VALUE
grep -c 'ENC\[' "$f"        # 2 or more: the value plus the sops MAC
```

For a file, use `--from-file=<key>=<path>` instead of `read` + `--from-literal`.

</details>

---

## 🔄 Replacing a secret

Every replacement is **new, encrypt, merge, apply, remove old**. `scripts/rotate-secret.sh` does the work around the merge. Run it
in WSL, from the root of the branch's Windows worktree (`rk wt start chore/rotate-<name> --from main`), and commit from
Windows.

```bash
scripts/rotate-secret.sh write login github      # ask, test, encrypt, date the register. Changes nothing live
scripts/rotate-secret.sh apply login             # after the merge: wait for Flux, restart what reads it, check it
```

| Name | What it replaces | Needs |
|---|---|---|
| `login` | [Social login](#-authentik-social-login-sources) and [Grafana's OIDC client](#-authentik-grafana-oidc-client): all four, or name some after `write login` | New secrets from the consoles |
| `database` | [Postgres](#-postgres-superuser) passwords, and [Authentik's](#-authentik-secrets) secret key, database password and `akadmin` password | `live database` just before the merge |
| `grafana_admin` | [Grafana admin](#-grafana-admin) | |
| `webhook deploys`, `patch`, `alerts` or `security` | One Discord webhook | A new webhook in the same channel |

It never prints a value, never merges, and never removes an old credential. If it stops, fix the cause and run the same command
again. The Cloudflare [token](#️-cloudflare-api-token) and [tunnel](#-cloudflared-tunnel-credentials) have their own scripts.

---

## 📒 Inventory

| | File | Secret (namespace / key) | Used by |
|---|---|---|---|
| ☁️ | [`cloudflare-api-token.sops.yaml`](#️-cloudflare-api-token) | `cert-manager` / `api-token` | cert-manager DNS-01 |
| 🚇 | [`tunnel-credentials.sops.yaml`](#-cloudflared-tunnel-credentials) | `cloudflared` / `credentials.json` | cloudflared |
| 💬 | [`discord-webhook.sops.yaml`](#-discord-webhook) | `flux-system` / `address` | Flux notifications |
| 💬 | [`patch-reminder-webhook.sops.yaml`](#-patch-reminder-webhook) | `flux-system` / `address` | CronJob `patch-reminder` |
| 🐘 | [`postgres-superuser.sops.yaml`](#-postgres-superuser) | `postgres` / `password` | Postgres, `app-databases` Job, `pg-dump` CronJob |
| 🐘 | [`postgres-app-passwords.sops.yaml`](#-postgres-app-passwords) | `postgres` / one key per app (`authentik`) | `app-databases` Job |
| 🔑 | [`authentik-secrets.sops.yaml`](#-authentik-secrets) | `authentik` / `AUTHENTIK_SECRET_KEY`, `AUTHENTIK_POSTGRESQL__PASSWORD`, `AUTHENTIK_BOOTSTRAP_PASSWORD`, `AUTHENTIK_BOOTSTRAP_EMAIL` | Authentik server and worker |
| 📈 | [`authentik-grafana-oidc.sops.yaml`](#-authentik-grafana-oidc-client) | `authentik` / `AUTHENTIK_GRAFANA_CLIENT_SECRET` | the `grafana` blueprint (OAuth2 provider) |
| 📈 | [`grafana-oidc.sops.yaml`](#-grafana-oidc-client-secret) | `monitoring` / `GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET` | Grafana's Authentik login (a copy of the one above) |
| 📈 | [`grafana-admin.sops.yaml`](#-grafana-admin) | `monitoring` / `admin-user`, `admin-password` | Grafana's local admin (break-glass) |
| 🚨 | [`alertmanager-discord.sops.yaml`](#-alertmanager-discord-webhook) | `monitoring` / `url` | Alertmanager → `#alerts` |
| 💓 | [`alertmanager-heartbeat.sops.yaml`](#-alertmanager-heartbeat-url) | `monitoring` / `url` | Alertmanager → Healthchecks.io |
| 🚨 | [`authentik-alerts-webhook.sops.yaml`](#-authentik-alerts-webhook) | `authentik` / `AUTHENTIK_ALERTS_WEBHOOK` | the `hardening` blueprint (events → `#security`) |
| 🔗 | [`authentik-social-sources.sops.yaml`](#-authentik-social-login-sources) | `authentik` / `AUTHENTIK_{GITHUB,GOOGLE,DISCORD}_CLIENT_{ID,SECRET}` | the `sources` blueprint (GitHub, Google and Discord login) |

### ☁️ Cloudflare API token

<details>
<summary><code>infrastructure/configs/cert-manager/cloudflare-api-token.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `cloudflare-api-token` in `cert-manager`, key `api-token` |
| Used by | ClusterIssuers `letsencrypt-staging` and `letsencrypt` (DNS-01) |
| Source | Cloudflare dashboard → My Profile → API Tokens → Create Token → Custom token |
| Scope | Permissions: Zone · DNS · Edit, and Zone · Zone · Read. Zone resources: Include · Specific zone · `green-tech-hub.com`. No client IP filter. TTL: one year |
| Created | 21 Oct 2026 ([#14](https://github.com/GreenMachine582/homelab-cluster/pull/14)) |

🔄 **Rotate**, or recreate:
1. Create a new token with the scope above, and **TTL** ending in a year. Leave the old one alone.
2. In WSL, from the branch's Windows worktree:
   ```bash
   scripts/cloudflare-token.sh write
   ```
   It asks for the token, hidden, and refuses one with no expiry, more than one zone or no DNS edit. It adds and deletes a
   TXT record to prove that. Then it encrypts the token, and sets its expiry in the
   [register](#️-rotation-register) and in the alert.
3. PR and merge.
4. Prove it in the cluster, from any clone on `main`:
   ```bash
   scripts/cloudflare-token.sh test
   ```
   It issues a staging certificate for a throwaway name and removes it. A Ready ClusterIssuer isn't proof: that only
   registers an account.
5. Delete the old token in Cloudflare.

> [!IMPORTANT]
> From 14 days before it expires, `CloudflareTokenExpiring` posts to `#alerts` every 12 hours until the new token is merged
> (`apps/base/monitoring/credential-expiry.yaml`). With an expired or broken token, renewals
> fail and `CertificateRenewalOverdue` fires a day after one was due. A third of the certificate's life is left by then.

</details>

### 🚇 cloudflared tunnel credentials

<details>
<summary><code>infrastructure/configs/cloudflared/tunnel-credentials.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `cloudflared-tunnel-credentials` in `cloudflared`, key `credentials.json` |
| Used by | the cloudflared Deployment (the `homelab2` tunnel) |
| Source | `scripts/cloudflare-tunnel.sh create homelab2` writes `~/.cloudflared/homelab2.json` in WSL |
| Needs | the cloudflared CLI (HomeLab `controller.yml -K --tags cloudflared`) and `~/.cloudflared/cert.pem` from `cloudflared tunnel login` |
| Created | 21 Oct 2026 ([#18](https://github.com/GreenMachine582/homelab-cluster/pull/18)) |

To encrypt that file again:

```bash
scripts/sops-secret.sh infrastructure/configs/cloudflared/tunnel-credentials.sops.yaml \
  cloudflared-tunnel-credentials cloudflared credentials.json=file:$HOME/.cloudflared/homelab2.json
```

🩹 **Lost the JSON?** Regenerate it from the tunnel (needs `cert.pem`), then encrypt it as above:

```bash
cloudflared tunnel token --cred-file "$HOME/.cloudflared/homelab2.json" homelab2
```

🔄 **Rotate** with a new tunnel, so the old one can take over if something fails. Use the next free name, `homelab3` below.
DNS moves only after the merge: a record pointing at a tunnel nothing runs yet takes that host down.
1. In WSL, from the branch's Windows worktree:
   ```bash
   scripts/cloudflare-tunnel.sh create homelab3
   ```
   It creates the tunnel, encrypts its credentials, and puts its ID in `configmap.yaml` and
   [CLOUDFLARE.md](CLOUDFLARE.md). Nothing public changes. Change the tunnel's name in the docs by hand.
2. PR and merge.
3. **Straight away**, from the same folder:
   ```bash
   scripts/cloudflare-tunnel.sh switch homelab3
   ```
   It waits for the new pod, moves the DNS record of every hostname in `configmap.yaml`, and checks that each answers.
   Public hosts are down from when the old pod stops until DNS has moved. LAN names aren't affected.
4. Once it prints `OK`, delete the old tunnel: `cloudflared tunnel delete <old name>`, and its JSON in `~/.cloudflared`.

**Going back**, while the old tunnel still exists: revert the PR. When the old pod is running again, point each host at it with
`cloudflared tunnel route dns --overwrite-dns <old name> <host>`.

> [!CAUTION]
> `~/.cloudflared/cert.pem` is account-level: it can create and delete tunnels and DNS records in the zone. It isn't
> in git. Keep it at mode 600 in WSL, or delete it and run `cloudflared tunnel login` again when needed.

</details>

### 💬 Discord webhook

<details>
<summary><code>infrastructure/configs/flux-notifications/discord-webhook.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `discord-webhook` in `flux-system`, key `address` |
| Used by | Flux Provider `discord`, Alert `homelab-deploys` (deploy notifications) |
| Source | Discord, the ops server: the `#deploys` channel → Edit Channel → Integrations → Webhooks → New Webhook → Copy Webhook URL |
| Created | 21 Oct 2026 ([#20](https://github.com/GreenMachine582/homelab-cluster/pull/20)); moved to the ops server's `#deploys` on 28 Dec 2026 |

```bash
scripts/sops-secret.sh infrastructure/configs/flux-notifications/discord-webhook.sops.yaml \
  discord-webhook flux-system address=ask     # paste the webhook URL
```

🔄 **Rotate** (new first, so alerts never have a gap):
1. Make a new webhook in the channel.
2. `scripts/rotate-secret.sh write webhook deploys`, then PR and merge.
3. `scripts/rotate-secret.sh apply webhook deploys`.
4. Check that the next deploy event posts to the channel.
5. Delete the old webhook in Discord, which revokes it. When it leaked, do this at once, before step 1.

</details>

### 💬 Patch reminder webhook

<details>
<summary><code>infrastructure/configs/flux-notifications/patch-reminder-webhook.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `patch-reminder-webhook` in `flux-system`, key `address` |
| Used by | CronJobs `patch-reminder` (monthly patching reminder) and `rotation-reminder` ([secrets due to be replaced](#️-rotation-register)) |
| Source | Discord, the ops server: the `#deploys` channel → Edit Channel → Integrations → Webhooks → New Webhook → Copy Webhook URL. Its own webhook, not Flux's |
| Created | 28 Dec 2026 ([#109](https://github.com/GreenMachine582/homelab-cluster/pull/109)) |

Set the real URL by rewriting the whole file (in WSL, from the repo root). It asks for the URL twice at a hidden
prompt and does the base64 itself, so the URL is never on a command line:

```bash
scripts/sops-secret.sh infrastructure/configs/flux-notifications/patch-reminder-webhook.sops.yaml \
  patch-reminder-webhook flux-system address=ask     # paste the webhook URL
```

`sops edit` works too, but the value sits base64-encoded under `data.address`, as in any Kubernetes Secret, so you
would have to paste the output of `printf %s '<url>' | base64 -w0` yourself.

🔄 **Rotate** (new first, so alerts never have a gap):
1. Make a new webhook in the channel.
2. `scripts/rotate-secret.sh write webhook patch`, then PR and merge.
3. `scripts/rotate-secret.sh apply webhook patch`.
4. Test it with the `FORCE` job in `patch-reminder.yaml`.
5. Delete the old webhook in Discord, which revokes it. When it leaked, do this at once, before step 1.

</details>

### 🐘 Postgres superuser

<details>
<summary><code>apps/prod/postgres/postgres-superuser.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `postgres-superuser` in `postgres`, key `password` |
| Used by | the `postgres` StatefulSet (`POSTGRES_PASSWORD`, applied only on first start of an empty data directory), the `app-databases` Job and the `pg-dump` CronJob |
| Source | generated: `openssl rand`. Nothing outside the cluster knows it |
| Created | 27 Oct 2026 ([#36](https://github.com/GreenMachine582/homelab-cluster/pull/36)) |

Generated, so it's never shown:

```bash
scripts/sops-secret.sh apps/prod/postgres/postgres-superuser.sops.yaml postgres-superuser postgres password=gen
```

🔄 **Rotate**, together with the app and Authentik passwords. The image reads `POSTGRES_PASSWORD` only when it creates the
database, so the live password is changed separately, **just before the merge**: the `app-databases` Job signs in with the new one
as soon as Flux deploys it.
1. For an off-site copy first, run HomeLab's `ansible-playbook playbooks/pg_dump_fetch.yml`.
2. ```bash
   scripts/rotate-secret.sh write database
   ```
   It asks for a new `akadmin` password, generates the rest, and bumps `homelab/run` so the Job runs again.
3. Open the PR and wait for CI. Then, when you're ready to merge:
   ```bash
   scripts/rotate-secret.sh live database
   ```
   It takes a dump, then changes the live superuser password and signs in with it. Merge straight after: until then, the nightly
   dump fails.
4. ```bash
   scripts/rotate-secret.sh apply database
   ```
   It waits for the Job, restarts Authentik, sets `akadmin`'s password to the one you typed, and proves every password, the
   superuser's with another dump. Everyone is signed out, and Authentik can fail from when the Job runs until it has restarted.
5. Sign in as yourself, and as `akadmin` with its new password. Other people's passwords and everyone's MFA stay the same. If
   a sign-in fails, stop at a few tries: [AUTHENTIK.md › Troubleshooting](AUTHENTIK.md#-troubleshooting), *Locked out*.

**Not merging after all?** `scripts/rotate-secret.sh undo database` puts the cluster's superuser password back.

**Merged without step 3?** Run it now, then `kubectl -n postgres delete job app-databases`, then step 4.

**Going back** after the merge: revert the PR, run `undo database` once Flux has applied the revert, delete the Job as above, then run
step 4 from the reverted `main`. Local connections in the Postgres pod need no password, so you can't be locked out.

</details>

### 🐘 Postgres app passwords

<details>
<summary><code>apps/prod/postgres/postgres-app-passwords.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `postgres-app-passwords` in `postgres`. One key per app: the key is the role and database name, the value its password |
| Used by | the `app-databases` Job, which creates each role and database and sets the password. Each app gets a copy of its own password in its namespace (Authentik: M5 PR 5) |
| Source | generated: `openssl rand` |
| Keys | `authentik` |
| Created | 27 Oct 2026 ([#36](https://github.com/GreenMachine582/homelab-cluster/pull/36)) |

```bash
scripts/sops-secret.sh apps/prod/postgres/postgres-app-passwords.sops.yaml postgres-app-passwords postgres \
  authentik=gen        # one KEY=gen per app. Re-running regenerates them all, so add an app with sops "$f"
```

To read one back, for example to make the app's own copy (needs the private key):

```bash
sops -d --extract '["data"]["authentik"]' "$f" | base64 -d
```

➕ **Add an app:** run `sops "$f"` and add the key (sops re-encrypts it on save). Then bump `homelab/run` in
`apps/base/postgres/app-databases-job.yaml` so the Job runs again and creates it. Update the app's own copy in the same PR.

🔄 **Rotate** Authentik's with the [superuser password](#-postgres-superuser). `write database` leaves other apps' passwords
alone. To rotate one of those, change its key the way an app is added, then restart the app.

</details>

### 🔑 Authentik secrets

<details>
<summary><code>apps/prod/authentik/authentik-secrets.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `authentik-secrets` in `authentik`, mounted as env by the chart (`authentik.existingSecret`) |
| `AUTHENTIK_SECRET_KEY` | generated. Signs cookies. Changing it signs everyone out, so rotate it deliberately ([Rotate](#-authentik-secrets)). On versions before 2023.6.0 it also made user IDs, and must not change ([Authentik's docs](https://docs.goauthentik.io/install-config/configuration/#authentik_secret_key)) |
| `AUTHENTIK_POSTGRESQL__PASSWORD` | copied from `postgres-app-passwords` › `authentik`. The two must match |
| `AUTHENTIK_BOOTSTRAP_PASSWORD` | typed in, kept in your password manager. `akadmin`'s password, applied **only on the first start** of an empty database |
| `AUTHENTIK_BOOTSTRAP_EMAIL` | typed in: `akadmin`'s email. It's in the secret so it stays out of this public repo |
| Created | 27 Oct 2026 (M5 PR 5) |

```bash
scripts/sops-secret.sh apps/prod/authentik/authentik-secrets.sops.yaml authentik-secrets authentik \
  AUTHENTIK_SECRET_KEY=gen:60 \
  AUTHENTIK_POSTGRESQL__PASSWORD=sops:apps/prod/postgres/postgres-app-passwords.sops.yaml:authentik \
  AUTHENTIK_BOOTSTRAP_PASSWORD=ask \
  AUTHENTIK_BOOTSTRAP_EMAIL=ask
```

🩹 **Recreating it after a loss:** prefer the key already in use, so nobody is signed out. Decrypt it from git
history if needed, or pass it with `AUTHENTIK_SECRET_KEY=ask`. A new key also works: it only invalidates active
sessions.

🔄 **Rotate** the secret key, database password and `akadmin` password together, with the
[superuser password](#-postgres-superuser). A new secret key signs everyone out. Authentik's configuration reference says: "Changing this will
invalidate active sessions." The only warning is for versions before 2023.6.0, where the key also made unique user IDs
([`AUTHENTIK_SECRET_KEY`](https://docs.goauthentik.io/install-config/configuration/#authentik_secret_key)).

Authentik reads the bootstrap password only on its first start, so `apply database` sets `akadmin`'s password itself. To change
only that one, use the Authentik UI, then put the same value in this file: the next `apply database` sets whatever is here.

</details>

### 📈 Authentik Grafana OIDC client

<details>
<summary><code>apps/prod/authentik/authentik-grafana-oidc.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `authentik-grafana-oidc` in `authentik`, key `AUTHENTIK_GRAFANA_CLIENT_SECRET`, as env on the server and worker (`global.envFrom`) |
| Used by | `apps/base/authentik/blueprints/grafana.yaml` (`client_secret: !Env …`). Grafana's [`grafana-oidc`](#-grafana-oidc-client-secret) holds a copy, and the two must match |
| Source | generated |
| Created | 27 Oct 2026 (Authentik blueprints PR) |

```bash
scripts/sops-secret.sh apps/prod/authentik/authentik-grafana-oidc.sops.yaml authentik-grafana-oidc authentik \
  AUTHENTIK_GRAFANA_CLIENT_SECRET=gen:64
```

🔄 **Rotate**, with [Grafana's copy](#-grafana-oidc-client-secret):
1. `scripts/rotate-secret.sh write login grafana`, then PR and merge.
2. `scripts/rotate-secret.sh apply login`. It restarts Authentik, checks that its database has the new secret, then restarts Grafana,
   whose Authentik login fails until both are back.
3. Sign in to Grafana in a private window.

The worker re-applies the blueprint at start, because its hash includes the `!Env` values.

</details>

### 🔗 Authentik social login sources

<details>
<summary><code>apps/prod/authentik/authentik-social-sources.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `authentik-social-sources` in `authentik`, keys `AUTHENTIK_<P>_CLIENT_ID` and `AUTHENTIK_<P>_CLIENT_SECRET` for `GITHUB`, `GOOGLE` and `DISCORD`, as env on the server and worker (`global.envFrom`) |
| Used by | `apps/base/authentik/blueprints/sources.yaml` (`consumer_key` / `consumer_secret: !Env …`) |
| Source | each provider's OAuth app ([AUTHENTIK.md › Social login](AUTHENTIK.md#-social-login)) |
| Created | 28 Oct 2026 (Authentik social login PR) |

```bash
scripts/sops-secret.sh apps/prod/authentik/authentik-social-sources.sops.yaml authentik-social-sources authentik   AUTHENTIK_GITHUB_CLIENT_ID=ask AUTHENTIK_GITHUB_CLIENT_SECRET=ask   AUTHENTIK_GOOGLE_CLIENT_ID=ask AUTHENTIK_GOOGLE_CLIENT_SECRET=ask   AUTHENTIK_DISCORD_CLIENT_ID=ask AUTHENTIK_DISCORD_CLIENT_SECRET=ask
```

🔄 **Rotate** (the client IDs stay the same):
1. Make a new secret in each provider's console. Discord's reset ends the old secret at once, so its login is down until
   step 3.
2. `scripts/rotate-secret.sh write login github google discord`, or only the ones you're changing. It tests each secret with its
   provider. PR and merge.
3. `scripts/rotate-secret.sh apply login`. It restarts Authentik and checks that its database has the new secrets.
4. Sign in with each provider, then delete the old GitHub and Google secrets in their consoles.

</details>

### 🚨 Authentik alerts webhook

<details>
<summary><code>apps/prod/authentik/authentik-alerts-webhook.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `authentik-alerts-webhook` in `authentik`, key `AUTHENTIK_ALERTS_WEBHOOK`, as env on the server and worker (`global.envFrom`) |
| Used by | `apps/base/authentik/blueprints/hardening.yaml` (the `homelab-alerts-discord` transport, `!Env` + `/slack`) |
| Source | Discord, the ops server: the `#security` channel → Edit Channel → Integrations → Webhooks → New Webhook → Copy Webhook URL. Its own webhook, not a copy of Alertmanager's, so a flood of failed logins on the public host can't bury the alerts |
| Created | 29 Oct 2026 (M5.5 PR 4a), as a copy of the Alertmanager webhook; its own `#security` webhook since 28 Dec 2026 |

```bash
scripts/sops-secret.sh apps/prod/authentik/authentik-alerts-webhook.sops.yaml authentik-alerts-webhook authentik \
  AUTHENTIK_ALERTS_WEBHOOK=ask     # paste the webhook URL, without /slack
```

🔄 **Rotate** (new first, so alerts never have a gap):
1. Make a new webhook in the channel.
2. `scripts/rotate-secret.sh write webhook security`, then PR and merge.
3. `scripts/rotate-secret.sh apply webhook security`.
4. Check that a failed login (a wrong password on the login page) posts to the channel.
5. Delete the old webhook in Discord, which revokes it. When it leaked, do this at once, before step 1.

</details>

### 📈 Grafana OIDC client secret

<details>
<summary><code>apps/prod/monitoring/grafana-oidc.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `grafana-oidc` in `monitoring`, key `GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET`, as env on Grafana (`grafana.envFromSecret`) |
| Used by | Grafana's "Sign in with Authentik" (`auth.generic_oauth` in `apps/base/monitoring/helmrelease.yaml`) |
| Source | copied from [`authentik-grafana-oidc`](#-authentik-grafana-oidc-client). The two must match |
| Created | 28 Oct 2026 (M5 PR 6) |

```bash
scripts/sops-secret.sh apps/prod/monitoring/grafana-oidc.sops.yaml grafana-oidc monitoring \
  GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET=sops:apps/prod/authentik/authentik-grafana-oidc.sops.yaml:AUTHENTIK_GRAFANA_CLIENT_SECRET
```

🔄 **Rotate:** with the Authentik file, as in [its section](#-authentik-grafana-oidc-client).

</details>

### 📈 Grafana admin

<details>
<summary><code>apps/prod/monitoring/grafana-admin.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `grafana-admin` in `monitoring`, keys `admin-user` and `admin-password` (`grafana.admin.existingSecret`) |
| Used by | Grafana's local admin: the break-glass login when Authentik is down. Grafana skips its login page, so sign in at `https://grafana.home.green-tech-hub.com/login?disableAutoLogin=true` ([M5_WORKLOADS.md › Grafana break-glass login](M5_WORKLOADS.md#-grafana-break-glass-login)) |
| Source | `admin-user` typed in (`admin`); `admin-password` generated, read it back with `sops -d` when needed |
| Created | 28 Oct 2026 (M5 PR 6) |

```bash
scripts/sops-secret.sh apps/prod/monitoring/grafana-admin.sops.yaml grafana-admin monitoring \
  admin-user=ask admin-password=gen:40      # type admin at the prompt
```

To read the password (needs the private key):

```bash
sops -d --extract '["data"]["admin-password"]' apps/prod/monitoring/grafana-admin.sops.yaml | base64 -d
```

🔄 **Rotate:**
1. `scripts/rotate-secret.sh write grafana_admin`, then PR and merge.
2. `scripts/rotate-secret.sh apply grafana_admin`. Grafana saves the admin password in its database only on the first start, so this
   resets it in the running pod and signs in with it.

</details>

### 🚨 Alertmanager Discord webhook

<details>
<summary><code>apps/prod/monitoring/alertmanager-discord.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `alertmanager-discord` in `monitoring`, key `url`. Mounted at `/etc/alertmanager/secrets/alertmanager-discord/url` (`alertmanagerSpec.secrets`) |
| Used by | Alertmanager's `discord` receiver (`webhook_url_file`) |
| Source | Discord, the ops server: the `#alerts` channel → Edit Channel → Integrations → Webhooks → New Webhook → Copy Webhook URL |
| Created | 28 Oct 2026 (M5 PR 6); moved to the ops server's `#alerts` on 28 Dec 2026 |

```bash
scripts/sops-secret.sh apps/prod/monitoring/alertmanager-discord.sops.yaml alertmanager-discord monitoring \
  url=ask      # paste the webhook URL
```

🔄 **Rotate** (new first, so alerts never have a gap):
1. Make a new webhook in the channel.
2. `scripts/rotate-secret.sh write webhook alerts`, then PR and merge.
3. `scripts/rotate-secret.sh apply webhook alerts`.
4. Check that an alert arrives: HomeLab `ansible-playbook playbooks/alert_test.yml`.
5. Delete the old webhook in Discord, which revokes it. When it leaked, do this at once, before step 1.

</details>

### 💓 Alertmanager heartbeat URL

<details>
<summary><code>apps/prod/monitoring/alertmanager-heartbeat.sops.yaml</code></summary>

| | |
|---|---|
| Secret | `alertmanager-heartbeat` in `monitoring`, key `url`. Mounted at `/etc/alertmanager/secrets/alertmanager-heartbeat/url` (`alertmanagerSpec.secrets`) |
| Used by | Alertmanager's `heartbeat` receiver (`url_file`): the [silence alarm](M5_WORKLOADS.md#-silence-alarm) |
| Source | Healthchecks.io → the `homelab-watchdog` check (period 5 minutes, grace 10 minutes, email on) → its ping URL |
| Created | 31 Dec 2026 |

```bash
scripts/sops-secret.sh apps/prod/monitoring/alertmanager-heartbeat.sops.yaml alertmanager-heartbeat monitoring \
  url=ask      # paste the ping URL
```

Anyone with the URL can send pings, which would hide an outage. It gives no access to the cluster.

🔄 **Rotate:**
1. Make a new check on Healthchecks.io with the same settings.
2. Run the command above, then PR and merge. Alertmanager picks the new file up by itself, within a few minutes.
3. When the new check is green, delete the old one, which revokes its URL.

</details>

---

## 🗓️ Rotation register

One row per credential. **Owner** is who rotates it: the repository owner for every row. Fill in **Last rotated**
and **Expiry** (`TBD` until then) when you rotate a credential or learn its expiry, in the same PR as the change.
The procedure is the 🔄 **Rotate** step of its inventory entry.

**Every** is how often to replace it: `N months`, or `If exposed` for one that's replaced only then. On Mondays at 09:00, the
`rotation-reminder` CronJob reads this register and HomeLab's, and posts to `#deploys` what is overdue or due within 30 days. `TBD`
counts as due now. Dating the row clears it. The CronJob fails, and `KubeJobFailed` alerts, on a row it can't read, so
keep to those forms and to dates like `30 Dec 2026`. Its test post is in
[`rotation-reminder.yaml`](../infrastructure/configs/flux-notifications/rotation-reminder.yaml).

The SSH keys, Tailscale clients, age keys and node alert webhooks are in
[HomeLab's register](https://github.com/GreenMachine582/HomeLab/blob/main/docs/SECRETS_ROTATION.md#️-rotation-register).

| Credential | Owner · system | Stored in | Last rotated | Expiry | Rotation procedure | Every |
|---|---|---|---|---|---|---|
| Cloudflare API token | Owner · Cloudflare | `cloudflare-api-token.sops.yaml` | 30 Dec 2026 | 30 Dec 2027 | [Rotate](#️-cloudflare-api-token) | 12 months |
| cloudflared tunnel credentials | Owner · Cloudflare | `tunnel-credentials.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-cloudflared-tunnel-credentials) | 12 months |
| Flux Discord webhook (`#deploys`) | Owner · Discord | `discord-webhook.sops.yaml` | 28 Dec 2026 | None | [Rotate](#-discord-webhook) | 12 months |
| Patch reminder webhook (`#deploys`) | Owner · Discord | `patch-reminder-webhook.sops.yaml` | 28 Dec 2026 | None | [Rotate](#-patch-reminder-webhook) | 12 months |
| Postgres superuser password | Owner · Postgres (in-cluster) | `postgres-superuser.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-postgres-superuser) | 12 months |
| Postgres app passwords (one per app) | Owner · Postgres (in-cluster) | `postgres-app-passwords.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-postgres-app-passwords) | 12 months |
| `AUTHENTIK_SECRET_KEY` | Owner · Authentik | `authentik-secrets.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-secrets) | 12 months |
| `AUTHENTIK_POSTGRESQL__PASSWORD` | Owner · Authentik, Postgres | `authentik-secrets.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-secrets) | 12 months |
| `AUTHENTIK_BOOTSTRAP_PASSWORD` (`akadmin`) | Owner · Authentik | `authentik-secrets.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-secrets) | 12 months |
| Authentik Grafana OIDC client secret | Owner · Authentik | `authentik-grafana-oidc.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-grafana-oidc-client) | 12 months |
| Grafana OIDC client secret (copy) | Owner · Grafana, Authentik | `grafana-oidc.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-grafana-oidc-client-secret) | 12 months |
| Grafana local admin password | Owner · Grafana | `grafana-admin.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-grafana-admin) | 12 months |
| Alertmanager Discord webhook (`#alerts`) | Owner · Discord | `alertmanager-discord.sops.yaml` | 28 Dec 2026 | None | [Rotate](#-alertmanager-discord-webhook) | 12 months |
| Alertmanager heartbeat URL | Owner · Healthchecks.io | `alertmanager-heartbeat.sops.yaml` | 31 Dec 2026 | None | [Rotate](#-alertmanager-heartbeat-url) | If exposed |
| Authentik alerts webhook (`#security`) | Owner · Discord, Authentik | `authentik-alerts-webhook.sops.yaml` | 28 Dec 2026 | None | [Rotate](#-authentik-alerts-webhook) | 12 months |
| GitHub OAuth app client ID and secret | Owner · GitHub | `authentik-social-sources.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-social-login-sources) | 12 months |
| Google OAuth client ID and secret | Owner · Google Cloud | `authentik-social-sources.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-social-login-sources) | 12 months |
| Discord OAuth app client ID and secret | Owner · Discord | `authentik-social-sources.sops.yaml` | 30 Dec 2026 | None | [Rotate](#-authentik-social-login-sources) | 12 months |
