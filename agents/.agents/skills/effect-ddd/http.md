# HTTP and clients

## From request to decision

Decode the request with the endpoint schemas. Use the host's middleware to authenticate the caller and verify membership in the requested organization. Take identity and scope from that verified context. Never trust actor flags from a payload.

Translate scoped permissions and relationships into the few facts a decision reads. For example, an edit rule can allow the creator **or** someone with `mayEditOthersAbsences`. An early permission gate would lock out the creator. Keep the whole decision together in the domain.

For reads, derive visibility from the reader and apply it in the query before pagination or counting. Apply the same restriction to detail lookups and reads after a write. An invisible record looks missing. When everyone in the organization sees the same rows, organization scope is enough.

## Build the service once per group

Acquire the application service in the group builder. Read the verified actor and organization inside each request. Capturing either in the builder would share identity across requests.

```ts
// Example group with one endpoint that returns no content.
export const AbsenceReasonControllerNoDeps = HttpApiBuilder.group(
  Api,
  'absenceReasons',
  Effect.fnUntraced(function* (handlers) {
    const reasons = yield* AbsenceReasonService

    return handlers.handle('archiveAbsenceReason', ({ params }) =>
      Effect.gen(function* () {
        const { organizationId, actor } = yield* loadAbsenceReasonActor
        yield* reasons.archive({ organizationId, absenceReasonId: params.absenceReasonId, actor })
      }).pipe(Effect.mapError(toAbsenceReasonHttpError)),
    )
  }),
)

export const AbsenceReasonControllerLive = AbsenceReasonControllerNoDeps.pipe(
  Layer.provide([AbsenceReasonService.layer, AuthMiddlewareLive, OrganizationMemberMiddlewareLive]),
)
```

Supply every middleware declared by the group and its API for a self-contained controller (`R = never`). If the host wires shared middleware at the API root, leave those requirements there.

If you see `HttpRouter.Request<"Requires", AbsenceReasonRepository>`, a handler still needs the repository at request time. Move the repository lookup into the service's `make`. A group's `Layer.provide` satisfies construction requirements. Keep middleware focused on request concerns such as authentication and membership.

## Back to the client

Map actionable errors to the endpoint's declared HTTP errors. Match tags exhaustively. Use the host's `matchTag` when a generic mapper must preserve the relationship between input and output tags. Keep internal diagnostics out of the response.

Share browser-safe schemas, limits, and pure decisions. Decode raw form values once into domain values and translate issues in the UI. Keep database adapters and application workflows on the server.

For an optimistic update, run the same decision if the client has the facts. Otherwise wait for the server. Always recheck on the server, reconcile with the authoritative view, and roll back a refusal.
