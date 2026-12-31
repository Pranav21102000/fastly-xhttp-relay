# Fastly XHTTP HTTP relay

Fastly Compute JavaScript relay based on the relay implementation shipped in [XHTTP-Panel v1.0.3](https://github.com/avacocloud/XHTTP-Panel/releases/tag/v1.0.3).

## Current routing

- Origin: `https://rv.uvlist.tech:443`
- Public edge path: `/api`
- Origin relay path: `/api`
- Allowed methods: GET, HEAD, POST

The relay maps requests to the same path at the origin and preserves the query string.

## Deploy from GitHub Actions

1. Create a Fastly API token with permission to manage Compute services.
2. In this repository open **Settings → Secrets and variables → Actions → New repository secret**.
3. Add `FASTLY_API_TOKEN` with your token. Never commit the token.
4. Open **Actions → Deploy Fastly Compute relay → Run workflow**. Pushes to `main` also trigger deployment.
5. On the first deployment, Fastly creates a service. Copy its service ID from the workflow output / Fastly dashboard and save it as the `FASTLY_SERVICE_ID` repository secret. This makes later deployments update the same service rather than create another.

## Optional relay key

The source supports an optional `RELAY_KEY` environment value and expects clients to send it as the `x-relay-key` request header. The default build does not enable this option. If enabling it, inject the key as a Fastly Compute secret/store-backed value; do not place a private key in this repository.

## Important compatibility notes

This is the HTTP relay from XHTTP-Panel v1.0.3, not a general TCP proxy or a VLESS server. It allows only GET, HEAD, and POST and deliberately strips HTTP Upgrade headers. It therefore does not provide a generic WebSocket upgrade tunnel. Test with your exact XHTTP client and Fastly service configuration before relying on it.

The relay accepts only requests under `/api`. The Fastly service needs to be reachable on its assigned `.edgecompute.app` domain or a domain you attach in Fastly. Configure the client to use that edge hostname and `/api`.

## Local build

Requires Node.js/npm and the Fastly CLI:

```sh
npm install
fastly compute build
```

Deployment:

```sh
fastly compute publish --token "$FASTLY_API_TOKEN" --non-interactive
```
