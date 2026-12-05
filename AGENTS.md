For the dual-mode (dongle/standalone) work: the code and its general design live in the zmk-dual-mode module (`~/github/zmk-dual-mode`, follow its docs/PLAN.md and docs/SPEC.md); docs/dual-mode/ here keeps the Corne-specific notes and the history up to PLAN 6.7.
For the XIAO screen dongle (term_screen) work, follow docs/term-screen/PLAN.md and docs/term-screen/SPEC.md.
Build inside `nix develop` with `just build <target>`; never flash hardware. A change to Markdown files or `opencode.json` only needs no build, and CI skips it.

## Related repos

This repo is the owner's Corne config and the place every firmware is built. The modules it uses are separate repos, cloned next to it under `~/github`. `config/west.yml` pins the firmware modules (zmk-helpers and zmk-auto-layer follow `main`); the copies west fetches into this repo (`zmk-dual-mode/`, `zmk-term-screen/`, `nice-view-art/`, …) are gitignored and read-only, so make changes in the clones below.

- `~/github/zmk-dual-mode`: the dongle/standalone switching module. Has its own AGENTS.md, PLAN and SPEC. Build with `DUAL_MODE_DIR=~/github/zmk-dual-mode just build all`.
- `~/github/zmk-term-screen`: the terminal-style screen on the XIAO dongle, a fork of zmk-dongle-screen (YADS). Its PLAN and SPEC live here in `docs/term-screen/`. Build with `TERM_SCREEN_DIR=~/github/zmk-term-screen just build xiao_ble`, or `just sim` for the simulator. Open PRs with `--repo appleboblin/zmk-term-screen`.
- `~/github/nice-view-custom`: the nice!view screens on both halves. The GitHub repo is now `appleboblin/nice-view-art`.
- `~/github/term-screen-case`: the 3D-printed retro monitor case (OpenSCAD) for the XIAO dongle.
- `~/github/notes`: the owner's SilverBullet notes, with pages on this keyboard in `projects/keyboards/`.

## Git workflow

- Never commit or push to `main`. Every change goes through a pull request on a branch.
- Never run force pushes or history rewrites (`reset --hard`, `rebase`, `commit --amend`, `filter-*`), or commands that throw away uncommitted work (`clean -f`, `checkout -f`/`--`, `restore`). Print the exact command for the owner to run and say why it's needed.

## Commit and PR style

Write for someone who hasn't read the SPEC or PLAN docs.

- PRs are squash-merged. The PR title and description become the commit message, and GitHub adds "(#N)" to the title, so the owner can merge on GitHub without editing anything.
- PR title: a short, plain summary of what changed, e.g. "Show held modifiers on the XIAO screen". Leave out section numbers and spec codes.
- PR description: a few short bullets, one per change, saying what changed and why in plain words. A PLAN item, a pinned commit or a firmware size can go in a bullet when it helps. No headings, no diff blocks: GitHub already shows the changes.
- Commits on the branch follow the same style: a short summary line and an optional bullet body, then the credit lines below.

## Reviews and merging

- A PR can be reviewed by a different model from the one that wrote it, in Claude Code or OpenCode. The reviewer posts its review as a PR comment (`gh pr comment <N> --body …`) ending with its `Reviewed-by:` line. Fixes the review asks for go in new commits on the same branch, each with the fixer's `Co-Authored-By:` line.
- Merge with a squash. The owner usually merges on GitHub without editing anything. A model that merges, when asked to, may write a better squash message with `gh pr merge <N> --squash --subject … --body …`, for example after many commits: same format as a PR description, ending with every `Co-Authored-By:` line from the branch's commits, because GitHub doesn't add them to a message passed this way.
- After merging a module PR (zmk-dual-mode, zmk-term-screen, nice-view-art), move its pin in `config/west.yml` here in a separate PR.

## Credit lines

Every model that worked on a PR signs it with its own credit line, using its own model name and the address of the tool running it:

| Tool        | Address                 |
| ----------- | ----------------------- |
| Claude Code | `noreply@anthropic.com` |
| OpenCode    | `noreply@opencode.ai`   |

Running in a tool that isn't listed? Ask the owner for its address and add a row here in the same PR.

| You…                                                                   | Your line, at the end of…                        |
| ---------------------------------------------------------------------- | ------------------------------------------------ |
| wrote or changed files in a commit, including fixes a review asked for | that commit: `Co-Authored-By: <model> <address>` |
| posted a comment on a PR: a review, a follow-up, a reply               | that comment: `Reviewed-by: <model> <address>`   |

e.g. `Co-Authored-By: DeepSeek V4.1 Flash 1017 <noreply@opencode.ai>`, `Reviewed-by: Claude Opus 5.5 <noreply@anthropic.com>`. When several models wrote a commit, it ends with one `Co-Authored-By:` line per model. A credit line belongs to the model it names: write and change only your own, and leave other models' lines and comments exactly as they wrote them.

`Reviewed-by:` is how the owner tells which model said what in a PR's conversation, so it lives on comments only. The PR description carries no credit lines at all: it becomes the squash commit's message and ends with its last bullet, and GitHub adds the commits' `Co-Authored-By:` lines when it squashes.

Credit lines are the only sign-off: no "Generated with Claude Code" line and no `Claude-Session:` line.
