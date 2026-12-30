#!/bin/sh
# Posts to Discord the secrets that are due to be replaced, from the rotation
# registers of both repos. Run by the rotation-reminder CronJob
# (rotation-reminder.yaml), in busybox sh. It stops with an error, so the Job
# fails, if it can't fetch a register or read one of its rows.
#
# A row is due its "Every" after "Last rotated", or now if that's TBD.
# "If exposed" is never due.
#
#   DRY_RUN=1   print the message instead of posting it
#   FORCE=1     post even when nothing is due
set -eu

raw=https://raw.githubusercontent.com/GreenMachine582
web=https://github.com/GreenMachine582
cluster_register=${CLUSTER_REGISTER:-$raw/homelab-cluster/main/docs/SECRETS.md}
homelab_register=${HOMELAB_REGISTER:-$raw/HomeLab/main/docs/SECRETS_ROTATION.md}
today=${TODAY:-$(date '+%Y %m %d')}

# due NAME < REGISTER: one line per secret due within 30 days, as JSON text.
due() {
  awk -v repo="$1" -v today="$today" '
    function fail(why) { print repo ": " why > "/dev/stderr"; bad = 1; exit 1 }
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    # Days since a fixed date. A day past the end of a month runs into the next.
    function days(y, m, d) {
      if (m <= 2) { y--; m += 12 }
      return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + d
    }
    BEGIN {
      split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", names, " ")
      for (i in names) month[names[i]] = i
      split(today, t, " "); now = days(t[1] + 0, t[2] + 0, t[3] + 0)
    }
    { sub(/\r$/, "") }
    /^## / { on = /Rotation register/; next }
    !on || !/^\|/ { next }
    {
      cells = split($0, cell, "|")
      for (i = 1; i <= cells; i++) cell[i] = trim(cell[i])
    }
    !last {
      for (i = 1; i <= cells; i++) { if (cell[i] == "Last rotated") last = i; if (cell[i] == "Every") every = i }
      if (!last || !every) fail("the register has no Last rotated or Every column")
      width = cells
      next
    }
    /^\|[-: |]+$/ { next }
    {
      rows++
      name = cell[2]
      # Only safe characters reach Discord: nothing that ends the JSON string.
      # A string, because busybox reads \/ in a /regex/ class as a backslash too.
      gsub("[^A-Za-z0-9 ._#(),/-]", "", name)
      name = substr(name, 1, 60)
      if (cells != width) fail("can not read the row: " name)
      if (cell[every] == "If exposed") next
      if (cell[every] !~ /^[1-9][0-9]* months$/) fail("Every should be \"N months\" or \"If exposed\": " name)
      if (cell[last] == "TBD") { line("never replaced"); next }
      split(cell[last], d, " ")
      if (cell[last] !~ /^[0-9]+ [A-Z][a-z][a-z] 20[0-9][0-9]( |$)/ || !(d[2] in month))
        fail("Last rotated should be TBD or a date like 30 Dec 2026: " name)
      m = month[d[2]] + cell[every] - 1
      y = d[3] + int(m / 12); m = m % 12 + 1
      left = days(y, m, d[1] + 0) - now
      if (left > 30) next
      when = "due " (d[1] + 0) " " names[m] " " y
      if (left < 0) when = when ", " (-left) (left == -1 ? " day" : " days") " late"
      line(when)
    }
    function line(what) { if (++found <= 8) out = out "- " name ": " what "\\n" }
    END {
      if (bad) exit 1
      if (!rows) fail("the register has no rows")
      if (found > 8) out = out "- and " (found - 8) " more\\n"
      printf "%s", out
    }'
}

# Into variables, not a pipe: a failed download has to stop the script.
cluster=$(curl -fsSL --max-time 30 --retry 2 "$cluster_register")
homelab=$(curl -fsSL --max-time 30 --retry 2 "$homelab_register")
cluster=$(printf '%s\n' "$cluster" | due homelab-cluster)
homelab=$(printf '%s\n' "$homelab" | due HomeLab)

if [ -z "$cluster$homelab" ]; then
  if [ "${FORCE:-0}" != 1 ]; then echo "No secret is due within 30 days; nothing to post."; exit 0; fi
  text='🔑 **Rotation reminder test.** No secret is due within 30 days.'
else
  text='🔑 **Secrets due to be replaced:**\n'
  [ -z "$cluster" ] || text="$text"'\n**homelab-cluster** ([steps](<'"$web"'/homelab-cluster/blob/main/docs/SECRETS.md#-replacing-a-secret>))\n'"$cluster"
  [ -z "$homelab" ] || text="$text"'\n**HomeLab** ([steps](<'"$web"'/HomeLab/blob/main/docs/SECRETS_ROTATION.md>))\n'"$homelab"
fi

# printf %s keeps the \n as JSON escapes. The empty parse list stops pings.
body=$(printf '{"username": "Rotation reminder", "allowed_mentions": {"parse": []}, "content": "%s"}' "$text")
if [ "${DRY_RUN:-0}" = 1 ]; then printf '%s\n' "$body"; exit 0; fi
# The webhook goes in on stdin, so it's never in an argument.
printf 'url = "%s"\n' "$DISCORD_WEBHOOK" |
  curl -fsS --max-time 30 -K - -H 'Content-Type: application/json' -d "$body"
echo "Posted the reminder."
