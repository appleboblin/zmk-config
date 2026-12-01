For the dual-mode (dongle/standalone) work: the code and its general design live in the zmk-dual-mode module (`~/github/zmk-dual-mode`, follow its docs/PLAN.md and docs/SPEC.md); docs/dual-mode/ here keeps the Corne-specific notes and the history up to PLAN 6.7.
For the XIAO screen dongle (term_screen) work, follow docs/term-screen/PLAN.md and docs/term-screen/SPEC.md.
Build inside `nix develop` with `just build <target>`; never flash hardware.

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
