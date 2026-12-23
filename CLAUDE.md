# CLAUDE.md

## Workflow rules

- Work only on the `main` branch. Do not create or push other branches.
- Whenever a workflow (CI/GitHub Actions run) is triggered by a push, poll its status until it finishes, then tell the user the result (success or failure).

## Architecture

- Static Godot 4.3 web client, exported by CI and deployed to GitHub Pages (`scenes/main.tscn`).
- Authoritative headless Godot server (`scenes/server.tscn`) deployed by zipping the repo and POSTing it to `https://publisher.deraju.com/deploy/<service>` (`Dockerfile`; see the `deploy-server` job) over WebSocket; the client connects via `wss://`.
- `scripts/net.gd` is an autoload shared by client and server (RPC definitions). The server owns all game state; clients only send input.
- The CI deploy of the server needs the `PUBLISH_TOKEN` repo secret; it is skipped when unset.
- Trees are server-authoritative: the server tracks tree HP, felling and regrowth (`scripts/server.gd`); clients only send `chop_tree(cell)` and react to `tree_hit` / `tree_felled` / `tree_grown` / `trees_sync` events. Tree positions come from a fixed seed in `scripts/world_map.gd`, so client and server must be deployed together.
- Felled trees drop logs on nearby free cells (server-owned `_items` in `scripts/server.gd`; clients get `item_spawned` / `item_removed` / `items_sync`). Players pick items up by clicking/tapping them (`pickup_item` RPC): the server walks the player to the pile and moves it into their inventory on arrival if there is room, otherwise sends a `notice` ("Inventory full"). Walking over a pile does nothing. Unclaimed piles expire after 2 minutes.
- Inventory is server-authoritative: 10 slots per player (`scripts/items.gd` has the shared item definitions and stack sizes; stacking/pickup rules live in `scripts/server.gd`). The server sends each player only their own inventory via `inventory(slots)`; the client shows it in a 10-slot bar at the bottom-right (just above the chat bar on narrow screens). Dragging a slot onto another moves/merges/swaps (`Items.move_slot`, shared so the client can predict and the server decides); dragging a stack out onto the map drops it on the floor as a pile (`drop_item`); slots are selected by click or number keys 1-9,0 (client-side only for now).
- Standing trees shed a "branch" item onto a free tile 48-100px away every 60-180s (`_update_branches` in `scripts/server.gd`, capped at 40 branches on the ground). Nothing sheds sooner than 20s after the server starts or the first player joins an empty server, first sheds are spread over ~3 minutes, and shedding is paused while nobody is online. Branches are picked up like logs (by clicking). `scripts/ground_item.gd` draws any ground item and builds inventory icons; add new item types to its `ART` table and to `scripts/items.gd`.
- Boulders mirror trees: seeded positions (`WorldMap.boulders()`, laid out independently of runtime tree state), server-owned HP (4 hits) / breaking / regrowth after 90s (`_hit_boulder`, `_update_boulder_regrowth`), `break_boulder(cell)` RPC and `boulder_hit` / `boulder_broken` / `boulder_regrown` / `boulders_sync` events. A broken boulder drops 3 "rock" items. Trees and boulders share `_start_attack` / `_update_chopping` on the server.
- Attack animation: while `chopping`, the snapshot carries the target's position; the client dashes the character towards it in time with the hits (`_lunge_amount` in `scripts/character.gd`). There is no axe sprite.
- Map size lives in `scripts/world_map.gd` (`COLS` x `ROWS`, currently 64x64 tiles of 40px; `TREE_COUNT`/`BOULDER_COUNT` are scaled with the area, and ground decoration density follows it automatically). The ground decoration (`scripts/ground.gd`) is split into 8x8-tile chunks, each its own canvas item, so off-screen chunks are skipped: one big canvas item made the frame time grow with map area.
