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
| `archive` | `archiveAbsenceReason` |

**Name the concept.** An option limit can change. Put `limit` and `count` in the error fields so the name stays accurate. Preserve distinctions callers act on, such as a missing end date versus an end date before the start.

**Make names searchable.** Read the call without its arguments. Name every operation with its object, `archiveAbsenceReason`, and use that one name for the endpoint, the service method, and the domain function. One search then finds the whole path. A module or receiver in front, as in `AbsenceReason.archive` or `reasons.archive`, does not replace the object.

**Question the abstraction.** If the name needs an explanation, try the words from the explanation. If it still feels awkward, check whether the concept combines separate responsibilities or introduces a distinction nobody uses.

## Give each idea a home

| Question | Usual home |
| --- | --- |
| What makes a name valid? | A schema |
| May this person archive this reason? | A pure function returning `Result` |
| What do we need to load and save? | An `Effect.fn` method on an application service |
| What talks to the database? | A repository behind a `Context.Service` |
| Which implementation do we run? | A `Layer` at the entry point |
| What can a parent choose? | A scoped view, one per audience |

Use only the pieces the story needs. A calculation can be a function. A read can be a query. Archive and restore are separate actions even when both update `archivedAt`. Keep one edit together while its fields share the same rules.

## One small example

These snippets illustrate a new state-based write. Follow the host's existing contracts when changing a feature, including any required events.

In the domain, take the facts as values. Return what becomes true.

```ts
import { DateTime, Result, Struct } from 'effect'

export const archiveAbsenceReason = ({
  reason,
  actor,
  now,
}: {
  readonly reason: ActiveAbsenceReason
  readonly actor: AbsenceReasonActor
  readonly now: DateTime.Utc
}) =>
  Result.gen(function* () {
    yield* requireManagementPermission({ actor })

    return ArchivedAbsenceReason.make({ ...Struct.omit(reason, ['_tag']), archivedAt: now })
  })
```

## Application services

Group related workflows for one domain concept in one service file. Implement each use case as a named `Effect.fn` inside `make`. Acquire shared ports once when the layer builds. Read the clock and load records on each call.

```ts
import { Context, DateTime, Effect, Layer } from 'effect'
import { SecureRandom } from 'effect/crypto'

export type AddAbsenceReasonRequest = {
  readonly organizationId: OrganizationId
  readonly name: AbsenceReasonName
  readonly actor: AbsenceReasonActor
}

export type ArchiveAbsenceReasonRequest = {
  readonly organizationId: OrganizationId
  readonly absenceReasonId: AbsenceReasonId
  readonly actor: AbsenceReasonActor
}

export class AbsenceReasonService extends Context.Service<AbsenceReasonService>()(
  'AbsenceReasonService',
  {
    make: Effect.gen(function* () {
      const repository = yield* AbsenceReasonRepository
      const random = yield* SecureRandom.SecureRandom

      return {
        addAbsenceReason: Effect.fn('AbsenceReasonService.addAbsenceReason')(function* ({
          organizationId,
          name,
          actor,
        }: AddAbsenceReasonRequest) {
          yield* Effect.fromResult(requireManagementPermission({ actor }))
          const uuid = yield* random.uuidV7()
          const absenceReasonId = AbsenceReasonId.make(uuid)
          yield* repository.insertAbsenceReason({
            after: ActiveAbsenceReason.make({ absenceReasonId, organizationId, name }),
          })

          return absenceReasonId
        }),
        archiveAbsenceReason: Effect.fn('AbsenceReasonService.archiveAbsenceReason')(function* ({
          organizationId,
          absenceReasonId,
          actor,
        }: ArchiveAbsenceReasonRequest) {
          const reason = yield* repository.findActiveAbsenceReasonById({
            organizationId,
            absenceReasonId,
          })

          const now = yield* DateTime.now
          const archived = yield* Effect.fromResult(archiveAbsenceReason({ reason, actor, now }))
          yield* repository.archiveAbsenceReason({ before: reason, after: archived })
        }),
      }
    }),
  },
) {}

export const AbsenceReasonServiceLayerNoDeps = Layer.effect(
  AbsenceReasonService,
  AbsenceReasonService.make,
)

export const AbsenceReasonServiceLayer = AbsenceReasonServiceLayerNoDeps.pipe(
  Layer.provide([SqlAbsenceReasonRepositoryLayer, SecureRandom.layerWebCrypto]),
)
```

Export layers from the module as `<Name>LayerNoDeps` and `<Name>Layer`, because a static layer cannot be tree-shaken. Turn on the Effect lint rule `effecttsgo/no-static-layer-on-service` (`@effect/tsgo` 0.80.0) to enforce this.

Inside the method, `archiveAbsenceReason` is the domain function. Define the methods in the returned object: a `const` of the same name would shadow the import. The find returns an active reason or a typed failure. The write checks that the decision still applies.

Add `restoreAbsenceReason` beside `archiveAbsenceReason`. Let Effect infer the service shape, each method's errors and the layer's requirements. Extract a workflow when its complexity warrants a separate file. Keep scoped read queries on a view.

A workflow that creates something generates the ID, with the host's generator when it has one, and returns it. Answer with the ID, or read the record back through the view when the client needs all of it.

The examples use short service keys such as `'AbsenceReasonService'`. Follow the host's form; Effect's `deterministic-keys` rule asks for package, file and class, and prints the key it expects.

## Build it in this order

Each step compiles against the one before. The linked page has the code.

| Step | Files | Page |
| --- | --- | --- |
| 1. Values, states, refusals | `domain/absence-reason/absence-reason.ts`, `absence-reason-error.ts` | [Modeling](model.md) |
| 2. Decisions, with their tests | `domain/absence-reason/absence-reason.ts` | above, [Testing](testing.md) |
| 3. The port | `domain/absence-reason/absence-reason-repository.ts` | [Persistence](repository.md) |
| 4. The service, tested on an in-memory repository | `application/absence-reason-service.ts` | above, [Testing](testing.md) |
| 5. The adapter and the view | `infrastructure/`, `view/` | [Persistence](repository.md), [Testing](testing.md) |
| 6. The endpoints, their errors, the controller | `http/` | [HTTP](http.md) |

## Working in a repository

Read the host's instructions first. Reuse its identity, authorization, tenant scope, IDs, event delivery, and testing tools. Keep existing features working in their current style unless migration is part of the task. Check APIs against the installed Effect 4 source.

Keep domain code pure and safe to share with the browser. Application workflows depend on ports. Infrastructure implements them. HTTP handlers, subscribers, and jobs supply dependencies. Follow the host's folder layout and create files as they earn a purpose.

## Read as needed

- [Modeling](model.md) covers values, states, rules, and events.
- [Persistence](repository.md) covers scoped reads, guarded writes, retries, and reliable publication.
- [HTTP and clients](http.md) covers actors, visibility, dependency wiring, errors, and optimistic updates.
- [Testing](testing.md) covers how to check a decision, a workflow, or a boundary.

When reviewing, read the use case aloud. Can you tell what someone wanted, why it might be refused, and what changes if it succeeds?
