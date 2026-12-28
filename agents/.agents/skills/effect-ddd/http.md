# HTTP and clients

## From request to decision

Decode the request with the endpoint schemas. Use the host's middleware to authenticate the caller and verify membership in the requested organization. Take identity and scope from that verified context. Never trust actor flags from a payload.

Translate scoped permissions and relationships into the few facts a decision reads. For example, an edit rule can allow the creator **or** someone with `mayEditOthersAbsences`. An early permission gate would lock out the creator. Keep the whole decision together in the domain.

For reads, derive visibility from the reader and apply it in the query before pagination or counting. Apply the same restriction to detail lookups and reads after a write. An invisible record looks missing. When everyone in the organization sees the same rows, organization scope is enough.

## Declare the endpoints

Give each refusal an HTTP error of its own: the status in the annotation, and a message written for the person reading it. An endpoint lists exactly the errors its use case can end in.

```ts
import { Effect, Schema } from 'effect'
import { HttpApiEndpoint, HttpApiGroup, HttpApiSchema } from 'effect/http-api'

const message = (text: string) =>
  Schema.String.pipe(Schema.withConstructorDefault(Effect.succeed(text)))

export class AbsenceReasonForbiddenHttpError extends Schema.TaggedError<
  AbsenceReasonForbiddenHttpError,
  { readonly brand: unique symbol }
>()(
  'AbsenceReasonForbiddenHttpError',
  { message: message("You can't manage absence reasons.") },
  { httpApiStatus: 403 },
) {}

export class AbsenceReasonNotFoundHttpError extends Schema.TaggedError<
  AbsenceReasonNotFoundHttpError,
  { readonly brand: unique symbol }
>()(
  'AbsenceReasonNotFoundHttpError',
  { message: message("This absence reason doesn't exist.") },
  { httpApiStatus: 404 },
) {}

export class AbsenceReasonConflictHttpError extends Schema.TaggedError<
  AbsenceReasonConflictHttpError,
  { readonly brand: unique symbol }
>()('AbsenceReasonConflictHttpError', { message: Schema.String }, { httpApiStatus: 409 }) {}

export class AbsenceReasonApi extends HttpApiGroup.make('absenceReasons')
  .add(
    HttpApiEndpoint.get(
      'listSelectableAbsenceReasons',
      '/organizations/:organizationId/absence-reasons',
      {
        params: { organizationId: OrganizationId },
        success: Schema.Array(AbsenceReasonView),
      },
    ),
    HttpApiEndpoint.post('addAbsenceReason', '/organizations/:organizationId/absence-reasons', {
      params: { organizationId: OrganizationId },
      payload: Schema.Struct({ name: AbsenceReasonName }),
      success: Schema.Struct({ absenceReasonId: AbsenceReasonId }).pipe(HttpApiSchema.status(201)),
      error: [AbsenceReasonForbiddenHttpError, AbsenceReasonConflictHttpError],
    }),
    HttpApiEndpoint.post(
      'archiveAbsenceReason',
      '/organizations/:organizationId/absence-reasons/:absenceReasonId/archive',
      {
        params: { organizationId: OrganizationId, absenceReasonId: AbsenceReasonId },
        success: HttpApiSchema.NoContent,
        error: [
          AbsenceReasonForbiddenHttpError,
          AbsenceReasonNotFoundHttpError,
          AbsenceReasonConflictHttpError,
        ],
      },
    ),
  )
  .middleware(OrganizationMemberMiddleware)
  .middleware(AuthMiddleware) {}
```

Add the group to the host's `HttpApi`, and its controller to the layers the server provides.

## Build the service once per group

Acquire the application service in the group builder. Read the verified actor and organization inside each request. Capturing either in the builder would share identity across requests.

```ts
import { Effect, Layer } from 'effect'
import { HttpApiBuilder } from 'effect/http-api'

const refuseForbidden = () => Effect.fail(AbsenceReasonForbiddenHttpError.make({}))

const refuseNotFound = () => Effect.fail(AbsenceReasonNotFoundHttpError.make({}))

const refuseAlreadyArchived = () =>
  Effect.fail(
    AbsenceReasonConflictHttpError.make({ message: 'This absence reason is already archived.' }),
  )

const refuseAlreadyExists = ({ reasonName }: AbsenceReasonAlreadyExistsError) =>
  Effect.fail(
    AbsenceReasonConflictHttpError.make({
      message: `An absence reason called “${reasonName}” already exists.`,
    }),
  )

export const AbsenceReasonControllerLayerNoDeps = HttpApiBuilder.group(
  Api,
  'absenceReasons',
  Effect.fnUntraced(function* (handlers) {
    const reasons = yield* AbsenceReasonService
    const views = yield* AbsenceReasonViews

    return handlers.handleAll({
      listSelectableAbsenceReasons: Effect.fn(
        'AbsenceReasonController.listSelectableAbsenceReasons',
      )(function* () {
        const { organizationId } = yield* loadAbsenceReasonActor

        return yield* views.listSelectableAbsenceReasons({ organizationId })
      }),
      addAbsenceReason: Effect.fn('AbsenceReasonController.addAbsenceReason')(
        function* ({ payload }) {
          const { organizationId, actor } = yield* loadAbsenceReasonActor

          const absenceReasonId = yield* reasons.addAbsenceReason({
            organizationId,
            name: payload.name,
            actor,
          })

          return { absenceReasonId }
        },
        Effect.catchTags({
          AbsenceReasonForbiddenError: refuseForbidden,
          AbsenceReasonAlreadyExistsError: refuseAlreadyExists,
        }),
      ),
      archiveAbsenceReason: Effect.fn('AbsenceReasonController.archiveAbsenceReason')(
        function* ({ params }) {
          const { organizationId, actor } = yield* loadAbsenceReasonActor
          yield* reasons.archiveAbsenceReason({
            organizationId,
            absenceReasonId: params.absenceReasonId,
            actor,
          })
        },
        Effect.catchTags({
          AbsenceReasonForbiddenError: refuseForbidden,
          AbsenceReasonNotFoundError: refuseNotFound,
          AbsenceReasonAlreadyArchivedError: refuseAlreadyArchived,
        }),
      ),
    })
  }),
)

export const AbsenceReasonControllerLayer = AbsenceReasonControllerLayerNoDeps.pipe(
  Layer.provide([
    AbsenceReasonServiceLayer,
    SqlAbsenceReasonViewsLayer,
    AuthMiddlewareLayer,
    OrganizationMemberMiddlewareLayer,
  ]),
)
```

`loadAbsenceReasonActor` is yours: an effect that reads the host's verified user and membership and returns the organization and the few facts the decision needs.

Supply every middleware declared by the group and its API for a self-contained controller (`R = never`). If the host wires shared middleware at the API root, leave those requirements there.

If you see `HttpRouter.Request<"Requires", AbsenceReasonRepository>`, a handler still needs the repository at request time. Move the repository lookup into the service's `make`. A group's `Layer.provide` satisfies construction requirements. Keep middleware focused on request concerns such as authentication and membership.

## Back to the client

Translate each refusal once and catch, per handler, the ones its use case has. The compiler reports a refusal you forgot. One mapper over every error of the domain returns every HTTP error, so each endpoint would have to declare them all. Keep internal diagnostics out of the response.

Share browser-safe schemas, limits, and pure decisions. Decode raw form values once into domain values and translate issues in the UI. Keep database adapters and application workflows on the server.

For an optimistic update, run the same decision if the client has the facts. Otherwise wait for the server. Always recheck on the server, reconcile with the authoritative view, and roll back a refusal.
