For the dual-mode (dongle/standalone) work: the code and its general design live in the zmk-dual-mode module (`~/github/zmk-dual-mode`, follow its docs/PLAN.md and docs/SPEC.md); docs/dual-mode/ here keeps the Corne-specific notes and the history up to PLAN 6.7.
For the XIAO screen dongle (term_screen) work, follow docs/term-screen/PLAN.md and docs/term-screen/SPEC.md.
Build inside `nix develop` with `just build <target>`; never flash hardware.

## Related repos

This repo is the owner's Corne config and the place every firmware is built. The modules it uses are separate repos, cloned next to it under `~/github`. `config/west.yml` pins each one; the copies west fetches into this repo (`zmk-dual-mode/`, `zmk-term-screen/`, `nice-view-art/`, …) are gitignored and read-only, so make changes in the clones below.

- `~/github/zmk-dual-mode`: the dongle/standalone switching module. Has its own CLAUDE.md, PLAN and SPEC. Build with `DUAL_MODE_DIR=~/github/zmk-dual-mode just build all`.
- `~/github/zmk-term-screen`: the terminal-style screen on the XIAO dongle, a fork of zmk-dongle-screen (YADS). Its PLAN and SPEC live here in `docs/term-screen/`. Build with `TERM_SCREEN_DIR=~/github/zmk-term-screen just build xiao_ble`, or `just sim` for the simulator. Open PRs with `--repo appleboblin/zmk-term-screen`.
- `~/github/nice-view-custom`: the nice!view screens on both halves. The GitHub repo is now `appleboblin/nice-view-art`.
- `~/github/term-screen-case`: the 3D-printed retro monitor case (OpenSCAD) for the XIAO dongle.
- `~/github/notes`: the owner's SilverBullet notes, with pages on this keyboard in `projects/keyboards/`.

After a module PR merges, move its pin in `config/west.yml` here in a separate PR.

## Git workflow

- Never commit or push to `main`. Every change goes through a pull request on a branch.
- Never run force pushes or history rewrites (`reset --hard`, `rebase`, `commit --amend`, `filter-*`), or commands that throw away uncommitted work (`clean -f`, `checkout -f`/`--`, `restore`). Print the exact command for the owner to run and say why it's needed.

## Commit and PR style

Write for someone who hasn't read the SPEC or PLAN docs.

- PRs are squash-merged. The PR title and description become the commit message, and GitHub adds "(#N)" to the title, so the owner can merge on GitHub without editing anything.
- PR title: a short, plain summary of what changed, e.g. "Show held modifiers on the XIAO screen". Leave out section numbers and spec codes.
- PR description: a few short bullets, one per change, saying what changed and why in plain words. A PLAN item, a pinned commit or a firmware size can go in a bullet when it helps. No headings, no diff blocks: GitHub already shows the changes.
- Don't put a `Co-Authored-By` or "Generated with Claude Code" line in the PR description. GitHub copies the co-author line from the commits, so it would appear twice.
- Commits on the branch follow the same style: a short summary line, an optional bullet body, and a final `Co-Authored-By: Claude …` line.
- When Claude merges, it may write a better squash message with `gh pr merge --squash --subject … --body …`, for example after many commits. Use the same format and end the body with the `Co-Authored-By` line, because GitHub doesn't add it to a message passed this way.
