---
name: review
description: Review a PR, diff, or feature against its requirement and, in Effect code, effect-ddd. Runs the host's checks first, then reads what checks can't catch. Works as a reviewer sub-agent reporting to an orchestrator.
disable-model-invocation: true
---

# Review

1. **Resolve the target.** A PR number or URL: `gh pr view` for the body, `gh pr diff` for the change. Nothing or "diff": uncommitted changes, including new files. A path or feature name: its files. Complete when every changed file is listed.
2. **Run the checks** that the repository's `AGENTS.md` names. A failing check is the first finding, verbatim, and the review stops there.
3. **Read before the diff.** First find the requirement: the behavior the PR body or its issue says the change builds. When none is stated, that is a finding. Then read the repository's `AGENTS.md` and `~/.pi/agent/AGENTS.md` (`# Structure and naming`, `# Principles`). In Effect code, also read `~/.agents/skills/effect-ddd/SKILL.md` and the reference for each layer the change touches:

   | Layer | Reference |
   |---|---|
   | `domain/` | `model.md`, `rules.md`, `access.md` |
   | repository, `infrastructure/` | `repository.md` |
   | `application/` | `use-cases.md` |
   | `view/` | `views.md` |
   | `http/` | `http.md` |
   | UI | `client.md` |
   | tests | `testing.md` |

4. **Follow each changed path end to end**, from the route to the response. For each file, ask whether every decision in it belongs to that file's layer. A rule or gate inside an adapter, a feature concept in `lib/`, or UI state the host's primitives already hold are all misplaced. Check that every changed behavior has a test and that the code does what the PR says. Check that nothing is added without a reader in the change.
5. **Question the whole change.** Can it be simpler? Does it harden against cases the requirement doesn't have? Are the types as strict as they can be? Does it work around a design that should be reshaped instead? When throwing much of it away would give a better result, say so.
6. **Report**, most severe first:
   - **Blocking:** breaks the requirement, effect-ddd, or the repository's `AGENTS.md`.
   - **Should fix:** works, but costs something (performance, a missing test, a weak type).
   - **Nit:** everything else.

   One line per finding: `file:line`, what is wrong, the rule it breaks, and the fix. `approve` only with no Blocking findings. When a finding recurs across PRs, name the lint or type check that would catch it.

## Reporting to an orchestrator

When another agent started you, the first line of your reply is the verdict, `approve` or `changes requested`. Then list the Blocking findings and give the path of the full report, `/tmp/review-<branch>.md`. A design finding that reaches past this change goes under **Design** in the report, with its options and no pick. Edit nothing, and post nothing to GitHub.
