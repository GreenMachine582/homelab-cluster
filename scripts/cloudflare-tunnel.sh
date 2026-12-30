#!/usr/bin/env bash
# scripts/cloudflare-tunnel.sh
#
# Replaces the cloudflared tunnel, and so its credentials. Run in WSL.
# See docs/SECRETS.md "cloudflared tunnel credentials".
#
#   scripts/cloudflare-tunnel.sh create NAME   make the tunnel and put it in this branch
#   scripts/cloudflare-tunnel.sh switch NAME   right after the merge: move the public DNS to it
#
# Both run from the root of the branch's Windows worktree; commit from Windows.
# create changes no DNS. Neither deletes the old tunnel: until that's done by
# hand, going back is a revert plus "tunnel route dns" to the old name.
#
# The credentials stay in ~/.cloudflared/NAME.json and the encrypted file. They
# are never on a command line or printed.

set -euo pipefail

dir=infrastructure/configs/cloudflared
register=docs/SECRETS.md
setup=docs/CLOUDFLARE.md

die() { echo "cloudflare-tunnel: $*" >&2; exit 1; }
usage() { sed -n '6,7s/^# *//p' "$0"; exit 2; }

(( $# == 2 )) || usage
command=$1 name=$2
[[ $name =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "'$name' isn't a valid tunnel name"
[[ -f .sops.yaml && -f $dir/configmap.yaml ]] || die "run from the root of the repo"
[[ -f ~/.cloudflared/cert.pem ]] || die "no ~/.cloudflared/cert.pem: run cloudflared tunnel login"
for tool in cloudflared kubectl sops python3 curl; do
  command -v "$tool" >/dev/null || die "$tool isn't installed (HomeLab controller.yml -K installs it)"
done

config_id=$(sed -nE 's/^ *tunnel: ([0-9a-f-]{36})\r?$/\1/p' "$dir/configmap.yaml")
[[ -n $config_id ]] || die "no tunnel ID in $dir/configmap.yaml"

# The ID of the live tunnel called $name, or nothing.
list=$(cloudflared tunnel list --name "$name" --output json) || die "couldn't list the tunnels"
live_id=$(python3 -c 'import json, sys; print(*[t["id"] for t in json.load(sys.stdin) or []])' <<<"$list")

create() {
  local cred=~/.cloudflared/$name.json id
  if [[ -z $live_id ]]; then
    [[ ! -e $cred ]] || die "$cred exists, but the tunnel doesn't. Move the file away first."
    (umask 077; cloudflared tunnel create --credentials-file "$cred" "$name" >/dev/null) || die "couldn't create $name"
  elif [[ $live_id == "$config_id" ]]; then
    die "this branch already uses $name"
  elif [[ -f $cred ]]; then
    echo "$name exists and its credentials are here: carrying on with it."
  else
    die "a tunnel called $name already exists. Pick another name."
  fi
  chmod 600 "$cred"
  id=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["TunnelID"])' "$cred")
  [[ $id =~ ^[0-9a-f-]{36}$ && ( -z $live_id || $id == "$live_id" ) ]] || die "$cred isn't for $name"

  scripts/sops-secret.sh "$dir/tunnel-credentials.sops.yaml" cloudflared-tunnel-credentials cloudflared \
    "credentials.json=file:$cred" <<<y || die "not encrypted. Run the same command again to carry on with $name."

  python3 - "$config_id" "$id" "$dir" "$register" "$setup" <<'PY' ||
import datetime
import re
import sys

old, new, folder, register, setup = sys.argv[1:]
today = datetime.date.today()


def read(path):
    return open(path, encoding="utf-8", newline="").read()


def once(text, pattern, repl, what):
    text, found = re.subn(pattern, repl, text)
    if found != 1:
        sys.exit(f"{what}: expected one match, found {found}")
    return text


# Work everything out before writing anything.
files = {
    f"{folder}/configmap.yaml": once(read(f"{folder}/configmap.yaml"), rf"(tunnel: ){old}", rf"\g<1>{new}", "tunnel"),
    f"{folder}/deployment.yaml": once(
        read(f"{folder}/deployment.yaml"),
        r'(homelab/config-rev: ")(\d+)"',
        lambda m: f'{m[1]}{int(m[2]) + 1}"',
        "homelab/config-rev",
    ),
    register: once(
        read(register),
        r"(?m)^(\| cloudflared tunnel credentials \|[^|]*\|[^|]*\|)[^|]*\|[^|]*\|",
        lambda m: f"{m[1]} {today.day} {today:%b %Y} | None |",
        "register row",
    ),
    setup: read(setup).replace(old, new),
}
for path, text in files.items():
    open(path, "w", encoding="utf-8", newline="").write(text)
PY
    die "the credentials are encrypted, but the other files weren't changed. Run the same command again."
  echo "OK: $name is in this branch. Nothing public has changed yet."
}

switch() {
  local hosts host rev live tries code failed=()
  [[ -n $live_id && $live_id == "$config_id" ]] || die "this folder's configmap.yaml isn't for $name. Run create first."
  mapfile -t hosts < <(sed -nE 's/^ *- hostname: ([a-z0-9.-]+)\r?$/\1/p' "$dir/configmap.yaml")
  (( ${#hosts[@]} )) || die "no hostnames in $dir/configmap.yaml"
  rev=$(sed -nE 's/^ *homelab\/config-rev: "([0-9]+)"\r?$/\1/p' "$dir/deployment.yaml")

  echo "Waiting for Flux to deploy $name (up to 15 minutes)..."
  flux reconcile kustomization infrastructure-configs --with-source >/dev/null 2>&1 || true
  for (( tries = 0; ; tries++ )); do
    live=$(kubectl -n cloudflared get configmap cloudflared-config -o 'jsonpath={.data.config\.yaml}' || true)
    [[ $live == *"tunnel: $config_id"* &&
      $(kubectl -n cloudflared get deploy cloudflared \
        -o 'jsonpath={.spec.template.metadata.annotations.homelab/config-rev}' || true) == "$rev" ]] && break
    (( tries < ${DEPLOY_TRIES:-180} )) || die "Flux hasn't deployed it. Is the PR merged? DNS wasn't changed."
    sleep "${POLL:-5}"
  done
  kubectl -n cloudflared rollout status deploy/cloudflared --timeout=5m >/dev/null ||
    die "the new pod isn't ready, so the old one still serves. DNS wasn't changed."

  for host in "${hosts[@]}"; do
    cloudflared tunnel route dns --overwrite-dns "$config_id" "$host" >/dev/null || failed+=("$host")
  done
  (( ! ${#failed[@]} )) || die "couldn't move ${failed[*]}. Run the same command again."
  echo "DNS moved: ${hosts[*]}"

  # Below 500 means the tunnel reached the Gateway. Cloudflare answers 530 for
  # a tunnel with no connection.
  for host in "${hosts[@]}"; do
    for (( tries = 0; ; tries++ )); do
      code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' "https://$host/" || true)
      [[ $code =~ ^[1-4] ]] && { echo "  $host: $code"; break; }
      (( tries < 12 )) || { echo "  $host: ${code:-no answer}"; failed+=("$host"); break; }
      sleep "${POLL:-5}"
    done
  done
  (( ! ${#failed[@]} )) || die "no answer from ${failed[*]}. Keep the old tunnel: see docs/SECRETS.md."
  echo "OK: the public hosts use $name. The old tunnel can be deleted."
}

case $command in
  create) create ;;
  switch) switch ;;
  *) usage ;;
esac
