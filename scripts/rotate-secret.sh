#!/usr/bin/env bash
# scripts/rotate-secret.sh
#
# Replaces the login, database, Grafana admin and webhook secrets. Run in WSL.
# The steps around it are in docs/SECRETS.md. The Cloudflare token and tunnel
# have their own scripts.
#
#   scripts/rotate-secret.sh write login [github] [google] [discord] [grafana]
#   scripts/rotate-secret.sh write database | grafana_admin
#   scripts/rotate-secret.sh write webhook deploys|patch|alerts|security
#   scripts/rotate-secret.sh live  database       just before the merge
#   scripts/rotate-secret.sh undo  database       only if the merge is called off
#   scripts/rotate-secret.sh apply login | database | grafana_admin
#   scripts/rotate-secret.sh apply webhook deploys|patch|alerts|security
#
# write runs from the root of the branch's Windows worktree and changes nothing
# live; commit from Windows. apply runs after the merge, from that folder or a
# clone on main. All of them can be run again after a failure.
#
# Values travel on stdin or in a private temp directory, removed on exit. They
# are never on a command line or printed.

set -euo pipefail

register=docs/SECRETS.md
social=apps/prod/authentik/authentik-social-sources.sops.yaml
oidc=apps/prod/authentik/authentik-grafana-oidc.sops.yaml
oidc_copy=apps/prod/monitoring/grafana-oidc.sops.yaml
superuser=apps/prod/postgres/postgres-superuser.sops.yaml
app_passwords=apps/prod/postgres/postgres-app-passwords.sops.yaml
authentik=apps/prod/authentik/authentik-secrets.sops.yaml
grafana_admin=apps/prod/monitoring/grafana-admin.sops.yaml
job=apps/base/postgres/app-databases-job.yaml

die() { echo "rotate-secret: $*" >&2; exit 1; }
usage() { sed -n '8,14s/^# *//p' "$0" >&2; exit 2; }

(( $# >= 2 )) || usage
command=$1 name=$2
shift 2
[[ -f .sops.yaml && -f $register ]] || die "run from the root of the repo"
for tool in kubectl sops python3 curl; do
  command -v "$tool" >/dev/null || die "$tool isn't installed (HomeLab controller.yml -K installs it)"
done

tmp=$(mktemp -d)
chmod 700 "$tmp"
forward=""
cleanup() {
  [[ -z $forward ]] || kill "$forward" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

# ── the files ─────────────────────────────────────────────────────────────────
# value FILE KEY: one decrypted value.
value() {
  sops -d --extract "[\"data\"][\"$2\"]" "$1" >"$tmp/b64" || die "couldn't read $2 from $1"
  base64 -d "$tmp/b64"
}
keys() { awk '/^data:/{d=1;next} /^[^ ]/{d=0} d{sub(/:.*/,""); gsub(/[ \r]/,""); print}' "$1"; }

# encrypt FILE SECRET NAMESPACE KEY=SOURCE...
encrypt() { scripts/sops-secret.sh "$@" <<<y || die "$1 wasn't written. Run the same command again."; }

# dated ROW...: today's date in the register for each credential.
dated() {
  python3 - "$register" "$@" <<'PY' || die "the values are encrypted, but date these in $register by hand: $*"
import datetime
import re
import sys

path, *rows = sys.argv[1:]
today = datetime.date.today()
text = open(path, encoding="utf-8", newline="").read()
# Only the register: the inventory above it has tables with the same names.
head, mark, table = text.rpartition("Rotation register")
for row in rows:
    table, found = re.subn(
        r"(?m)^(\| " + re.escape(row) + r" \|[^|\n]*\|[^|\n]*\|)[^|\n]*\|[^|\n]*\|",
        lambda m: f"{m[1]} {today.day} {today:%b %Y} | None |",
        table,
    )
    if found != 1:
        sys.exit(f"{path}: {found} rows for {row}, not 1")
open(path, "w", encoding="utf-8", newline="").write(head + mark + table)
PY
}

webhook() {
  case ${1:-} in
    deploys) file=infrastructure/configs/flux-notifications/discord-webhook.sops.yaml
      secret=discord-webhook namespace=flux-system key=address row='Flux Discord webhook (`#deploys`)' ;;
    patch) file=infrastructure/configs/flux-notifications/patch-reminder-webhook.sops.yaml
      secret=patch-reminder-webhook namespace=flux-system key=address row='Patch reminder webhook (`#deploys`)' ;;
    alerts) file=apps/prod/monitoring/alertmanager-discord.sops.yaml
      secret=alertmanager-discord namespace=monitoring key=url row='Alertmanager Discord webhook (`#alerts`)' ;;
    security) file=apps/prod/authentik/authentik-alerts-webhook.sops.yaml
      secret=authentik-alerts-webhook namespace=authentik key=AUTHENTIK_ALERTS_WEBHOOK
      row='Authentik alerts webhook (`#security`)' ;;
    *) usage ;;
  esac
}

# ── write ─────────────────────────────────────────────────────────────────────
# try_client PROVIDER ID SECRET: asks for a token with a made-up code. The
# provider checks the client first, so the error says whether it knows it.
try_client() {
  local url answer
  case $1 in
    github) url=https://github.com/login/oauth/access_token ;;
    google) url=https://oauth2.googleapis.com/token ;;
    discord) url=https://discord.com/api/oauth2/token ;;
  esac
  answer=$(printf 'data-urlencode = "%s"\n' grant_type=authorization_code code=rotate-secret-test \
    "client_id=$2" "client_secret=$3" "redirect_uri=https://auth.green-tech-hub.com/source/oauth/callback/$1/" |
    curl -sS -m 20 -K - -H 'Accept: application/json' "$url") || answer=""
  answer=$(python3 -c 'import json, sys
try:
    print(json.load(sys.stdin)["error"])
except (ValueError, KeyError, TypeError):
    pass' <<<"$answer")
  case $answer in
    invalid_client | incorrect_client_credentials | unauthorized_client | "Not Found")
      die "$1 doesn't accept that secret ($answer). Nothing was written." ;;
    bad_verification_code | invalid_grant) echo "$1: the new secret works." ;;
    *) echo "$1: couldn't test the secret (${answer:-no answer}). Check that login after the merge." ;;
  esac
}

write_login() {
  local providers=("$@") provider upper secret args=() rows=() social_changed="" grafana=""
  (( ${#providers[@]} )) || providers=(github google discord grafana)
  declare -A new=()
  for provider in "${providers[@]}"; do
    case $provider in
      grafana) grafana=1; continue ;;
      github) rows+=("GitHub OAuth app client ID and secret") ;;
      google) rows+=("Google OAuth client ID and secret") ;;
      discord) rows+=("Discord OAuth app client ID and secret") ;;
      *) usage ;;
    esac
    [[ -z ${new[$provider]:-} ]] || die "$provider is there twice"
    upper=${provider^^}
    IFS= read -rsp "$provider, new client secret (hidden): " secret
    echo
    # Also keeps quotes and backslashes out of curl's config.
    [[ $secret =~ ^[A-Za-z0-9._~-]{16,}$ ]] || die "that doesn't look like a client secret. Nothing was written."
    [[ $secret != "$(value "$social" "AUTHENTIK_${upper}_CLIENT_SECRET")" ]] ||
      die "$provider: that's the secret already in the file. Nothing was written."
    try_client "$provider" "$(value "$social" "AUTHENTIK_${upper}_CLIENT_ID")" "$secret"
    printf '%s' "$secret" >"$tmp/$provider"
    new[$provider]=1 social_changed=1
  done

  if [[ -n $social_changed ]]; then
    for provider in github google discord; do
      upper=${provider^^}
      args+=("AUTHENTIK_${upper}_CLIENT_ID=sops:$social:AUTHENTIK_${upper}_CLIENT_ID")
      if [[ -n ${new[$provider]:-} ]]; then
        args+=("AUTHENTIK_${upper}_CLIENT_SECRET=file:$tmp/$provider")
      else
        args+=("AUTHENTIK_${upper}_CLIENT_SECRET=sops:$social:AUTHENTIK_${upper}_CLIENT_SECRET")
      fi
    done
    encrypt "$social" authentik-social-sources authentik "${args[@]}"
  fi
  if [[ -n $grafana ]]; then
    encrypt "$oidc" authentik-grafana-oidc authentik AUTHENTIK_GRAFANA_CLIENT_SECRET=gen:64
    encrypt "$oidc_copy" grafana-oidc monitoring \
      "GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET=sops:$oidc:AUTHENTIK_GRAFANA_CLIENT_SECRET"
    rows+=("Authentik Grafana OIDC client secret" "Grafana OIDC client secret (copy)")
  fi
  dated "${rows[@]}"
}

write_database() {
  local first second app args=()
  IFS= read -rsp "akadmin, new password (hidden): " first
  echo
  IFS= read -rsp "akadmin, the same again: " second
  echo
  [[ $first == "$second" ]] || die "the two differ. Nothing was written."
  (( ${#first} >= 16 )) || die "use at least 16 characters. Nothing was written."
  [[ $first != "$(value "$authentik" AUTHENTIK_BOOTSTRAP_PASSWORD)" ]] ||
    die "that's the password already in the file. Nothing was written."
  printf '%s' "$first" >"$tmp/akadmin"

  encrypt "$superuser" postgres-superuser postgres password=gen
  # Only Authentik's: another app's copy lives in that app's own secret.
  while read -r app; do
    if [[ $app == authentik ]]; then args+=(authentik=gen); else args+=("$app=sops:$app_passwords:$app"); fi
  done < <(keys "$app_passwords")
  encrypt "$app_passwords" postgres-app-passwords postgres "${args[@]}"
  encrypt "$authentik" authentik-secrets authentik AUTHENTIK_SECRET_KEY=gen:60 \
    "AUTHENTIK_POSTGRESQL__PASSWORD=sops:$app_passwords:authentik" \
    "AUTHENTIK_BOOTSTRAP_PASSWORD=file:$tmp/akadmin" \
    "AUTHENTIK_BOOTSTRAP_EMAIL=sops:$authentik:AUTHENTIK_BOOTSTRAP_EMAIL"
  python3 - "$job" <<'PY' || die "bump homelab/run in $job by hand"
import re
import sys

path = sys.argv[1]
text = open(path, encoding="utf-8", newline="").read()
text, found = re.subn(r'(homelab/run: ")(\d+)"', lambda m: f'{m[1]}{int(m[2]) + 1}"', text)
if found != 1:
    sys.exit(f"{path}: {found} homelab/run annotations, not 1")
open(path, "w", encoding="utf-8", newline="").write(text)
PY
  dated "Postgres superuser password" "Postgres app passwords (one per app)" '`AUTHENTIK_SECRET_KEY`' \
    '`AUTHENTIK_POSTGRESQL__PASSWORD`' '`AUTHENTIK_BOOTSTRAP_PASSWORD` (`akadmin`)'
  echo "Just before merging, run: scripts/rotate-secret.sh live database"
}

write_grafana_admin() {
  encrypt "$grafana_admin" grafana-admin monitoring \
    "admin-user=sops:$grafana_admin:admin-user" admin-password=gen:40
  dated "Grafana local admin password"
}

write_webhook() {
  local url status
  webhook "$@"
  IFS= read -rsp "$1, new webhook URL (hidden): " url
  echo
  [[ $url =~ ^https://((ptb|canary)\.)?discord(app)?\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$ ]] ||
    die "that isn't a Discord webhook URL. Nothing was written."
  [[ $url != "$(value "$file" "$key")" ]] || die "that's the webhook already in the file. Nothing was written."
  # Reading a webhook posts nothing.
  status=$(printf 'url = "%s"\n' "$url" | curl -sS -m 20 -K - -o /dev/null -w '%{http_code}') || status="no answer"
  [[ $status == 200 ]] || die "Discord didn't accept that webhook ($status). Nothing was written."
  printf '%s' "$url" >"$tmp/url"
  encrypt "$file" "$secret" "$namespace" "$key=file:$tmp/url"
  dated "$row"
}

# ── the cluster ───────────────────────────────────────────────────────────────
# until_ok TRIES COMMAND...: tries it until it succeeds.
until_ok() {
  local tries=$1 n
  shift
  for (( n = 0; n < tries; n++ )); do
    "$@" && return 0
    sleep "${POLL:-5}"
  done
  return 1
}

# deployed FILE SECRET NAMESPACE: the cluster's secret holds this file's values.
deployed() {
  sops -d --output-type json "$1" >"$tmp/want" || die "couldn't decrypt $1"
  kubectl -n "$3" get secret "$2" -o json >"$tmp/have" || return 1
  python3 -c 'import json, sys
want, have = (json.load(open(p)).get("data") for p in sys.argv[1:])
sys.exit(not want or want != have)' "$tmp/want" "$tmp/have"
}

flux_sync() {
  echo "Waiting for Flux to deploy the merge (up to 15 minutes)..."
  flux reconcile kustomization "$1" --with-source --timeout="${FLUX_TIMEOUT:-1m}" >/dev/null 2>&1 || true
}
wait_deployed() {
  until_ok "${DEPLOY_TRIES:-180}" deployed "$@" ||
    die "the cluster doesn't have $1 yet. Is the PR merged, and this folder up to date? Nothing was restarted."
}

restart() {
  local namespace=$1 what
  shift
  for what in "$@"; do kubectl -n "$namespace" rollout restart "$what" >/dev/null; done
  for what in "$@"; do
    echo "Restarting $what..."
    kubectl -n "$namespace" rollout status "$what" --timeout=10m >/dev/null || die "$what didn't come back"
  done
}
restart_authentik() { restart authentik deploy/authentik-server deploy/authentik-worker; }

# psql_pod DATABASE: SQL on stdin. Local connections in the pod are trusted.
psql_pod() { kubectl -n postgres exec -i postgres-0 -- psql -X -U postgres -d "$1" -v ON_ERROR_STOP=1 -qAt; }

# in_authentik VALUE COLUMN TABLE CONDITION: Authentik's database has VALUE.
# Only hashes are compared, so nothing secret comes back.
in_authentik() {
  local want have
  want=$(printf '%s' "$1" | sha256sum | cut -d' ' -f1)
  have=$(psql_pod authentik <<<"SELECT encode(sha256(convert_to($2, 'UTF8')), 'hex') FROM $3 WHERE $4") || return 1
  [[ $have == "$want" ]]
}
blueprint() {
  local what=$1 file=$2
  shift 2
  until_ok "${BLUEPRINT_TRIES:-60}" in_authentik "$@" ||
    die "Authentik still has the old $what. Apply it by hand, then run this again:
  kubectl -n authentik exec deploy/authentik-worker -- ak apply_blueprint mounted/cm-authentik-blueprints/$file"
  echo "Authentik has the new $what."
}

# login_works ROLE DATABASE PASSWORD: over the pod's own address, because
# Postgres asks for no password on the socket or 127.0.0.1.
login_works() {
  printf '%s\n' "$3" | kubectl -n postgres exec -i postgres-0 -- sh -c \
    'IFS= read -r PGPASSWORD; export PGPASSWORD; role=$1 db=$2; set -- $(hostname -i)
     exec psql -X -h "$1" -U "$role" -d "$db" -Atc "SELECT 1"' sh "$1" "$2" >/dev/null 2>&1
}
set_superuser() {
  [[ $1 =~ ^[A-Za-z0-9]+$ ]] || die "the password has unexpected characters. Nothing was changed."
  printf "ALTER ROLE postgres PASSWORD '%s'\n" "$1" | psql_pod postgres || die "couldn't change the password"
  login_works postgres postgres "$1" || die "the password was changed, but a login with it fails. Run this again."
}

job_state() {
  kubectl -n postgres get job "$1" \
    -o 'jsonpath={range .status.conditions[?(@.status=="True")]}{.type}{" "}{end}' 2>/dev/null || true
}
job_ended() { state=$(job_state "$1"); [[ $state == *Complete* || $state == *Failed* ]]; }
dump() {
  local dump_job state=""
  dump_job="rotate-dump-$(date +%s)"
  echo "Taking a database dump..."
  kubectl -n postgres create job "$dump_job" --from=cronjob/pg-dump >/dev/null || die "couldn't start a dump"
  until_ok "${DUMP_TRIES:-120}" job_ended "$dump_job" || true
  [[ $state == *Complete* ]] || die "the dump didn't finish: kubectl -n postgres logs job/$dump_job"
  kubectl -n postgres delete job "$dump_job" >/dev/null || true
}

live_database() {
  local password
  password=$(value "$superuser" password)
  kubectl -n postgres get pod postgres-0 >/dev/null || die "can't reach Postgres"
  if login_works postgres postgres "$password"; then
    echo "OK: Postgres already has this folder's superuser password."
    return
  fi
  if deployed "$superuser" postgres-superuser postgres; then
    # A dump would sign in with the new password, which Postgres doesn't have.
    echo "This is already merged, so there's no dump first."
  else
    dump
  fi
  set_superuser "$password"
  echo "OK: Postgres has the new superuser password. Merge the PR now, then run: scripts/rotate-secret.sh apply database"
}

undo_database() {
  local password
  password=$(kubectl -n postgres get secret postgres-superuser -o 'jsonpath={.data.password}' | base64 -d)
  [[ -n $password ]] || die "no superuser password in the cluster"
  set_superuser "$password"
  echo "OK: Postgres has the cluster's superuser password again."
}

# set_akadmin PASSWORD: Authentik reads the bootstrap password only on its very
# first start, so the file alone changes nothing. Leaves MFA as it is.
set_akadmin() {
  local code out
  read -r -d '' code <<'PY' || true
import sys
from authentik.core.models import User
from authentik.stages.password.models import PasswordDevice

password = sys.stdin.read()
user = User.objects.filter(username="akadmin").first()
if not user:
    print("AKADMIN-ERROR there is no akadmin user")
elif not password:
    print("AKADMIN-ERROR no password arrived")
elif user.check_password(password):
    print("AKADMIN-OK already has the new password")
else:
    PasswordDevice.set_password(user, password)
    user = User.objects.get(pk=user.pk)
    print("AKADMIN-OK has the new password" if user.check_password(password) else "AKADMIN-ERROR it didn't take")
PY
  out=$(printf '%s' "$1" | kubectl -n authentik exec -i deploy/authentik-server -- ak shell -c "$code" 2>&1 |
    grep '^AKADMIN-') || out="AKADMIN-ERROR ak shell printed no result"
  [[ $out == AKADMIN-OK* ]] || die "the databases are done, but akadmin still has its old password: ${out#AKADMIN-ERROR }.
Run this again, or set it by hand: docs/AUTHENTIK.md, Locked out."
  echo "akadmin ${out#AKADMIN-OK }."
}

databases_done() {
  [[ $(kubectl -n postgres get job app-databases \
    -o 'jsonpath={.spec.template.metadata.annotations.homelab/run}' 2>/dev/null) == "$run" ]] && job_ended app-databases
}

# ── apply ─────────────────────────────────────────────────────────────────────
apply_login() {
  local provider
  flux_sync apps
  wait_deployed "$social" authentik-social-sources authentik
  wait_deployed "$oidc" authentik-grafana-oidc authentik
  wait_deployed "$oidc_copy" grafana-oidc monitoring
  restart_authentik
  for provider in github google discord; do
    blueprint "$provider secret" sources.yaml "$(value "$social" "AUTHENTIK_${provider^^}_CLIENT_SECRET")" \
      consumer_secret authentik_sources_oauth_oauthsource "provider_type = '$provider'"
  done
  blueprint "Grafana secret" grafana.yaml "$(value "$oidc" AUTHENTIK_GRAFANA_CLIENT_SECRET)" \
    client_secret authentik_providers_oauth2_oauth2provider "client_id = 'grafana'"
  restart monitoring deploy/kps-grafana
  echo "OK. In a private window, sign in to Grafana and with each provider you changed. Then delete the old secrets."
}

apply_database() {
  local run state=""
  run=$(sed -nE 's/^ *homelab\/run: "([0-9]+)"\r?$/\1/p' "$job")
  [[ -n $run ]] || die "no homelab/run in $job"
  flux_sync apps
  wait_deployed "$superuser" postgres-superuser postgres
  wait_deployed "$app_passwords" postgres-app-passwords postgres
  wait_deployed "$authentik" authentik-secrets authentik
  login_works postgres postgres "$(value "$superuser" password)" ||
    die "Postgres doesn't have the new superuser password. Run: scripts/rotate-secret.sh live database
Then: kubectl -n postgres delete job app-databases --ignore-not-found, and run this again."
  until_ok "${DEPLOY_TRIES:-180}" databases_done || die "the app-databases Job hasn't run yet: kubectl -n postgres get job"
  [[ $state == *Complete* ]] ||
    die "the app-databases Job failed. Run: kubectl -n postgres delete job app-databases, then this again."
  login_works authentik authentik "$(value "$app_passwords" authentik)" || die "Postgres doesn't have Authentik's new password"
  restart_authentik
  set_akadmin "$(value "$authentik" AUTHENTIK_BOOTSTRAP_PASSWORD)"
  dump
  echo "OK: Postgres and Authentik use the new passwords, and a dump works. Everyone is signed out."
  echo "Check that you can sign in as yourself, and as akadmin with the password you typed."
}

grafana_login() {
  [[ $(printf 'user = "%s"\n' "$1" | curl -s -m 5 -K - -o /dev/null -w '%{http_code}' \
    "http://127.0.0.1:${GRAFANA_PORT:-13000}/api/user") == 200 ]]
}
apply_grafana_admin() {
  local user password
  user=$(value "$grafana_admin" admin-user) password=$(value "$grafana_admin" admin-password)
  flux_sync apps
  wait_deployed "$grafana_admin" grafana-admin monitoring
  # Grafana's file sidecars read the password when the pod starts.
  restart monitoring deploy/kps-grafana
  printf '%s' "$password" | kubectl -n monitoring exec -i deploy/kps-grafana -c grafana -- \
    grafana cli admin reset-admin-password --password-from-stdin >/dev/null || die "Grafana didn't take the new password"
  kubectl -n monitoring port-forward deploy/kps-grafana "${GRAFANA_PORT:-13000}:3000" >/dev/null 2>&1 &
  forward=$!
  until_ok 12 grafana_login "$user:$password" || die "Grafana took the new password, but a login with it fails"
  echo "OK: Grafana's admin login works with the new password."
}

apply_webhook() {
  webhook "$@"
  if [[ $namespace == flux-system ]]; then flux_sync infrastructure-configs; else flux_sync apps; fi
  wait_deployed "$file" "$secret" "$namespace"
  case $1 in
    deploys) echo "OK: Flux uses it from now on. Check that the next deploy posts, then delete the old webhook." ;;
    patch) echo "OK: the next reminder uses it. Test it with the FORCE job in patch-reminder.yaml, then delete the old webhook." ;;
    alerts)
      restart monitoring statefulset/alertmanager-kps-alertmanager
      echo "OK. Check it with HomeLab's playbooks/alert_test.yml, then delete the old webhook." ;;
    security)
      restart_authentik
      blueprint "webhook" hardening.yaml "$(value "$file" "$key")/slack" \
        webhook_url authentik_events_notificationtransport "name = 'homelab-alerts-discord'"
      echo "OK. Enter a wrong password to check that it posts, then delete the old webhook." ;;
  esac
}

# Checked here, because a failure inside $(value ...) wouldn't stop the script.
for file in "$social" "$oidc" "$oidc_copy" "$superuser" "$app_passwords" "$authentik" "$grafana_admin"; do
  sops -d "$file" >/dev/null 2>&1 || die "sops can't open $file (is your age key at ~/.config/sops/age/keys.txt?)"
done

case "$command $name" in
  "write login") write_login "$@" ;;
  "write webhook") (( $# == 1 )) || usage; write_webhook "$@" ;;
  "apply webhook") (( $# == 1 )) || usage; apply_webhook "$@" ;;
  "write database" | "write grafana_admin" | "live database" | "undo database" | \
    "apply login" | "apply database" | "apply grafana_admin")
    (( $# == 0 )) || usage
    "${command}_$name" ;;
  *) usage ;;
esac
[[ $command != write ]] || echo "OK: encrypted, and dated in $register. Commit it from Windows. Nothing live has changed."
