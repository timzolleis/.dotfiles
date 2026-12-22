---
name: effect-ddd
description: Design, implement, and review Effect 4 TypeScript features. Use for domain decisions, application workflows, repositories, HTTP handlers, and their tests.
---

# Effect DDD

Start with a sentence a person using the product would recognize.

> A manager archives a reason so parents can no longer choose it. Existing absences still show the reason.

That last sentence matters. It tells us what to keep, which list should change, and what to test. Find out what the user means before choosing types. Ask about missing behavior when different answers would change the design.

## Naming

Use established product and engineering terms. When unsure, look at how people describe the action and what comparable code calls it. People join groups and confirm their email. Carry those words through the action, state, and event.

| Avoid | Prefer |
| --- | --- |
| `EmailProof` | `EmailConfirmation` |
| `AwaitingEmailProof` | `AwaitingEmailConfirmation` |
| `proveEmail` | `confirmEmail` |
| `EnterGroupCommand` | `JoinGroupCommand` |
| `GroupEnteredEvent` | `GroupJoinedEvent` |
| `MoreThanTwoOptionsError` | `OptionLimitExceededError` |
| `AddressResolutionOutcome` | `AddressValidationResult` when checking validity |
| `claimDay` | `createRemoteAbsenceRecord` when creating a record |
| `visibilityFor` | `createVisibilityFromActor` |
| `findById` | `findAbsenceById` |

**Name the concept.** An option limit can change. Put `limit` and `count` in the error fields so the name stays accurate. Preserve distinctions callers act on, such as a missing end date versus an end date before the start.

**Make names searchable.** Read the call without its arguments. A module qualifier can supply the subject in `AbsenceReason.archive`. The receiver supplies it in `reasons.archive(request)`.

**Question the abstraction.** If the name needs an explanation, try the words from the explanation. If it still feels awkward, check whether the concept combines separate responsibilities or introduces a distinction nobody uses.

## Give each idea a home

| Question | Usual home |
| --- | --- |
| What makes a name valid? | A schema |
| May this person archive this reason? | A pure function returning `Result` |
| What do we need to load and save? | An `Effect.fn` method on an application service |
| What talks to the database? | A repository behind a `Context.Service` |
| Which implementation do we run? | A `Layer` at the entry point |
| What can a parent choose? | A scoped view |

Use only the pieces the story needs. A calculation can be a function. A read can be a query. Archive and restore are separate actions even when both update `archivedAt`. Keep one edit together while its fields share the same rules.

## One small example

These snippets illustrate a new state-based write. Follow the host's existing contracts when changing a feature, including any required events.

In the domain, take the facts as values. Return what becomes true.

```ts
export const archive = ({ reason, actor, now }: {
  readonly reason: ActiveAbsenceReason
  readonly actor: AbsenceReasonActor
  readonly now: DateTime.Utc
}) =>
  Result.gen(function* () {
    yield* requireManagementPermission({ actor })
    return ArchivedAbsenceReason.make({
      ...reason,
      _tag: 'ArchivedAbsenceReason',
      archivedAt: now,
    })
  })
```

## Application services

Group related workflows for one domain concept in one service file. Implement each use case as a named `Effect.fn` inside `make`. Acquire shared ports once when the layer builds. Read the clock and load records on each call.

```ts
export class AbsenceReasonService extends Context.Service<AbsenceReasonService>()(
  'AbsenceReasonService',
  {
    make: Effect.gen(function* () {
      const repository = yield* AbsenceReasonRepository

      const archive = Effect.fn('AbsenceReasonService.archive')(
        function* ({ organizationId, absenceReasonId, actor }: ArchiveAbsenceReasonRequest) {
          const reason = yield* repository.findActiveAbsenceReasonById({
            organizationId,
            absenceReasonId,
          })
          const now = yield* DateTime.now
          const archived = yield* Effect.fromResult(AbsenceReason.archive({ reason, actor, now }))
          yield* repository.update({ before: reason, after: archived })
        },
      )

      return { archive }
    }),
  },
) {
  static readonly layerNoDeps = Layer.effect(this, this.make)
  static readonly layer = this.layerNoDeps.pipe(Layer.provide(AbsenceReasonRepositoryLive))
}
```

Here `AbsenceReason` is the domain module. The find returns an active reason or a typed failure. The write checks that the decision still applies.

Add restore beside archive and return `{ archive, restore }`. Let Effect infer the service shape, each method's errors and the layer's requirements. Extract a workflow when its complexity warrants a separate file. Keep scoped read queries on a view.

## Working in a repository

Read the host's instructions first. Reuse its identity, authorization, tenant scope, IDs, event delivery, and testing tools. Keep existing features working in their current style unless migration is part of the task. Check APIs against the installed Effect 4 source.

Keep domain code pure and safe to share with the browser. Application workflows depend on ports. Infrastructure implements them. HTTP handlers, subscribers, and jobs supply dependencies. Follow the host's folder layout and create files as they earn a purpose.

## Read as needed

- [Modeling](model.md) covers values, states, rules, and events.
- [Persistence](repository.md) covers scoped reads, guarded writes, retries, and reliable publication.
- [HTTP and clients](http.md) covers actors, visibility, dependency wiring, errors, and optimistic updates.
- [Testing](testing.md) covers how to check a decision, a workflow, or a boundary.

When reviewing, read the use case aloud. Can you tell what someone wanted, why it might be refused, and what changes if it succeeds?
