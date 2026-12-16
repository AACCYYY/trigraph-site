#!/bin/bash
# Publishes TriGraph to Cloudflare Pages. Run it again after any change to site/index.html.
set -e
cd "$(dirname "$0")"
if ! command -v node >/dev/null; then echo "Node.js is missing. Install the LTS version from https://nodejs.org, then run this again."; exit 1; fi
echo "== Uploading to Cloudflare (a browser window opens to log in the first time) =="
npx --yes wrangler@latest pages project create trigraph --production-branch main 2>/dev/null || true
npx --yes wrangler@latest pages deploy site --project-name trigraph --branch main --commit-dirty=true
echo "== Done. Your link is the https://....pages.dev address printed above. =="
