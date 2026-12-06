#!/usr/bin/env bash
# Deploy the Nara TTS activation Worker to the owner's own Cloudflare account.
#
# Credentials are read from the environment only -- nothing secret lives in this
# file. Either a scoped API token or the global key + email pair works:
#
#   export CLOUDFLARE_API_TOKEN=...            # Workers Scripts:Edit, D1:Edit, KV:Edit
#   # or:
#   export CLOUDFLARE_API_KEY=... CLOUDFLARE_EMAIL=...
#   export CLOUDFLARE_ACCOUNT_ID=...
#
#   # Worker secrets (optional here; they can also be set in the dashboard):
#   export TELEGRAM_BOT_TOKEN=...
#   export ADMIN_CHAT_ID=7471069920
#   export TG_WEBHOOK_SECRET=...               # generated if missing
#
# Usage: ./deploy.sh    (from the server/ directory)
set -euo pipefail

cd "$(dirname "$0")"

WORKER_URL="${WORKER_URL:-https://nara.amkyaw-dev.workers.dev}"
ADMIN_CHAT_ID="${ADMIN_CHAT_ID:-7471069920}"
WRANGLER="npx --yes wrangler@latest"

die() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

[ -n "${CLOUDFLARE_API_TOKEN:-}" ] || [ -n "${CLOUDFLARE_API_KEY:-}" ] \
  || die "set CLOUDFLARE_API_TOKEN (or CLOUDFLARE_API_KEY + CLOUDFLARE_EMAIL) first"
if [ -n "${CLOUDFLARE_API_KEY:-}" ] && [ -z "${CLOUDFLARE_EMAIL:-}" ]; then
  die "CLOUDFLARE_API_KEY also needs CLOUDFLARE_EMAIL"
fi
[ -n "${CLOUDFLARE_ACCOUNT_ID:-}" ] || echo "NOTE: CLOUDFLARE_ACCOUNT_ID unset; wrangler will try to resolve it" >&2

echo "==> whoami"
$WRANGLER whoami || die "Cloudflare rejected the credentials"

echo "==> deploy (worker name: $(sed -n 's/^name = "\(.*\)"/\1/p' wrangler.toml))"
$WRANGLER deploy

put_secret() { # name value
  printf '%s' "$2" | $WRANGLER secret put "$1" >/dev/null
  echo "    secret $1 set"
}

echo "==> secrets"
[ -n "${TELEGRAM_BOT_TOKEN:-}" ] && put_secret TELEGRAM_BOT_TOKEN "$TELEGRAM_BOT_TOKEN" \
  || echo "    TELEGRAM_BOT_TOKEN not in environment -- set it in the dashboard (Settings -> Variables and Secrets)"
put_secret ADMIN_CHAT_ID "$ADMIN_CHAT_ID"

if [ -z "${TG_WEBHOOK_SECRET:-}" ]; then
  TG_WEBHOOK_SECRET="$(openssl rand -hex 20 2>/dev/null || head -c 20 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  echo "    TG_WEBHOOK_SECRET generated; the Worker registers its own webhook with it"
fi
put_secret TG_WEBHOOK_SECRET "$TG_WEBHOOK_SECRET"

echo "==> health"
sleep 3
curl -fsS --max-time 20 "$WORKER_URL/api/health" || die "health check failed for $WORKER_URL"
echo
echo "Done. Expect telegramBotToken/adminChatId/webhookSecret all true."
