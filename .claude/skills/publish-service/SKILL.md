---
name: publish-service
description: Publish or redeploy a service (such as the headless Godot game server) to publisher.deraju.com by zipping it and POSTing it with a bearer token. Use when asked to deploy, publish or ship a new service, or to debug a failing publisher deploy.
---

# Publishing a service to publisher.deraju.com

A service is deployed by zipping its directory and POSTing the zip to
`https://publisher.deraju.com/deploy/<app-name>`, authenticated with a bearer token.
`<app-name>` is the name of the app/service (for example `my-app`).

## Requirements for the zip

- `docker-compose.yml` must be at the **root** of the archive (a single wrapping
  folder is also accepted, but only if the compose file is directly inside it).
- Everything the build needs (the `Dockerfile`, project files) must be in the zip.
- No symlinks and no entries that resolve outside the service directory.
- It must be a valid, non-empty zip.

In this repo the service is the repo root: `docker-compose.yml` builds the `Dockerfile`,
which runs the headless Godot server (`scenes/server.tscn`) on port 8080.

## Manual deploy

```bash
cd <service-dir>            # e.g. services/my-app, or the repo root here
zip -qr /tmp/svc.zip . -x '.git/*' 'node_modules/*' '.godot/*' 'build/*'
unzip -l /tmp/svc.zip | grep docker-compose.yml || echo "NO COMPOSE FILE IN ZIP"
code=$(curl -sS --max-time 1500 -o /tmp/resp.json -w '%{http_code}' -X POST \
  "https://publisher.deraju.com/deploy/<app-name>" \
  -H "Authorization: Bearer $PUBLISH_TOKEN" \
  -F file=@/tmp/svc.zip)
cat /tmp/resp.json; echo
[ "$code" = "200" ]
```

Do not use `curl -f` alone: it hides the response body, which holds the exact error
reason in `detail`. Never paste the token into chat, commits or logs; keep it in the
`PUBLISH_TOKEN` environment variable or repo secret.

## Publishing a NEW service

1. Create the service directory with a `Dockerfile` and a `docker-compose.yml` at its
   root. Traefik fronts every service: join the external `traefik-net` network, add the
   Traefik labels (router `Host(\`<app-name>.deraju.com\`)`, entrypoint `websecure`,
   `tls.certresolver=letsencrypt`, loadbalancer port = the port the service listens on)
   and do NOT publish host `ports:`. See this repo's `docker-compose.yml` for a template.
   Without the labels Traefik has no router for the hostname and serves a self-signed
   default certificate (`no alternative certificate subject name` errors).
2. Pick the `<app-name>` (a lowercase slug) and use it in the deploy URL.
3. Make sure `PUBLISH_TOKEN` is available (locally as an env var; for CI as the
   `PUBLISH_TOKEN` GitHub repo secret).
4. Run the deploy above, or add/adjust the `deploy-server` job in
   `.github/workflows/godot.yml` (set `SERVICE_NAME`) and push to `main`.
5. The service is then reachable at `https://<app-name>.deraju.com` (`wss://` for
   WebSockets). Point clients at it (for this game: `PRODUCTION_URL` in
   `scripts/net.gd`, currently `wss://onlinerpgtest-server.deraju.com`).

## Troubleshooting (HTTP 400 `detail` values)

| detail | Cause |
| --- | --- |
| `Archive must contain docker-compose.yml at its root` | Compose file missing or in a subfolder; zip from the right directory. |
| `Symlinks are not allowed: ...` | The repo contains symlinks; remove them or exclude them. |
| `Illegal path in archive: ...` | An entry resolves outside the service directory. |
| `Not a valid zip archive` | The zip step failed or produced an empty file. |

A 401/403 means the token is missing or wrong (check the `Authorization: Bearer ...`
header and the secret).

## In this repo

CI deploys on every push to `main` after validation (`deploy-server` job). It is skipped
when the `PUBLISH_TOKEN` secret is unset. After pushing, poll the workflow run until it
finishes and report the result.
