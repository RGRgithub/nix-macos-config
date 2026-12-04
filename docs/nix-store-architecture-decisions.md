# Nix store cleanup — architecture decisions

Goal: keep `/nix` from bloating on every team Mac, automatically, with nothing for
the owner to remember.

## Decision 1 — Sweep the store once, at the end of the home-manager switch (2026-11-20)

**Decision.** The store sweep (`nix store gc`) runs only in home-manager activation
(`home.activation.sweepStore`). The sweep that used to run at the end of nix-darwin
activation is removed. Generation pruning is unchanged: both layers still keep only
the current generation.

**Reasoning.**

- `scripts/install.sh` runs the nix-darwin switch and then the home-manager switch.
  A sweep between the two deletes whatever the second step has not rooted yet. On
  2026-11-16 the nix-darwin sweep deleted 5,166 paths (8.0 GiB), including a
  home-manager build finished minutes earlier; the home-manager switch then rebuilt
  101 derivations and re-fetched 414 paths (479 MiB). The install took 8.5 minutes.
- The home-manager sweep is the last thing `install.sh` does, so nothing after it
  needs what it deletes. The same log shows it working as a non-root user
  (1,412 paths, 3.0 GiB freed).
- Disk use does not change: the retention policy is the same, only the timing moves.

**Accepted cost.** `dr:switch` on its own no longer reclaims space. Its garbage
(including the system generation it just pruned) waits for the next `hm:switch` or
`install.sh`.

## Decision 2 — Keep the flake's input sources out of the sweep (2026-12-04)

**Decision.** The home-manager generation includes a text file,
`~/.local/share/nix-macos-config/flake-inputs`, listing the store path of every flake
input's source, including transitive inputs. Nix scans the file for store paths, so
the generation references them and the final sweep (Decision 1) no longer deletes them.

**Reasoning.**

- Nothing in the built system or home generation refers to the input sources: they're
  only read during evaluation. So the final sweep deleted them, and the next run had
  to fetch them again before it could evaluate.
- Measured on a no-op `install.sh` on 2026-12-04, total time 45 s: downloading the
  nixpkgs source (`/nix/store/mg8l…-source`, this flake's own `nixpkgs` input) took
  12 s, and the sweep that deleted it again took 14 s (58 paths, 215 MiB). The path
  was gone right after the run.
- Disk cost is about the size of the input sources. They're needed again on the next
  run anyway, and a `nix flake update` swaps them out with the generation (the old
  sources become garbage once the new generation replaces the old one).

- The list is keyed and ordered by each input's `narHash`, not its `outPath`. With
  Determinate Nix's lazy trees, `outPath` at evaluation time is a placeholder that
  changes on every evaluation and is only rewritten to the real store path inside a
  derivation. A first version that ordered by it produced a different home generation
  on every evaluation (5 of 5 different), so every no-op switch rebuilt the generation.
- After the fix, a no-op `install.sh` took 31.6 s (2026-12-04): no source download, no
  rebuild, no generation pruned. Most of the rest is fixed cost: the sweep (12.3 s to
  free 15.7 MiB, so it's the root and store scan, not deletion), `nix store optimise`
  (5.5 s), and the unpinned CLIs (about 1–3 s). The 35 paths the sweep still deletes
  each run are those CLIs: the same `darwin-rebuild.drv` is rebuilt on every run.

**Accepted cost.** Roughly 200–300 MiB stays in the store between runs.

## Ruled out

| Option | Why not |
|---|---|
| Weekly launchd job (prune + gc) | macOS Background Task Management can mark a launchd job "disallowed" with no visible failure; this already happened to `org.nixos.activate-system` on a team Mac. Jobs built by nix-darwin show in Login Items as `sh` from an unidentified developer. Pre-approving them needs a company-level Intune profile. |
| Determinate Nixd's collector alone | It acts on disk pressure (keep 30 GB free, settle at 5–20% free) and never prunes generations. About 97 GB of collectable garbage built up over six months with it enabled (PR #28). |
| `nix.gc.automatic` (nix-darwin) | Asserts `nix.enable`, which is `false` under Determinate Nix. |
| `nix.gc` (home-manager) | On macOS the launchd agent receives `options` as one argv element, so `--delete-older-than 14d` is rejected (home-manager issue #7211, open as of 2026-11-09). |
| Keep both sweeps, change only `/nix-upgrade` | Fixes that one command and leaves a mid-install sweep in place for everything else. |
| Root the inputs from `install.sh` (`nix flake archive` + a manual GC root) | Changes the shared install script and leaves the root to be cleaned up by hand; a root in the home generation is replaced and collected automatically. |
| A symlink farm (`linkFarm`, or one `xdg.dataFile` entry per input) | Both iterate an attrset of inputs; any ordering derived from lazy-tree `outPath`s changes between evaluations and rebuilt the generation on every switch. A single sorted text file has no ordering to drift. |
| Root only `nixpkgs` | It was the largest re-fetch measured, but every input is read during evaluation; listing them one by one drifts when inputs change. |

## Deferred / revisit triggers

- **Keep more than one generation** (for example 14 days) — revisit if a bad bump
  ever needs a fast rollback. Estimated cost is one or two extra closures of about
  7 GiB each; not measured.
- **Scheduled cleanup** — revisit if teammates commonly go a month or more without
  switching, or if an MDM profile pre-approving the `org.nixos` and
  `systems.determinate` launchd label prefixes is put in place.
- **Disable Determinate Nixd's collector** — its docs advise against running a
  second collector. It is left on as a disk-pressure backstop; revisit if the two
  are ever seen to conflict.
- **`install.sh` re-downloads its own tooling each run** (322 MiB on 2026-11-16)
  because `nix run nix-darwin` and `nix run home-manager/master` are unpinned and the
  final sweep removes them. Decision 2 fixes the larger part of this (the flake's own
  input sources); the CLIs themselves still re-fetch. Building the CLI took 3.5 s on
  the 2026-12-04 no-op run. Pinning them means changing the shared install script;
  revisit if that becomes a noticeable share of install time.
- **Sweep cost on no-op runs** (12–14 s even when it frees under 20 MiB) — revisit if
  install time matters more: e.g. skip the sweep and `optimise` when no generation was
  pruned.
