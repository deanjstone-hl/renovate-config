#!/usr/bin/env bash
# The repo's local check, run by CI on every push to main and pull request: asserts the shared
# preset says what the owner decided (Renovate merges security fixes and weekly minor/patch groups
# once every check is green, majors wait for a ticked box and never automerge), then validates it
# with Renovate's own validator. Run it before every push: bash scripts/check.sh
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
preset="$root/default.json"
renovate_version="44.257.5"

failures=0

# assert <description> <jq filter that must print true>
assert() {
  local description="$1" filter="$2" result
  result=$(jq -r "$filter" "$preset" 2>/dev/null || echo "jq-error")
  if [ "$result" = "true" ]; then
    echo "ok   $description"
  else
    echo "FAIL $description"
    failures=$((failures + 1))
  fi
}

if [ ! -f "$preset" ]; then
  echo "FAIL default.json is missing" >&2
  exit 1
fi

assert "the file is valid JSON with no comments" '. | type == "object"'
assert "the dashboard is enabled" '.dependencyDashboard.enabled == true'
assert "everything not listed below still waits for a ticked box (dependencyDashboardApproval)" '.dependencyDashboardApproval == true'
assert "prCreation is not approval (the docs forbid it beside dependencyDashboardApproval)" '(.prCreation // "immediate") != "approval"'
assert "a vulnerability fix opens without a ticked box" '.vulnerabilityAlerts.dependencyDashboardApproval == false'
assert "vulnerabilityAlerts does not set automerge (it is forced over every packageRule, a major security fix would automerge)" '(.vulnerabilityAlerts | has("automerge")) | not'
assert "vulnerabilityAlerts does not set a schedule (security fixes are never scheduled)" '(.vulnerabilityAlerts | has("schedule")) | not'
assert "OSV vulnerability alerts are on" '.osvVulnerabilityAlerts == true'
assert "OSV findings are listed on the dashboard" '.dependencyDashboard.osvVulnerabilitySummary == "unresolved"'
assert "the timezone is Australia/Sydney" '.timezone == "Australia/Sydney"'
assert "the dashboard carries type:chore, mode:afk and wave:later" '(.dependencyDashboard.labels // []) | sort == ["mode:afk", "type:chore", "wave:later"]'
assert "only npm, Python and GitHub Actions managers run" '(.enabledManagers // []) | sort == ["github-actions", "npm", "pep621", "pip_requirements", "pip_setup"]'
assert "npm minor and patch updates are grouped" 'any(.packageRules[]?; .matchManagers == ["npm"] and (.matchUpdateTypes | sort) == ["minor", "patch"] and (.groupName | type) == "string")'
assert "Python minor and patch updates are grouped" 'any(.packageRules[]?; (.matchManagers | sort) == ["pep621", "pip_requirements", "pip_setup"] and (.matchUpdateTypes | sort) == ["minor", "patch"] and (.groupName | type) == "string")'
assert "GitHub Actions minor and patch updates are grouped" 'any(.packageRules[]?; .matchManagers == ["github-actions"] and (.matchUpdateTypes | sort) == ["minor", "patch"] and (.groupName | type) == "string")'
assert "automerge opens PRs, never pushes to main (automergeType pr)" '.automergeType == "pr"'
assert "automerge uses the rebase strategy" '.automergeStrategy == "rebase"'
assert "Renovate merges itself, not GitHub native auto-merge (no repo has required checks or allow_auto_merge)" '.platformAutomerge == false'
assert "every PR body carries the README guard waiver line" '.prBodyNotes == ["README: not needed because this is an automated dependency update."]'
assert "ignoreTests is never on (automerge waits for every check)" '(.ignoreTests // false) == false'
assert "minor and patch updates automerge with no ticked box, on a Monday before 06:00 schedule" 'any(.packageRules[]?; (.matchUpdateTypes | sort) == ["minor", "patch"] and .automerge == true and .dependencyDashboardApproval == false and .schedule == ["* 0-5 * * 1"] and (has("groupName") | not))'
assert "no automerge rule matches anything but minor and patch" 'all(.packageRules[]? | select(.automerge == true); (.matchUpdateTypes // []) | sort == ["minor", "patch"])'
assert "npm updates wait 3 days after release" 'any(.packageRules[]?; .matchDatasources == ["npm"] and .minimumReleaseAge == "3 days")'
assert "major updates need a ticked box, never automerge, and are the last rule" '(.packageRules | last) | (.matchUpdateTypes == ["major"] and .dependencyDashboardApproval == true and .automerge == false)'
assert "@ui-sdk has its own npm minor/patch group and never automerges" 'any(.packageRules[]?; .matchManagers == ["npm"] and .matchPackageNames == ["@ui-sdk/**"] and (.matchUpdateTypes | sort) == ["minor", "patch"] and .automerge == false and (.groupName | type) == "string" and .groupName != "npm (minor and patch)")'
assert "the @ui-sdk rule comes after the minor/patch automerge rule, so automerge stays off" '([.packageRules[] | (.automerge == true and (.matchUpdateTypes | sort) == ["minor", "patch"])] | index(true)) as $automerge | ([.packageRules[] | .matchPackageNames == ["@ui-sdk/**"]] | index(true)) as $ui | ($ui > $automerge)'
assert "commits are chore(deps) so no update triggers a release" '.semanticCommits == "enabled" and .semanticCommitType == "chore" and .semanticCommitScope == "deps"'

workflow="$root/.github/workflows/check.yml"
if grep -q 'runs-on: ubuntu-latest' "$workflow" && ! grep -q 'self-hosted' "$workflow"; then
  echo "ok   check.yml runs on ubuntu-latest with no self-hosted label"
else
  echo "FAIL check.yml runs on ubuntu-latest with no self-hosted label"
  failures=$((failures + 1))
fi

if grep -q 'deanjstone' "$preset"; then
  echo "FAIL default.json names no owner or org"
  failures=$((failures + 1))
else
  echo "ok   default.json names no owner or org"
fi

if [ "$failures" -ne 0 ]; then
  echo "check: $failures assertion(s) failed" >&2
  exit 1
fi

# The validator treats any file not named like a repo config as global config, so it checks a
# copy named renovate.json: a preset has the shape of a repo config.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cp "$preset" "$scratch/renovate.json"
echo "validating default.json with renovate@$renovate_version"
npx --yes --package "renovate@$renovate_version" -- renovate-config-validator --strict "$scratch/renovate.json"

echo "check: pass"
