# Persistence

Design the port from the caller's question. A reason editor needs to know which reason already has this name. A parent needs a list of selectable reasons. Those queries can use the same table and return different shapes.

## Read the right facts

- Keep the repository interface with the domain it serves. Use `Context.Service` for the port and a layer for the adapter. Keep database client types inside the adapter.
- Scope every lookup and write by organization, including related records, uniqueness checks, and updates by ID. Apply soft-delete and visibility predicates where relevant. A foreign record looks missing.
- Return an optional match when absence is useful information. Return a typed not-found error when the requested record must exist.
- Decode stored data into the shape promised by the port. Use the stored discriminator to select a schema when variants share fields. A corrupt row is a defect. Never silently turn it into a missing record.
- Return just the fields a reader needs. A list can select names directly. A historical view might include archived reasons while a picker excludes them.

## Protect the decision

Between loading a reason and archiving it, another writer can change it. Include the relevant preconditions in the write itself.

For a partial archive update, scope by organization and ID, require an active row, and set only the archive timestamp. If the decision depends on other fields or the write replaces the row, guard against changes with a reliable version. A timestamp that can repeat within one clock tick may miss a conflict.

Other records can change too. A friendly name check helps explain a conflict. A matching database constraint enforces uniqueness under contention. Translate the expected constraint violation into the same domain error. Keep unexpected infrastructure failures out of the business error channel.

## Commit and retry

When a required event accompanies a write, use the host's transaction and outbox so both commit together. Two consecutive effects alone leave a crash window. If an existing repository already applies and publishes the event, call that operation once.

On a stale write, retry only when repeating the intent against fresh data is safe. Bound the retries, reload the facts, and run the decision again. A new refusal must reach the caller. Surface conflicts that require the user to reconcile edits. Keep irreversible side effects out of the retry loop.

A duplicate request is a separate question. An HTTP endpoint can treat an already archived reason as success when its contract allows that. Another caller may need the refusal. Neither should emit a second archive event.
