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

## Workflows need their dependencies

Build the real service with its test dependencies. Use `provideMerge` to share the repository with fixtures and assertions.

```ts
const TestLayer = AbsenceReasonService.layerNoDeps.pipe(
  Layer.provideMerge(AbsenceReasonRepositoryTest),
)

it.effect('archives the selected reason', () =>
  Effect.gen(function* () {
    const request = yield* givenActiveReasonWithManager
    const reasons = yield* AbsenceReasonService
    yield* reasons.archive(request)

    const repository = yield* AbsenceReasonRepository
    const savedReason = yield* repository.findAbsenceReasonById({
      organizationId: request.organizationId,
      absenceReasonId: request.absenceReasonId,
    })
    expect(savedReason._tag).toBe('ArchivedAbsenceReason')
  }).pipe(Effect.provide(TestLayer)),
)
```

Use a controllable adapter for a conflict followed by a changed decision. Use a real test database for constraints, visibility, rollback, and concurrency guards. Exercise the HTTP boundary when the behavior depends on middleware, error mapping, or retry semantics.

## Testing a handler in isolation

Provide a partial service to `AbsenceReasonControllerNoDeps` alongside the test middleware. Stub only the methods the request should call.

```ts
const ReasonsTest = Layer.mock(AbsenceReasonService, {
  archive: () => Effect.void,
})
```

Calling an omitted Effect method produces an unimplemented defect. To exercise the workflow itself, use the real service above.
