# Vendor Bulk Buy: WoW Forever add-on

Shift-click an item at a merchant to buy any amount, a stack at a time, and see what it cost in total.

![Type 200 and it buys 200, a stack at a time, then says what they cost](media/feature.png)

The folder players install is [`VendorBulkBuy/`](VendorBulkBuy/README.md), which also has the player-facing
description. It has no dependencies and saves nothing.

## Layout

| Path | What it is |
| --- | --- |
| `VendorBulkBuy/Buy.lua` | Works out the purchases and makes them, one at a time. |
| `VendorBulkBuy/Box.lua` | The window, and the total in chat. |
| `VendorBulkBuy/Core.lua` | Game events. |
| `tests/bulkbuy_test.lua` | Loads the add-on against a WoW mock (`tests/snd_wow.lua`) and drives purchases. |
| `media/logo.png`, `media/feature.png` | CurseForge logo and gallery image: Blender renders, from the scripts and page in `media/source/`. |
| `tools/check.sh` | Syntax check, tests, then package. |
| `tools/package.py` | Builds `dist/VendorBulkBuy-<version>.zip`. |

## Develop

```sh
LUA=/path/to/lua5.1 LUAC=/path/to/luac5.1 sh tools/check.sh
```

To try it in game, copy or symlink `VendorBulkBuy/` into the WoW: Forever `Interface/AddOns/` folder and
restart the client. A `/reload` isn't enough for a newly added add-on.

The mock tests prove wiring and math, not rendering, taint or exact layout. Check those in game.

## Release

Releases are automatic from an annotated tag on `main`:

1. Bump `## Version` in the TOC and add a matching `## x.y.z` section to `CHANGELOG.md`.
2. Merge to `main`, then tag and push:
   ```sh
   git tag -a v1.0.0 -m "Vendor Bulk Buy 1.0.0"
   git push origin v1.0.0
   ```
3. **Release addon** runs the tests and builds the zip. It publishes a GitHub Release, then uploads the same
   zip to CurseForge for WoW Forever 1.60.1. `vX.Y.Z-alpha.N` and `-beta.N` tags upload as alpha and beta files.

CurseForge project: [Vendor Bulk Buyer (1898134)](https://authors.curseforge.com/#/projects/1898134/files).
The page has a slightly different title because "Vendor Bulk Buy" was already taken there.

Uploads need two things, both set up:

- `## X-Curse-Project-ID: <id>` in the TOC, from the project's page on CurseForge.
- The `CF_API_TOKEN` repository secret (CurseForge → Author Settings → API Tokens).

If the secret is missing, the GitHub Release still publishes and the workflow warns that CurseForge was
skipped: add it, then re-run **Release addon** with the same tag. The project ID is part of the tagged
source, so adding that later needs a new version.

A `curseforge-upload-pending.json` asset on a GitHub Release means an upload started but wasn't confirmed.
Check the project's files on CurseForge before deleting that asset and retrying. This stops a re-run from
uploading the same version twice. The upload API only confirms CurseForge accepted the file; moderation
approval shows on the author dashboard.
