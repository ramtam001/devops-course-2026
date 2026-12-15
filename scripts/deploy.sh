#!/usr/bin/env bash
set -euo pipefail

REMOTE="devops"
REMOTE_DIR="/var/www/devops-site"
SITE_URL="https://devops.local"
CA_CERT="${HOME}/devops.crt"
LOCAL_DIR="$(git rev-parse --show-toplevel)/site/"

DRY_RUN=()

case "${1:-}" in
    --dry-run) DRY_RUN=(--dry-run) ;;
    "") ;;
    *) echo "Unknown argument" >&2; exit 1 ;;
esac

if [ ! -f "${LOCAL_DIR}index.html" ]; then
    echo "ERROR: index.html not found" >&2
    exit 1
fi

if [ -n "$(git status --porcelain)" ]; then
    echo "ERROR: Uncommitted changes" >&2
    exit 1
fi

rsync -avz --delete --chmod=Du=rwx,Dgo=rx,Fu=rw,Fgo=r \
    ${DRY_RUN[@]+"${DRY_RUN[@]}"} \
    -e "ssh -o BatchMode=yes -o ConnectTimeout=5" \
    "$LOCAL_DIR" "$REMOTE:$REMOTE_DIR/" || exit 1

if [ "${1:-}" = "--dry-run" ]; then
    echo "Dry run completed"
    exit 0
fi

if ! curl -fsS --max-time 10 --cacert "$CA_CERT" \
    "$SITE_URL" -o /dev/null; then
    echo "ERROR: Website unavailable" >&2
    exit 1
fi

echo "Deployment successful: $(git rev-parse --short HEAD)"
exit 0
