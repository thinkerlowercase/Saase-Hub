# Saase hub

Shared Rayfield Gen2 UI and game modules. The shared logo is assets/logo.png. The default UI theme is black.

Repository: https://github.com/thinkerlowercase/Saase-Hub

## Repository loader

Run the shared loader:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/thinkerlowercase/Saase-Hub/main/loader.luau"))()
```

Saase hub standalone.luau works before repository publication and includes the logo.

The loader selects modules using game.GameId. FPV Simulator uses universe 10778530294 and place 120712011844044. Other games receive universal player ESP.

Universal features: player outlines, display name/username/both, inventory beneath names, selectable ESP font, distance limit, anti-AFK, session timer, FPS in Settings, and a GUI background from a workspace image such as rune.png. Anti-AFK requires working VirtualUser support. Inventory shows replicated Backpack/equipped tools only, not account-wide owned assets or private server data. Drone ESP tracks active models in Workspace.RemoteDrones.

Put rune.png in the executor's filesystem workspace, enter its relative filename in Settings, then select Apply background. Local custom assets require getcustomasset/getsynasset, isfile, and writefile support.

For new games: inspect replicated structures, add games/<universe-id>.luau returning a setup(hub) function, register its universe ID in loader.luau, and update this repository. Keep universal features in base.luau.

Validation: all three modular scripts compile with luau-compile. The universal and FPV modules were dispatched to the connected client and created player/drone markers. Full visual review and anti-AFK idle behavior still need user verification.

Repository updates include the shared base, loader, logo, and FPV Simulator module.
