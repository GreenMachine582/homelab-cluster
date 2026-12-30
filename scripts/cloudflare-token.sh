#!/usr/bin/env bash
# scripts/cloudflare-token.sh
#
# Replaces the Cloudflare API token cert-manager uses for DNS-01. Run in WSL.
# See docs/SECRETS.md "Cloudflare API token".
#
#   scripts/cloudflare-token.sh write   ask for the new token, test it, encrypt it
#   scripts/cloudflare-token.sh test    after the merge: issue a staging certificate with it
#
# write runs from the root of the branch's Windows worktree; commit from
# Windows. It adds and deletes one TXT record to prove the token can edit DNS.
#
# The token only travels on stdin or in a private temp directory, removed on
# exit. It is never on a command line or printed.

set -euo pipefail

zone=green-tech-hub.com
file=infrastructure/configs/cert-manager/cloudflare-api-token.sops.yaml
register=docs/SECRETS.md
alert=apps/base/monitoring/credential-expiry.yaml
api=https://api.cloudflare.com/client/v4

die() { echo "cloudflare-token: $*" >&2; exit 1; }
[[ -f .sops.yaml && -f $file ]] || die "run from the root of the repo"

tmp=$(mktemp -d)
chmod 700 "$tmp"
cert=""
cleanup() {
  rm -rf "$tmp"
  [[ -z $cert ]] || kubectl -n cert-manager delete certificate/"$cert" secret/"$cert" --ignore-not-found >/dev/null
}
trap cleanup EXIT

# call METHOD PATH [JSON]: the reply goes to $tmp/reply. curl reads the token
# as config on stdin.
call() {
  local body=()
  [[ -z ${3:-} ]] || body=(--data "$3")
  printf 'header = "Authorization: Bearer %s"\n' "$token" |
    curl -sS -K - -X "$1" -H 'Content-Type: application/json' "${body[@]}" -o "$tmp/reply" "$api/$2"
}
# get EXPRESSION: a value out of the reply, as r. Nothing if it isn't there.
get() {
  python3 - "$tmp/reply" "$1" <<'PY'
import json
import sys

r = json.load(open(sys.argv[1]))
try:
    value = eval(sys.argv[2], {"r": r, "len": len})
except (KeyError, IndexError, TypeError):
    value = None
print("" if value is None else value)
PY
}
ok() { [[ $(get 'r["success"]') == True ]]; }

write() {
  local token status expires zones zone_id record
  command -v sops >/dev/null || die "sops isn't installed"
  IFS= read -rsp "New Cloudflare API token (hidden): " token
  echo
  [[ $token =~ ^[A-Za-z0-9_-]{30,}$ ]] || die "that doesn't look like an API token. Nothing was written."
  [[ $token != "$(sops -d --extract '["data"]["api-token"]' "$file" | base64 -d)" ]] ||
    die "that's the token already in the file. Nothing was written."

  call GET user/tokens/verify
  status=$(get 'r["result"]["status"]')
  ok && [[ $status == active ]] || die "Cloudflare doesn't accept it (${status:-invalid}). Nothing was written."
  expires=$(get 'r["result"]["expires_on"][:10]')
  [[ -n $expires ]] || die "it has no expiry date. Set a TTL on the token. Nothing was written."

  call GET zones
  zones=$(get 'len(r["result"])') zone_id=$(get 'r["result"][0]["id"]')
  ok && [[ $zones == 1 && $(get 'r["result"][0]["name"]') == "$zone" ]] ||
    die "it can read ${zones:-0} zones. It needs Zone Read on $zone only. Nothing was written."

  call POST "zones/$zone_id/dns_records" \
    "{\"type\":\"TXT\",\"name\":\"_token-test.$zone\",\"content\":\"\\\"token test\\\"\",\"ttl\":60}"
  ok || die "it can't edit DNS on $zone. It needs DNS Edit. Nothing was written."
  record=$(get 'r["result"]["id"]')
  call DELETE "zones/$zone_id/dns_records/$record"
  ok || echo "Couldn't delete the test record: remove TXT _token-test.$zone in the dashboard." >&2
  echo "The token works: it reads one zone, edits its DNS and expires on $expires."

  printf '%s' "$token" >"$tmp/token"
  scripts/sops-secret.sh "$file" cloudflare-api-token cert-manager "api-token=file:$tmp/token" <<<y

  python3 - "$register" "$alert" "$expires" <<'PY'
import datetime
import re
import sys

register, alert, expires = sys.argv[1:]
expires = datetime.date.fromisoformat(expires)
epoch = int(datetime.datetime(expires.year, expires.month, expires.day, tzinfo=datetime.timezone.utc).timestamp())


def day(d):
    return f"{d.day} {d:%b %Y}"


def change(path, pattern, repl):
    text = open(path, encoding="utf-8", newline="").read()
    text, found = re.subn(pattern, repl, text)
    if found != 1:
        sys.exit(f"The token is encrypted, but set its expiry in {path} by hand: found {found} places, not 1.")
    return path, text


files = [
    change(
        register,
        r"(?m)^(\| Cloudflare API token \|[^|]*\|[^|]*\|)[^|]*\|[^|]*\|",
        lambda m: f"{m[1]} {day(datetime.date.today())} | {day(expires)} |",
    ),
    change(
        alert,
        r"(?s)(alert: CloudflareTokenExpiring\s+expr: vector\()\d+(\).*?# expires )[\d-]+(.*?it expires on )[\d-]+",
        lambda m: f"{m[1]}{epoch}{m[2]}{expires}{m[3]}{expires}",
    ),
]
for path, text in files:
    open(path, "w", encoding="utf-8", newline="").write(text)
PY
  echo "OK: the token is encrypted, and its expiry is in the register and the alert."
}

# A Ready ClusterIssuer doesn't prove the token works: it only registers an
# account. The name is new each time, because Let's Encrypt remembers a
# validated name and would skip the DNS check.
test_cluster() {
  local name want have
  want=$(sops -d --extract '["data"]["api-token"]' "$file")
  have=$(kubectl -n cert-manager get secret cloudflare-api-token -o 'jsonpath={.data.api-token}')
  [[ -n $want && $want == "$have" ]] ||
    die "the cluster doesn't have this file's token yet. Pull main, or wait for Flux: flux reconcile kustomization infrastructure-configs --with-source"
  echo "The cluster has the token from this file. Issuing a staging certificate (a few minutes)..."
  name="token-test-$(date +%Y%m%d%H%M%S)"
  cert=$name
  kubectl apply -f - >/dev/null <<YAML
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: $name
  namespace: cert-manager
spec:
  secretName: $name
  dnsNames: ["$name.$zone"]
  issuerRef: {group: cert-manager.io, kind: ClusterIssuer, name: letsencrypt-staging}
YAML
  if ! kubectl -n cert-manager wait --for=condition=Ready "certificate/$name" --timeout="${CERT_TIMEOUT:-10m}" >/dev/null; then
    kubectl -n cert-manager get challenges -o 'custom-columns=STATE:.status.state,REASON:.status.reason' >&2 || true
    die "no certificate. Keep the old token in Cloudflare."
  fi
  echo "OK: the certificate was issued. The old token can be deleted in Cloudflare."
}

case ${1:-} in
  write) write ;;
  test) test_cluster ;;
  *) sed -n '7,8s/^# *//p' "$0"; exit 2 ;;
esac
