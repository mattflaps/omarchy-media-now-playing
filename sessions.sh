#!/usr/bin/env bash
# Prints the live-sessions JSON of one media server.
# Usage: sessions.sh <plex|silo|jellyfin> <server-url> <token-file>
#   plex:     GET /status/sessions          (X-Plex-Token)
#   silo:     GET /api/v2/admin/sessions    (Bearer admin API key, sa_…)
#   jellyfin: GET /Sessions                 (API key, MediaBrowser auth header)
# Exit 2: token file missing or empty. Exit 3: server URL or kind rejected.
# Any other non-zero exit is curl's own code (22 = HTTP error, e.g. 401).
#
# The token goes to curl through a file descriptor, so it never shows up
# in the process list. Read-only: only GET requests are made.
set -u

kind=${1:-}
url=${2:-}
token_file=${3:-}
token_file=${token_file/#\~/$HOME}

case $kind in
  plex) path="/status/sessions"; header_fmt='X-Plex-Token: %s\n' ;;
  silo) path="/api/v2/admin/sessions?limit=50"; header_fmt='Authorization: Bearer %s\n' ;;
  jellyfin) path="/Sessions?activeWithinSeconds=960"; header_fmt='Authorization: MediaBrowser Token="%s"\n' ;;
  *) echo "unknown server kind: $kind" >&2; exit 3 ;;
esac

if [[ ! $url =~ ^https?://[A-Za-z0-9._-]+(:[0-9]{1,5})?/?$ ]]; then
  echo "server URL must look like http://host:port" >&2
  exit 3
fi

if [[ ! -r $token_file ]]; then
  echo "token file not found: $token_file" >&2
  exit 2
fi

token=""
IFS= read -r token < "$token_file" || true
token=${token//[[:space:]]/}
if [[ -z $token || $token == *'"'* ]]; then
  echo "token file is empty or invalid: $token_file" >&2
  exit 2
fi

exec curl --silent --show-error --fail --max-time 5 --max-filesize 2000000 \
  -H 'Accept: application/json' \
  -H @<(printf "$header_fmt" "$token") \
  "${url%/}$path"
