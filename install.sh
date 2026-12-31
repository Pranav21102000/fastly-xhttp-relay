#!/usr/bin/env bash
set -Eeuo pipefail

REPO="https://github.com/Pranav21102000/fastly-xhttp-relay.git"
WORKDIR="/opt/fastly-xhttp-relay"

trap 'echo; echo "Installer stopped at line $LINENO. Review the error above."; exit 1' ERR

if [[ $EUID -ne 0 ]]; then
  echo "Please run as root: sudo bash install.sh"
  exit 1
fi

echo "=============================================="
echo " Fastly XHTTP Relay - interactive deployer"
echo "=============================================="
echo

read -r -p "Fastly API token (input hidden): " -s FASTLY_API_TOKEN
echo
if [[ -z "$FASTLY_API_TOKEN" ]]; then echo "API token is required."; exit 1; fi

read -r -p "Origin protocol [https]: " ORIGIN_SCHEME
ORIGIN_SCHEME=${ORIGIN_SCHEME:-https}
ORIGIN_SCHEME=${ORIGIN_SCHEME%://}
if [[ "$ORIGIN_SCHEME" != "https" && "$ORIGIN_SCHEME" != "http" ]]; then echo "Protocol must be http or https."; exit 1; fi

read -r -p "Origin hostname [rv.uvlist.tech]: " ORIGIN_HOST
ORIGIN_HOST=${ORIGIN_HOST:-rv.uvlist.tech}
if [[ ! "$ORIGIN_HOST" =~ ^[A-Za-z0-9.-]+$ ]]; then echo "Invalid hostname."; exit 1; fi

DEFAULT_PORT=443
[[ "$ORIGIN_SCHEME" == "http" ]] && DEFAULT_PORT=80
read -r -p "Origin port [$DEFAULT_PORT]: " ORIGIN_PORT
ORIGIN_PORT=${ORIGIN_PORT:-$DEFAULT_PORT}
if [[ ! "$ORIGIN_PORT" =~ ^[0-9]+$ ]] || (( ORIGIN_PORT < 1 || ORIGIN_PORT > 65535 )); then echo "Invalid port."; exit 1; fi

read -r -p "Origin path [/api]: " ORIGIN_PATH
ORIGIN_PATH=${ORIGIN_PATH:-/api}
[[ "$ORIGIN_PATH" == /* ]] || ORIGIN_PATH="/$ORIGIN_PATH"
read -r -p "Public Fastly path [/api]: " PUBLIC_PATH
PUBLIC_PATH=${PUBLIC_PATH:-/api}
[[ "$PUBLIC_PATH" == /* ]] || PUBLIC_PATH="/$PUBLIC_PATH"

for value in "$ORIGIN_PATH" "$PUBLIC_PATH"; do
  if [[ "$value" == *","* || "$value" == *" "* ]]; then echo "Paths cannot contain commas or spaces."; exit 1; fi
done

read -r -p "Optional relay key (leave blank to disable): " -s RELAY_KEY
echo
if [[ -n "$RELAY_KEY" && ${#RELAY_KEY} -lt 16 ]]; then echo "Relay key must be at least 16 characters."; exit 1; fi

TARGET_DOMAIN="$ORIGIN_SCHEME://$ORIGIN_HOST:$ORIGIN_PORT"
echo
echo "Deployment settings:"
echo "  Origin:       $TARGET_DOMAIN$ORIGIN_PATH"
echo "  Public path:  $PUBLIC_PATH"
echo "  Relay key:    $([[ -n "$RELAY_KEY" ]] && echo enabled || echo disabled)"
echo
read -r -p "Continue and deploy? [Y/n]: " CONFIRM
[[ "${CONFIRM,,}" == "n" ]] && { echo "Cancelled."; exit 0; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl git build-essential

if ! command -v node >/dev/null 2>&1 || ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 20 ? 0 : 1)'; then
  curl -fsSL https://deb.nodesource.com/setup_22.x | bash -
  apt-get install -y nodejs
fi

if [[ -d "$WORKDIR/.git" ]]; then
  git -C "$WORKDIR" pull --ff-only
else
  git clone "$REPO" "$WORKDIR"
fi
cd "$WORKDIR"

npm install
npm install -g @fastly/cli@latest
mkdir -p bin

export BUILD_TARGET="$TARGET_DOMAIN"
export BUILD_PUBLIC_PATH="$PUBLIC_PATH"
export BUILD_ORIGIN_PATH="$ORIGIN_PATH"
export BUILD_RELAY_KEY="$RELAY_KEY"

node --input-type=module <<'NODE'
import fs from 'node:fs';
const p = JSON.parse(fs.readFileSync('package.json', 'utf8'));
const env = [
  `TARGET_DOMAIN=${process.env.BUILD_TARGET}`,
  `PUBLIC_RELAY_PATH=${process.env.BUILD_PUBLIC_PATH}`,
  `RELAY_PATH=${process.env.BUILD_ORIGIN_PATH}`,
];
if (process.env.BUILD_RELAY_KEY) env.push(`RELAY_KEY=${process.env.BUILD_RELAY_KEY}`);
p.scripts ??= {};
p.scripts.build = `js-compute-runtime --env ${env.join(',')} ./src/index.js ./bin/main.wasm`;
fs.writeFileSync('package.json', JSON.stringify(p, null, 2) + '\n');
NODE

echo
echo "Building Compute package..."
npm run build

echo
echo "Publishing to Fastly (a new service will be created if needed)..."
FASTLY_API_TOKEN="$FASTLY_API_TOKEN" fastly compute publish --token "$FASTLY_API_TOKEN"

echo
echo "=============================================="
echo " Deployment command completed."
echo " Check the Fastly CLI output above for the assigned edgecompute.app domain."
echo " Test: https://YOUR-DOMAIN.edgecompute.app$PUBLIC_PATH"
echo " Debug endpoint: https://YOUR-DOMAIN.edgecompute.app/__debug"
echo "=============================================="
