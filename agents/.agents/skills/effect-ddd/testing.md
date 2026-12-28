# Testing

Start with the behavior that would hurt to lose. For “archive a reason”, a successful write alone misses half the story.

| Question | Smallest useful check |
| --- | --- |
| Can a manager archive it? | Call the pure function with a fixed instant. Check the archived value and time. |
| Can another member do it? | Change the actor. Check the forbidden error. |
| What will parents see? | Query the real adapter. The picker omits the reason and an existing absence still shows its name. |
| Can another organization reach it? | Try the same ID under a different organization. Check the read and verify the original row stays unchanged after a write attempt. |
| What if two people archive it? | Exercise the guarded write. Check the second outcome and, where required, that only one event committed. |

Choose the rows relevant to the change. Test each policy where it is decided.

## Plain functions need plain values

Build a valid example with the domain constructors. Vary one fact at a time. For a time limit, check the exact boundary and the first instant outside it. A domain test needs no database, clock service, or event history.

```ts
import { assert, describe, it } from '@effect/vitest'
import { DateTime, Result, Struct } from 'effect'

const now = DateTime.makeUnsafe('2026-03-02T08:00:00Z')

const manager: AbsenceReasonActor = {
  userId: UserId.make('manager'),
  mayManageAbsenceReasons: true,
}

const reason = ActiveAbsenceReason.make({
  absenceReasonId: AbsenceReasonId.make('0198b5c4-7e8a-7c3e-9d52-6a1f0e4b7c21'),
  organizationId: OrganizationId.make('school'),
  name: AbsenceReasonName.make('Dentist'),
})

describe('archiveAbsenceReason', () => {
  it('archives an active reason', () => {
    assert.deepStrictEqual(
      archiveAbsenceReason({ reason, actor: manager, now }),
      Result.succeed(
        ArchivedAbsenceReason.make({ ...Struct.omit(reason, ['_tag']), archivedAt: now }),
      ),
    )
  })

  it('refuses a member who may not manage reasons', () => {
    const member = { ...manager, mayManageAbsenceReasons: false }

    assert.deepStrictEqual(
      archiveAbsenceReason({ reason, actor: member, now }),
      Result.fail(AbsenceReasonForbiddenError.make({ action: 'manage', actorId: member.userId })),
    )
  })
})
```

## Workflows need their dependencies

Build the real service with its test dependencies. Use `provideMerge` to share the repository with fixtures and assertions.

```ts
import { assert, layer } from '@effect/vitest'
import { Array, Effect, HashMap, Layer, Option, Ref, Schema } from 'effect'
import { SecureRandom } from 'effect/crypto'

const AbsenceReasonRepositoryTest = Layer.effect(
  AbsenceReasonRepository,
  Effect.gen(function* () {
    const reasons = yield* Ref.make(HashMap.empty<AbsenceReasonId, AbsenceReason>())

    const findAbsenceReasonById = Effect.fnUntraced(function* ({
      organizationId,
      absenceReasonId,
    }: FindAbsenceReasonByIdInput) {
      const all = yield* Ref.get(reasons)
      const found = HashMap.get(all, absenceReasonId)
      // Lets a concurrent caller read the same state before either writes.
      yield* Effect.yieldNow

      return Option.isSome(found) && found.value.organizationId === organizationId
        ? found.value
        : yield* AbsenceReasonNotFoundError.make({ absenceReasonId })
    })

    return AbsenceReasonRepository.of({
      findAbsenceReasonById,
      findActiveAbsenceReasonById: Effect.fnUntraced(function* (input) {
        const found = yield* findAbsenceReasonById(input)

        return Schema.is(ActiveAbsenceReason)(found)
          ? found
          : yield* AbsenceReasonAlreadyArchivedError.make({
              absenceReasonId: found.absenceReasonId,
            })
      }),
      insertAbsenceReason: ({ after }) =>
        Ref.update(reasons, (all) => HashMap.set(all, after.absenceReasonId, after)),
      // Like the database's `where`: the check and the write are one step.
      archiveAbsenceReason: ({ after }) =>
        Ref.modify(reasons, (all) => {
          const isActive = HashMap.get(all, after.absenceReasonId).pipe(
            Option.exists(Schema.is(ActiveAbsenceReason)),
          )

          return [isActive, isActive ? HashMap.set(all, after.absenceReasonId, after) : all]
        }).pipe(
          Effect.filterOrFail(
            (saved) => saved,
            () =>
              AbsenceReasonAlreadyArchivedError.make({ absenceReasonId: after.absenceReasonId }),
          ),
          Effect.asVoid,
        ),
    })
  }),
)

const TestLayer = AbsenceReasonServiceLayerNoDeps.pipe(
  Layer.provideMerge(AbsenceReasonRepositoryTest),
  Layer.provide(SecureRandom.layerWebCrypto),
)

layer(TestLayer)('AbsenceReasonService', (it) => {
  it.effect('archives a reason for exactly one of two managers', () =>
    Effect.gen(function* () {
      const reasons = yield* AbsenceReasonService
      const repository = yield* AbsenceReasonRepository
      const { organizationId, name } = reason
      const absenceReasonId = yield* reasons.addAbsenceReason({
        organizationId,
        name,
        actor: manager,
      })

      const archive = reasons.archiveAbsenceReason({
        organizationId,
        absenceReasonId,
        actor: manager,
      })
      const outcomes = yield* Effect.all([archive, archive], { concurrency: 2, mode: 'result' })
      const refusals = Array.getFailures(outcomes)
      assert.deepStrictEqual(refusals, [
        AbsenceReasonAlreadyArchivedError.make({ absenceReasonId }),
      ])

      const saved = yield* repository.findAbsenceReasonById({ organizationId, absenceReasonId })
      assert.isTrue(Schema.is(ArchivedAbsenceReason)(saved))
    }),
  )
})
```

The in-memory repository keeps the port's promises, guards included. A fake that always saves would hide the race.

Use a controllable adapter for a conflict followed by a changed decision. Use a real test database for constraints, visibility, rollback, and concurrency guards. Exercise the HTTP boundary when the behavior depends on middleware, error mapping, or retry semantics.

Test the adapter through its layer, next to the module it belongs to. Give each test records with fresh IDs, or an organization of its own, so tests share a database without cleaning up. Assert on those records and never on a whole table. Then prove the guard: remove the precondition from the write and watch the test fail.

## Testing a handler in isolation

Provide a partial service to `AbsenceReasonControllerLayerNoDeps` alongside the test middleware. Stub only the methods the request should call.

```ts
const ReasonsTest = Layer.mock(AbsenceReasonService, {
  archiveAbsenceReason: () => Effect.void,
})
```

Calling an omitted Effect method produces an unimplemented defect. To exercise the workflow itself, use the real service above.
