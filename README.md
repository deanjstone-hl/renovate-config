# renovate-config

The shared [Renovate](https://docs.renovatebot.com/) preset for every repo of `deanjstone` and `deanjstone-hl`. Renovate does the dependency work: it opens security fixes at once and merges them, opens minor and patch updates weekly and merges them, and holds every major update on the *Dependency Dashboard* until someone ticks its box. No agent spends tokens on a dependency bump.

## Use it

Put this `renovate.json` at the root of a repo:

```json
{
  "extends": ["github>deanjstone-hl/renovate-config"]
}
```

The preset is `default.json` in this repo. It lives in a public repo because the Mend Renovate app reads a preset with the token of the account that owns the repo being scanned, and a private preset repo is not reliably readable from the other account.

## What it does

| Update | Opens | Merges |
| --- | --- | --- |
| Security fix (GitHub Dependabot alert or OSV) | At once, no ticked box, not scheduled, not grouped | Renovate, once every check is green (a minor or patch fix) |
| Minor and patch | Before 06:00 on Monday (Sydney), one group per ecosystem, no ticked box | Renovate, once every check is green (not `@ui-sdk/*`, a person merges it) |
| Major | Only after its box is ticked on the dashboard | Never. A person merges it |
| Everything else (`pin`, `digest`, `replacement`) | Only after its box is ticked | Never |

- **Automerge.** `automergeType: "pr"` (a PR, never a push to `main`), `automergeStrategy: "rebase"` and `platformAutomerge: false`. Renovate merges the PR itself once the branch is green and up to date. It never sets `ignoreTests`, so a repo with no checks never automerges. GitHub's native auto-merge stays off because no repo has `allow_auto_merge` or required status checks, and the Renovate docs warn that native automerge without required checks can merge a red PR.
- **Security fixes ignore the schedule and the group.** Renovate forces the `vulnerabilityAlerts` object over every `packageRules` entry, so a security PR opens at once, on its own, and automerges only through the minor and patch rule. **A security fix that is a major jump opens without a ticked box** (the forced `dependencyDashboardApproval: false` beats the major rule), and still never automerges. Do not set `automerge` inside `vulnerabilityAlerts`: it would automerge that major too.
- **npm release age.** `minimumReleaseAge: "3 days"` for npm, so an unpublished or malicious version is not merged unattended. A security fix skips the wait.
- **`@ui-sdk/*` gets its own PR and never automerges.** Minor and patch `@ui-sdk` updates sit outside the npm group, open on the same Monday schedule, and wait for a person, so a consumer moves to a new UI SDK beta only after `frontend`'s registry has.
- **`prCreation` is left at its default on purpose.** Renovate's docs forbid `prCreation: "approval"` beside `dependencyDashboardApproval: true`.
- **Dependency Dashboard.** Still on. It lists majors, deprecations, failed lookups and unresolved OSV findings. `dependencyDashboardApproval` is `true` for everything except minor, patch and security fixes.
- **Dependabot.** Detection only (alerts feed `vulnerabilityAlerts`). Dependabot security updates and `dependabot.yml` stay off, so Renovate is the only PR opener.
- **Managers.** npm (including pnpm), Python (`pip_requirements`, `pip_setup`, `pep621` for `pyproject.toml` and uv) and GitHub Actions. Nothing else runs.
- **Dashboard labels.** `type:chore`, `mode:afk`, `wave:later`.
- **Commits.** `chore(deps): ...`, so a merged update never triggers a release.
- **README guard.** `prBodyNotes` puts `README: not needed because this is an automated dependency update.` in every PR body, so a repo that vendors the README guard passes it without hand-adding the waiver.
- **Timezone.** `Australia/Sydney`.

Open risk: Renovate treats `0.x` minor bumps as `minor`, so they automerge too. The Renovate docs suggest `matchCurrentVersion: "!/^0/"` to stop that; it is not set here.

## Check

```bash
bash scripts/check.sh
```

It asserts each decision above with `jq`, then validates the file with `renovate-config-validator --strict` from a pinned `renovate` release (at least two weeks old). CI runs it on every push to `main` and every pull request. It checks the config, it does not prove a live run: Renovate needs a token for that.

## Install (owner step)

The preset does nothing until the Mend Renovate GitHub app is installed on each account. Renovate also needs `read` permission for Dependabot alerts and the repo's Dependabot alerts on, for `vulnerabilityAlerts` to see them. See the Resolution on [argus-config#1660](https://github.com/deanjstone-hl/argus-config/issues/1660) for the clicks.
