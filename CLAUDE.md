# CLAUDE.md

## Workflow rules

- Work only on the `main` branch. Do not create or push other branches.
- Whenever a workflow (CI/GitHub Actions run) is triggered by a push, poll its status until it finishes, then tell the user the result (success or failure).

## Architecture

- Static Godot 4.3 web client, exported by CI and deployed to GitHub Pages (`scenes/main.tscn`).
- Authoritative headless Godot server (`scenes/server.tscn`) deployed by zipping the repo and POSTing it to `https://publisher.deraju.com/deploy/<service>` (`Dockerfile`; see the `deploy-server` job) over WebSocket; the client connects via `wss://`.
- `scripts/net.gd` is an autoload shared by client and server (RPC definitions). The server owns all game state; clients only send input.
- The CI deploy of the server needs the `PUBLISH_TOKEN` repo secret; it is skipped when unset.
