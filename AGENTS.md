# Sonique

Sonique is a macOS and iOS companion for Sony headphones. Keep system audio visibility separate from verified hardware control. Never present sample settings as device state.

Before UI or UX work, read `~/.agents/rules/ui-ux.md`. Before managing skills, read `~/.agents/rules/skill-management.md`.

## Scope and language

Use the current [project scope](docs/intent.md) and [decisions](docs/decisions.md). Check the [documentation index](docs/README.md) for related work. Distinguish discussion, review and implementation. Publishing, uploading and pushing need their own authorization.

Write Git commit subjects and bodies in English. Include the task ID when assigned. Use English for project documentation, including new entries in existing records. Preserve identifiers, literal UI text, quotations and source material in their original language. Follow the user's language in conversation.

## How to handle a request

- When starting or resuming work, read [progress](docs/progress.md), check the branch and working tree, and reuse the task ID. Read-only questions need no task entry. Use `start-project` to resume unfinished setup and `migrate-project-memory` to bring an existing project up to date.
- At any stage, use `clarify-intent` for consequential ambiguity about goals, scope or acceptance. Check facts first, ask only about unresolved choices, then return to the original step. Handle straightforward changes directly.
- Use `product-design` for features, experience changes and product trade-offs. Consider both Product and Design. Use `system-architecture` for significant technical, contract or module changes. Use `prototype` only when evidence is missing and the outcome could change the decision. Keep experiment code and environments outside all Git repositories. Write only the findings in docs.
- Load relevant skills as needed. If one is unavailable, follow the documented workflow and report any gaps. Update only the affected areas.
- Read [documentation rules](docs/AGENTS.md) before writing. Consult [task and verification rules](docs/task-workflow.md) when starting, resuming, recording, verifying, committing or merging. Use the [implementation prompt](docs/project-prompt.md) for acceptance criteria. Keep feature requests with their tasks.

Run `./scripts/check` for the starter. See [local setup](README.md) for prerequisites. Read the [screen specification](docs/design/2026-12-13-T-001-clip.md) for UI changes and [route boundaries](docs/decisions/2026-12-13-T-001-routing.md) for device work.

This repository is public and licensed under GPL-3.0-only. Before committing or publishing, follow the [public repository checks](docs/task-workflow.md#public-repository-checks). Keep personal conversation, credentials, device identifiers and captures out of all tracked history.

For completed work on main, follow the owner's [end-of-round synchronization instruction](docs/task-workflow.md#end-of-round-synchronization) after tests, sanitization and privacy review.
