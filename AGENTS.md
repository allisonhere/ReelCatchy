# Reel Catchy (fresh build)

Build the addon from `specs/`. Read `specs/README.md` first and follow its rules. In
particular, never open the old `../Catchy` repository or the installed addon's files.

## Deployment safety

- This Git repository is the deployment source of truth.
- Never run `rsync --delete` directly against a WoW AddOns directory.
- Deploy only with `tools/deploy-forever.sh`. `carried/` and `specs/` are excluded from deployment.
- The installed addon is still the old version. Do not deploy until the new build is
  complete and the owner asks to swap it in. The first deploy will list many deletions;
  do not use `--allow-delete` unless the owner approves that exact list.

## Validation

- Test Lua with Lua 5.1 (`luac5.1`).
