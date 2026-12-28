# Modeling a decision

Write the smallest example that distinguishes two outcomes. For an absence reason, a case-only rename should succeed. Renaming it to another reason's name should fail. Now we know the decision needs the identity of the matching reason. A boolean saying the name is taken loses that distinction.

## Values

Put constraints that hold everywhere on the value itself. Decode a name at the boundary, give each failed check a useful message, and pass the validated name onward. Use branded IDs where mixing two strings would be a mistake.

```ts
import { Schema } from 'effect'

export const AbsenceReasonId = Schema.String.check(Schema.isUUID()).pipe(
  Schema.brand('AbsenceReasonId'),
)

export type AbsenceReasonId = typeof AbsenceReasonId.Type

export const AbsenceReasonName = Schema.Trim.check(
  Schema.isNonEmpty({ message: 'Enter a name.' }),
  Schema.isMaxLength(80, { message: 'Use at most 80 characters.' }),
).pipe(Schema.brand('AbsenceReasonName'))

export type AbsenceReasonName = typeof AbsenceReasonName.Type
```

`Schema.Trim` trims while decoding; `Schema.Trimmed` refuses untrimmed text. An endpoint payload that uses `AbsenceReasonName` decodes it for you. `AbsenceReasonName.make(name)` throws on a bad value, so keep it for values you know are good.

Use a plain object type for facts already in memory. Reach for a schema when you construct a validated value or cross a boundary. Prefer `Schema.Struct` and `Schema.TaggedStruct` for data you spread or serialize. Spreading a class instance loses its prototype and can break encoding.

Pass time in explicitly. Read `DateTime.now` in the workflow and pass the same instant to decisions that must agree. Keep calendar dates separate from instants. Convert storage dates in the adapter.

## States

Start with a struct. Split it when a distinction changes the available data or the operations a caller can perform.

```ts
const fields = {
  absenceReasonId: AbsenceReasonId,
  organizationId: OrganizationId,
  name: AbsenceReasonName,
}

export const ActiveAbsenceReason = Schema.TaggedStruct('ActiveAbsenceReason', fields)

export type ActiveAbsenceReason = typeof ActiveAbsenceReason.Type

export const ArchivedAbsenceReason = Schema.TaggedStruct('ArchivedAbsenceReason', {
  ...fields,
  archivedAt: Schema.DateTimeUtc,
})

export type ArchivedAbsenceReason = typeof ArchivedAbsenceReason.Type

export type AbsenceReason = ActiveAbsenceReason | ArchivedAbsenceReason
```

Now `archiveAbsenceReason` can accept an active reason and `restoreAbsenceReason` an archived one. A function that displays a name accepts either. When a caller has both possibilities, narrow with an exhaustive match or ask the repository for the specific state. Preserve the difference between missing and already archived when the caller needs it.

The functions describe the lifecycle. Skip state registration, command schemas for internal calls, and a separate event replay step.

## Rules

A rule belongs where someone can understand why it exists. Keep a simple check in the decision. Extract a function when the name explains a policy or several decisions share it. Give it just the facts it reads.

```ts
export type AbsenceReasonActor = {
  readonly userId: UserId
  readonly mayManageAbsenceReasons: boolean
}

export const requireManagementPermission = ({ actor }: { readonly actor: AbsenceReasonActor }) =>
  actor.mayManageAbsenceReasons
    ? Result.void
    : Result.fail(AbsenceReasonForbiddenError.make({ action: 'manage', actorId: actor.userId }))
```

Call one rule directly. For several checks, `Result.gen` makes the order visible. Use the host's `checkRules` when a list of named checks on the same input reads better. Put checks in the order refusals should reach the caller, especially where a refusal could reveal private data.

## Refusals

Return a value directly when the decision always succeeds. Use a typed error for a refusal a caller can act on. Keep HTTP status codes and database errors outside the domain.

Define one class per refusal with `Schema.TaggedError`. Its fields carry what the caller needs to explain it. The `brand` keeps two errors with the same fields apart. Never call a field `name` or `message` for something else: it would replace the error's own.

```ts
export class AbsenceReasonForbiddenError extends Schema.TaggedError<
  AbsenceReasonForbiddenError,
  { readonly brand: unique symbol }
>()('AbsenceReasonForbiddenError', { action: Schema.Literal('manage'), actorId: UserId }) {}

export class AbsenceReasonNotFoundError extends Schema.TaggedError<
  AbsenceReasonNotFoundError,
  { readonly brand: unique symbol }
>()('AbsenceReasonNotFoundError', { absenceReasonId: AbsenceReasonId }) {}

export class AbsenceReasonAlreadyArchivedError extends Schema.TaggedError<
  AbsenceReasonAlreadyArchivedError,
  { readonly brand: unique symbol }
>()('AbsenceReasonAlreadyArchivedError', { absenceReasonId: AbsenceReasonId }) {}

export class AbsenceReasonAlreadyExistsError extends Schema.TaggedError<
  AbsenceReasonAlreadyExistsError,
  { readonly brand: unique symbol }
>()('AbsenceReasonAlreadyExistsError', { reasonName: AbsenceReasonName }) {}
```

Fail with an instance: `Result.fail(….make({ … }))` in a decision, `yield* ….make({ … })` in a workflow.

## Events

Ask who needs to know what happened. When a subscriber, integration, or audit trail needs a fact, name it in the past tense. Include the identity, scope, time, and details the consumer needs. Follow the host's event ID convention.

A decision can return `{ reason, event }` together. Derive both from the same values. For example, the archive event's occurrence time is the new reason's `archivedAt`. Keep existing event contracts intact, including workflows that already return an event for the adapter to apply.

When only the new value matters, return it. See [persistence](repository.md) for what happens if a write fails.
