---
name: pr-media
description: Attach screenshots or recordings to a GitHub PR. Use for any PR with UI changes.
---

Check each file for secrets or private data: attachments can't be deleted. Never commit PR-only media.

**Cloud session, triargos repos**: `gh --attach` is blocked, so upload through the Executor app `pr-media`. For each file:

1. `prepare({ repository: "elternportal", name: "after.png" })` → `url`, `ticket`
2. `<skill folder>/send-parts.sh after.png <url> <ticket>` → size in bytes
3. `attach({ ticket, bytes })` → attachment url

In body.md, write an image as `![After](url)` and a video as its bare url in its own paragraph. Then:
`gh api -X PATCH repos/triargos/<repo>/pulls/<n> -F body=@body.md --silent`

**Local machine**: reference files as `![After](./after.png)`, a video in its own paragraph, then:
`gh pr edit <n> --body-file body.md --attach ./after.png --attach ./demo.mp4`

If the upload fails, report the error and don't try workarounds.
