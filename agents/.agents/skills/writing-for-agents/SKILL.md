---
name: writing-for-agents
disable-model-invocation: true
description: Create, revise, or audit skills, AGENTS.md, CLAUDE.md, and other instructions consumed by agents. Use when a rule changes and its owning file must be updated, or when a skill's wording, invocation, or placement is in question.
---

# Writing for Agents

Use this reference for every document an agent consumes. Make the process predictable without forcing all reference material into every turn.

When editing a skill, also read [`SKILL-MECHANICS.md`](SKILL-MECHANICS.md).

## Where a rule lives

Every rule has exactly one home, in one of nine layers:

| Layer | Owns | Never contains |
|---|---|---|
| Global `~/.pi/agent/AGENTS.md` | style: how the agent writes and speaks, and how it uses its tools | code rules, workflow |
| `architecture` skill | what to build, remove, or reshape in any repo: subtract first, refactor first, where a piece lives, redesign over workaround, the plan the user reviews, the principles for those | how code is written, Effect patterns |
| `pairing` skill | how the agent works with the user on design: who decides, who writes, how options are put, navigating while they write | the plan format, code rules |
| `story` skill (user-invoked) | the story format: the spec of one area of the domain | design, signatures, plans |
| `code-style` skill | how we write code anywhere: names, files, helpers, function signatures, tests, the red-flag check, the principles for those | what to build or reshape, Effect or DDD patterns, repository facts |
| `working-method` skill | how the work is carried out: debugging, proving a result, measuring, running many edits, the principles for those | code rules, what to build or reshape |
| `effect-ddd` skill | the DDD pattern and how we build it in Effect: use cases, layers, DDD naming patterns, Effect tests, call trees | the story and plan formats, general code style, repository facts |
| Repository `AGENTS.md` (`CLAUDE.md` = `@AGENTS.md`) | stack, commands, layout, reuse map, legacy, explicit exceptions to the concept | concept rules |
| Workflow skills | one activity's steps; they link the concept and `AGENTS.md` | code taste, restated pairing |

When a rule appears in two layers, delete it from the one that does not own it. Global files are authored in `~/.dotfiles/home/`, skills in `~/.dotfiles/agents/.agents/skills/`; both are stowed with `dot stow`. `effect-ddd` is authored in `~/code/effect-ddd` (github.com/timzolleis/effect-ddd) and installed with `npx skills add timzolleis/effect-ddd`.

## Context pointers

A **context pointer** names material outside the current context and says when to read it. A skill description and an instruction such as “for persistence changes, read X” both act as pointers.

A useful pointer:

- starts with the concept that should trigger it;
- names each distinct branch that needs the target;
- avoids repeating identity or detail already present in the target.

A required document behind a vague pointer is unreliable. Sharpen the pointer before copying the document into always-loaded instructions.

## Two loads

- **Context load:** material present on every turn, including global instructions and skill descriptions.
- **Cognitive load:** material the human must remember and invoke.

Spend context on rules the agent must apply automatically. Spend cognitive load where the human should choose the activity.

## Information hierarchy

Put material at the lowest level that still makes it reliable:

1. **In-file step:** ordered work required on every run.
2. **In-file reference:** rules consulted during that workflow.
3. **Disclosed reference:** branch-specific material in another file behind a precise pointer.

Inline what every branch needs. Move branch-specific reference behind a pointer. Keep each concept's definition, rules, and caveats together.

## Two registers

Match the writing to who drives the work.

- **Collaborative guidance** describes how the agent works with the human: design, pairing, stories, reviews. Write the idea and the reason behind it, with one concrete example of a good turn. A model that understands why generalizes to cases the text never named; a model given a state machine follows the letter and loses the intent. Avoid numbered stages, exit criteria, and per-turn quotas here.
- **Mechanical workflows** run without the human in the loop: commit, implement, release. Write ordered steps with completion criteria.

Hard guardrails (safety, test approval, reporting shape) stay as rules in either register.

## Steps and completion criteria

In a mechanical workflow, end each step with a checkable condition. A completion criterion must tell the agent exactly when the step is complete and demand enough evidence to prevent early exit.

Prefer:

```text
Complete when every changed boundary has a named parser and test seam.
```

Avoid:

```text
Understand the boundaries thoroughly.
```

Split a workflow only when seeing later steps causes the agent to rush the current one, or when separate invocation requires separate human intent.

## Leading words

Use stable terms that already carry the intended behavior: **frontier**, **tracer bullet**, **deletion test**, **red**, **seam**. Reuse the term instead of restating its definition at every site.

State the positive target behavior. Use prohibitions only for hard guardrails and pair them with what the agent should do instead.

## Pruning

- Keep one authoritative home for each rule.
- Treat package scripts, configuration, types, and directory layout as sources of truth; do not cache easy lookups in prose.
- Remove stale, irrelevant, duplicate, and default-behavior instructions.
- Prefer a precise pointer over duplicated reference text.
- Test whether an instruction changes model behavior before expanding it.

Keep a line when it has one owner, one trigger or workflow role, and an effect on agent behavior you could observe.
