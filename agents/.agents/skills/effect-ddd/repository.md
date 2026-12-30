# Persistence

Design the port from the caller's question. A reason editor needs to know which reason already has this name. A parent needs a list of selectable reasons. Those queries can use the same table and return different shapes.

## Read the right facts

- Keep the repository interface with the domain it serves. Use `Context.Service` for the port and a layer for the adapter. Keep database client types inside the adapter.
- Scope every lookup and write by organization, including related records, uniqueness checks, and updates by ID. Apply soft-delete and visibility predicates where relevant. A foreign record looks missing.
- Return an optional match when absence is useful information. Return a typed not-found error when the requested record must exist.
- Decode stored data into the shape promised by the port. Use the stored discriminator to select a schema when variants share fields. A corrupt row is a defect. Never silently turn it into a missing record.
- Return just the fields a reader needs. A list can select names directly. A historical view might include archived reasons while a picker excludes them.

The port names every refusal a caller can act on. Everything else, such as a lost connection, is a defect and stays out of the type.

```ts
import { Context, Effect } from 'effect'

export type FindAbsenceReasonByIdInput = {
  readonly organizationId: OrganizationId
  readonly absenceReasonId: AbsenceReasonId
}

export class AbsenceReasonRepository extends Context.Service<
  AbsenceReasonRepository,
  {
    findAbsenceReasonById(
      input: FindAbsenceReasonByIdInput,
    ): Effect.Effect<AbsenceReason, AbsenceReasonNotFoundError>
    findActiveAbsenceReasonById(
      input: FindAbsenceReasonByIdInput,
    ): Effect.Effect<
      ActiveAbsenceReason,
      AbsenceReasonNotFoundError | AbsenceReasonAlreadyArchivedError
    >
    insertAbsenceReason(input: {
      readonly after: ActiveAbsenceReason
    }): Effect.Effect<void, AbsenceReasonAlreadyExistsError>
    archiveAbsenceReason(input: {
      readonly before: ActiveAbsenceReason
      readonly after: ArchivedAbsenceReason
    }): Effect.Effect<void, AbsenceReasonAlreadyArchivedError>
  }
>()('AbsenceReasonRepository') {}
```

A list for a screen is a view: a port of its own that returns what the client sees, so a read never loads whole aggregates. Put the view's schema where both the client and the server can import it. A method without input is a plain property: `readonly listCountries: Effect.Effect<…>`.

```ts
import { Context, Effect, Schema } from 'effect'

export const AbsenceReasonView = Schema.Struct({
  absenceReasonId: AbsenceReasonId,
  name: AbsenceReasonName,
})

export type AbsenceReasonView = typeof AbsenceReasonView.Type

export class AbsenceReasonViews extends Context.Service<
  AbsenceReasonViews,
  {
    listSelectableAbsenceReasons(input: {
      readonly organizationId: OrganizationId
    }): Effect.Effect<ReadonlyArray<AbsenceReasonView>>
  }
>()('AbsenceReasonViews') {}
```

### One view per audience

An audience is a group of readers with the same reason to look. Build a view for each: its own schema with exactly what they may see and need, and its own method, named after what they ask.

| Audience | Method | Sees |
| --- | --- | --- |
| A parent who picks a reason | `listSelectableAbsenceReasons` | the ID and name of active reasons |
| A manager who maintains reasons | `listManagedAbsenceReasons` | archived ones too, and how often each is used |

Never serve two audiences from one view with optional fields, emptied values, or a flag that switches the shape. A field someone may not see is missing from their schema, so no controller or client has to remove it. Two screens for the same audience with the same need share one view.

## Protect the decision

Between loading a reason and archiving it, another writer can change it. Include the relevant preconditions in the write itself.

Write only what the change touched, on the condition its decision relied on. Two people who edit unrelated fields then both succeed.

- Archiving relies on the reason being active. Scope by organization and ID, require an active row, and set only the archive timestamp.
- Accepting a request relies on everything in it. Match the version that was loaded, so a file added meanwhile refuses the write.

Partial writes stop one person from overwriting another's field. They don't notice that a decision is outdated. The condition does.

The version belongs to persistence. The domain carries it unchanged, and the write matches `before` and moves it forward. An integer never repeats. An `updatedAt` can miss a conflict between two writes in one clock tick, so use it only where that is acceptable.

Other records can change too. A friendly name check helps explain a conflict. A matching database constraint enforces uniqueness under contention. Translate the expected constraint violation into the same domain error. Keep unexpected infrastructure failures out of the business error channel.

## Write the adapter

Use the host's database client. This one is `SqlClient`; with Drizzle or Prisma only the queries and the constraint error change.

```ts
import { Array, DateTime, Effect, Layer, Schema } from 'effect'
import { SqlClient } from 'effect/sql'

const storedFields = {
  absenceReasonId: AbsenceReasonId,
  organizationId: OrganizationId,
  name: AbsenceReasonName,
}

const AbsenceReasonRow = Schema.Union([
  Schema.Struct({ ...storedFields, archivedAt: Schema.Null }),
  Schema.Struct({ ...storedFields, archivedAt: Schema.DateTimeUtcFromDate }),
])

const absenceReasonFromRow = ({ archivedAt, ...stored }: typeof AbsenceReasonRow.Type) =>
  archivedAt === null
    ? ActiveAbsenceReason.make(stored)
    : ArchivedAbsenceReason.make({ ...stored, archivedAt })

export const SqlAbsenceReasonRepositoryLayer = Layer.effect(
  AbsenceReasonRepository,
  Effect.gen(function* () {
    const sql = yield* SqlClient.SqlClient

    const findAbsenceReasonById = Effect.fn('SqlAbsenceReasonRepository.findAbsenceReasonById')(
      function* ({ organizationId, absenceReasonId }: FindAbsenceReasonByIdInput) {
        const rows = yield* sql`
          select id as "absenceReasonId", organization_id as "organizationId", name, archived_at as "archivedAt"
          from absence_reason
          where id = ${absenceReasonId} and organization_id = ${organizationId}
        `.pipe(Effect.orDie)

        if (rows[0] === undefined) {
          return yield* AbsenceReasonNotFoundError.make({ absenceReasonId })
        }

        const row = yield* Schema.decodeUnknownEffect(AbsenceReasonRow)(rows[0]).pipe(Effect.orDie)

        return absenceReasonFromRow(row)
      },
    )

    return AbsenceReasonRepository.of({
      findAbsenceReasonById,
      findActiveAbsenceReasonById: Effect.fn(
        'SqlAbsenceReasonRepository.findActiveAbsenceReasonById',
      )(function* (input) {
        const reason = yield* findAbsenceReasonById(input)

        return Schema.is(ActiveAbsenceReason)(reason)
          ? reason
          : yield* AbsenceReasonAlreadyArchivedError.make({
              absenceReasonId: reason.absenceReasonId,
            })
      }),
      insertAbsenceReason: Effect.fn('SqlAbsenceReasonRepository.insertAbsenceReason')(function* ({
        after,
      }) {
        yield* sql`
            insert into absence_reason (id, organization_id, name)
            values (${after.absenceReasonId}, ${after.organizationId}, ${after.name})
          `.pipe(
          Effect.catchReason('SqlError', 'UniqueViolation', (violation) =>
            violation.constraint === 'absence_reason_name_key'
              ? Effect.fail(AbsenceReasonAlreadyExistsError.make({ reasonName: after.name }))
              : Effect.die(violation),
          ),
          Effect.catchTag('SqlError', Effect.die),
        )
      }),
      archiveAbsenceReason: Effect.fn('SqlAbsenceReasonRepository.archiveAbsenceReason')(
        function* ({ before, after }) {
          yield* sql`
            update absence_reason set archived_at = ${DateTime.toDateUtc(after.archivedAt)}
            where id = ${before.absenceReasonId}
              and organization_id = ${before.organizationId}
              and archived_at is null
            returning id
          `.pipe(
            Effect.orDie,
            Effect.filterOrFail(Array.isReadonlyArrayNonEmpty, () =>
              AbsenceReasonAlreadyArchivedError.make({ absenceReasonId: before.absenceReasonId }),
            ),
          )
        },
      ),
    })
  }),
)
```

```ts
export const SqlAbsenceReasonViewsLayer = Layer.effect(
  AbsenceReasonViews,
  Effect.gen(function* () {
    const sql = yield* SqlClient.SqlClient

    return AbsenceReasonViews.of({
      listSelectableAbsenceReasons: Effect.fn('SqlAbsenceReasonViews.listSelectableAbsenceReasons')(
        function* ({ organizationId }) {
          const rows = yield* sql`
            select id as "absenceReasonId", name from absence_reason
            where organization_id = ${organizationId} and archived_at is null
            order by name
          `

          return yield* Schema.decodeUnknownEffect(Schema.Array(AbsenceReasonView))(rows)
        },
        Effect.orDie,
      ),
    })
  }),
)
```

`archived_at is null` is the precondition of the decision. When no row matches, someone else archived the reason first, and the caller hears that.

## Commit and retry

When a required event accompanies a write, use the host's transaction and outbox so both commit together. Two consecutive effects alone leave a crash window. If an existing repository already applies and publishes the event, call that operation once.

On a stale write, retry only when repeating the intent against fresh data is safe. Bound the retries, reload the facts, and run the decision again. A new refusal must reach the caller. Surface conflicts that require the user to reconcile edits. Keep irreversible side effects out of the retry loop.

A duplicate request is a separate question. An HTTP endpoint can treat an already archived reason as success when its contract allows that. Another caller may need the refusal. Neither should emit a second archive event.
