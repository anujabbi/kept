#!/usr/bin/env bash
# Checks gen-secrets.sh against a throwaway .env. Run by CI; exits non-zero on the first failure.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fail() { echo "FAIL: $1"; echo "--- output"; cat "$tmp/out.xcconfig"; exit 1; }
has() { grep -qxF "$1" "$tmp/out.xcconfig" || fail "missing line: $1"; }
lacks() { ! grep -q "$1" "$tmp/out.xcconfig" || fail "unexpected: $1"; }
run() { KEPT_ENV_FILE="$tmp/.env" KEPT_SECRETS="$tmp/out.xcconfig" "$here/gen-secrets.sh"; }

# Quotes and CRLF are stripped, "//" is escaped, the last duplicate wins, blank keys are left out.
printf '%s\r\n' 'POSTHOG_PROJECT_TOKEN="phc_test"' 'POSTHOG_HOST=https://eu.example.com' \
  'SUPABASE_URL=https://old.example.co' 'SUPABASE_URL=https://new.example.co' \
  'SUPABASE_PUBLISHABLE_KEY=' "GOOGLE_IOS_CLIENT_ID='123-abc.apps.googleusercontent.com'" \
  'APPLE_TEAM_ID=TEAM123456' 'UNRELATED=x' > "$tmp/.env"
run
has 'POSTHOG_PROJECT_TOKEN = phc_test'
has 'POSTHOG_HOST = https:/$()/eu.example.com'
has 'SUPABASE_URL = https:/$()/new.example.co'
has 'GOOGLE_IOS_CLIENT_ID = 123-abc.apps.googleusercontent.com'
has 'GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.123-abc'
has 'DEVELOPMENT_TEAM = TEAM123456'
lacks 'SUPABASE_PUBLISHABLE_KEY'
lacks 'UNRELATED'
lacks 'old.example'

# No .env: only what the environment supplies, and nothing else.
rm "$tmp/.env"
APPLE_TEAM_ID=ENVTEAM run
has 'DEVELOPMENT_TEAM = ENVTEAM'
lacks 'POSTHOG'
lacks 'GOOGLE'
echo "gen-secrets: ok"
