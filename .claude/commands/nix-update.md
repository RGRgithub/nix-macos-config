---
name: nix-update
description: Bring this Mac up to date with the team config — check out main, pull the latest, and apply it with the install script
allowed-tools: [Read, Bash]
---

Update this Mac to the latest shared config by running `scripts/update.sh` (fish alias:
`nix:update`). The script does the work: it refuses a dirty tree, switches to `main`,
fast-forward pulls, lists the new commits, then runs `./scripts/install.sh`. This skill only
runs it and helps when it stops.

It applies the **already-reviewed** `flake.lock` from `main`. Never run `nix flake update` /
`nix:upgrade` here — bumping inputs is `/nix-upgrade`, via a PR.

## Run it

Tell the user before starting, so they aren't staring at a stalled tool call:

> Updating now — **tap Touch ID** when the prompt appears.

```sh
./scripts/update.sh
```

Run from the repo root (the `flakedir` in `variables/host-info.nix`). With no TTY, the script
exits without applying when `main` is already current. If the user wants it applied anyway
(e.g. after editing a `user-*-configuration.nix` file), run `./scripts/update.sh --reapply`.

It's a full system switch plus a `brew bundle` — give it a long timeout (10+ minutes).

## When it stops

- **Uncommitted changes:** show the user the files it listed and ask whether to commit them on
  their branch, stash them, or abort. Never stash or discard silently, then re-run.
- **Can't fast-forward `main`:** show the local commits it listed and ask what they are. Don't
  reset or rebase.
- **`Permission denied (publickey)` on pull:** the SSH agent is likely unavailable (e.g. the
  password manager holding the key is locked). Tell the user.
- **Blocked on sudo or a prompt:** ask the user to run `! ./scripts/update.sh` themselves and
  read their output. Don't patch `install.sh` — it's shared by the whole team.
- **`install.sh` fails:** show the actual error and diagnose the mechanism (`nix log <drv>` for a
  build failure). Don't edit shared configuration to get past it — a broken `main` is a repo
  bug; suggest opening an issue or running `/nix-upgrade` on a branch.

## Report

State which commits were pulled (or that `main` was current), whether `install.sh` completed and
who ran it, and any manual follow-up the script printed (e.g. restarting the terminal).
