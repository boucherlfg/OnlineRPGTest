# CLAUDE.md

## Workflow rules

- Work only on the `main` branch. Do not create or push other branches.
- Whenever a workflow (CI/GitHub Actions run) is triggered by a push, poll its status until it finishes, then tell the user the result (success or failure).

## Architecture

- Static Godot 4.3 web client, exported by CI and deployed to GitHub Pages (`scenes/main.tscn`).
- Authoritative headless Godot server (`scenes/server.tscn`) deployed by zipping the repo and POSTing it to `https://publisher.deraju.com/deploy/<service>` (`Dockerfile`; see the `deploy-server` job) over WebSocket; the client connects via `wss://`.
- `scripts/net.gd` is an autoload shared by client and server (RPC definitions). The server owns all game state; clients only send input.
- The CI deploy of the server needs the `PUBLISH_TOKEN` repo secret; it is skipped when unset.
- Trees are server-authoritative: the server tracks tree HP, felling, wood per player and regrowth (`scripts/server.gd`); clients only send `chop_tree(cell)` and react to `tree_hit` / `tree_felled` / `tree_grown` / `trees_sync` events. Tree positions come from a fixed seed in `scripts/world_map.gd`, so client and server must be deployed together.
- Felled trees drop logs on nearby free cells (server-owned `_items` in `scripts/server.gd`; clients get `item_spawned` / `item_removed` / `items_sync`). Players pick logs up by walking over them (+1 wood each); unclaimed logs expire after 2 minutes.
