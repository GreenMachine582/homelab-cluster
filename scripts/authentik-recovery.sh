#!/usr/bin/env bash
# scripts/authentik-recovery.sh
#
# Prints a one-time link that signs someone in to Authentik without their
# password or MFA, for when they're locked out. `ak create_recovery_key` prints
# only the path, because it doesn't know the site's address. Run in WSL, where
# the kubeconfig is. See docs/AUTHENTIK.md "Locked out".
#
#   scripts/authentik-recovery.sh [USER] [-m MINUTES]
#
#   USER         the username (default akadmin)
#   -m MINUTES   minutes until the link expires, 1 to 60 (default 10)
#
# The link is on the private host, so it needs Tailscale or the site LAN: a
# recovery link skips the check that keeps admins off the public one.
# Runs `ak shell` in the server pod, so it needs no API token.

set -euo pipefail

usage() {
  sed -n '9,12p' "$0" | sed 's/^# \{0,1\}//'
  exit "${1:-2}"
}

die() { echo "authentik-recovery: $*" >&2; exit 1; }

[[ ${1:-} == -h || ${1:-} == --help ]] && usage 0
user=akadmin minutes=10
if [[ -n ${1:-} && $1 != -* ]]; then
  user=$1
  shift
fi
while getopts ':m:h' opt; do
  case $opt in
    m) minutes=$OPTARG ;;
    h) usage 0 ;;
    *) usage ;;
  esac
done
(( OPTIND > $# )) || usage

[[ $user =~ ^[A-Za-z0-9._@+-]+$ ]] || die "$user: not a username"
[[ $minutes =~ ^([1-9]|[1-5][0-9]|60)$ ]] || die "-m $minutes: give 1 to 60 minutes"
command -v kubectl >/dev/null || die "kubectl isn't installed"

# Values travel as environment variables, never as part of the code.
read -r -d '' code <<'PY' || true
import os
from datetime import timedelta
from django.utils.timezone import now
from authentik.core.models import User
from authentik.recovery.lib import create_recovery_token

name = os.environ["RECOVERY_USER"]
user = User.objects.filter(username=name).first()
if not user:
    print(f"RECOVERY-ERROR user {name} doesn't exist")
elif not user.is_active:
    print(f"RECOVERY-ERROR user {name} is deactivated: activate them in Directory → Users first")
else:
    expires = now() + timedelta(minutes=int(os.environ["RECOVERY_MINUTES"]))
    _, path = create_recovery_token(user, expires, "authentik-recovery.sh")
    print(f"RECOVERY-LINK https://auth.home.green-tech-hub.com{path}")
PY

out=$(kubectl -n authentik exec deploy/authentik-server -- \
  env RECOVERY_USER="$user" RECOVERY_MINUTES="$minutes" \
  ak shell -c "$code" 2>&1 | grep '^RECOVERY-') || die "ak shell printed no result; run it by hand to see the error"

if [[ $out == RECOVERY-ERROR* ]]; then
  die "${out#RECOVERY-ERROR }"
fi
echo "Signs in anyone who opens it as $user, once, within $minutes minutes. Don't share it:"
echo "${out#RECOVERY-LINK }"
