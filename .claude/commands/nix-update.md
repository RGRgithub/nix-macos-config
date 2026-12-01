---
name: nix-update
description: Bring this Mac up to date with the team config — check out main, pull the latest, and apply it with the install script
allowed-tools: [Read, Bash]
---

Update this Mac's environment to the latest shared config: switch to `main` → pull → apply.
No arguments needed.

This applies the **already-reviewed** `flake.lock` from `main`. It does not bump flake inputs —
that's `/nix-upgrade`, which goes through a PR. Never run `nix flake update` / `nix:upgrade` here:
it would leave an unreviewed `flake.lock` modified on the user's local `main`.

## Step 0 — Preflight

Work from the repo root (the `flakedir` in `variables/host-info.nix`).

```sh
git status --porcelain
git rev-parse --abbrev-ref HEAD
```

- If the working tree is dirty, **stop and show the user what's uncommitted.** Ask whether to
  commit it on its branch, stash it, or abort. Never stash or discard silently.
  Note: `variables/host-info.nix`, `variables/git-info.nix`,
  `configurations/user-darwin-configuration.nix`, and `configurations/user-home-configuration.nix`
  are marked `--skip-worktree` by `install.sh`, so they won't appear here even when modified —
  that's expected, and they carry the user's personal config through the update untouched.
- If not on `main`, say which branch they're on and that it will be left as-is (not deleted,
  not merged), then continue.

## Step 1 — Check out and pull main

```sh
git checkout main
before=$(git rev-parse HEAD)
git pull --ff-only
git log --oneline "$before"..HEAD
```

- If `git pull --ff-only` fails because local `main` has diverged, **stop** and show
  `git log --oneline origin/main..main`. Don't reset or rebase — ask the user what those local
  commits are.
- If the fetch fails with `Permission denied (publickey)`, the SSH agent is likely unavailable
  (e.g. the password manager holding the key is locked). Tell the user, and stop.
- Show the user the list of new commits — that's what this update brings in.

If there were no new commits, say the config is already current and ask whether to re-apply
anyway (useful after editing a `user-*-configuration.nix` file). If they decline, stop.

## Step 2 — Apply with nix:install

```sh
./scripts/install.sh
```

**It needs one Touch ID tap from the user.** Tell them before starting the command, so they
aren't staring at a stalled tool call:

> Applying the config now — **tap Touch ID** when the prompt appears.

It's a full system switch plus a `brew bundle` — give it a long timeout (10+ minutes) rather than
assuming it hung.

If it fails on sudo or a prompt, **don't patch `install.sh`** — it's shared by the whole team.
Ask the user to run it themselves and read their output:

> Run `! ./scripts/install.sh` — I need the output to continue.

If it fails for another reason, show the actual error and the likely cause (read the failing
derivation's log with `nix log <drv>` if it's a build failure). Don't edit the shared
configuration files to get past it — a broken `main` is a bug for the repo, not something to
patch locally. Suggest opening an issue or running `/nix-upgrade` on a branch.

## Step 3 — Report

State plainly:

- Which commits were pulled (or that `main` was already current).
- Whether `install.sh` completed — and whether you ran it or the user did.
- Anything that needs a manual follow-up the script printed (e.g. restarting the terminal for a
  shell change, `podman machine stop; podman machine start` on first setup).
