# Task workflow

## Choosing the scope of work

Distinguish discussion, review and implementation. Read-only questions need no task record. For changes, check [progress](progress.md), reuse the task ID and read applicable guides from the root to each affected directory. Update only the affected areas. Keep feature requests with their tasks. Publishing, uploading and pushing require authorization covering the action. See the [standing authorization for main](#end-of-round-synchronization).

- Use `start-project` for unfinished setup and `migrate-project-memory` for existing project guidance.
- For consequential ambiguity, check the evidence first. Use `clarify-intent` only for unresolved choices, then return to the task. Handle straightforward changes directly.
- Use `product-design` for features and experience trade-offs, considering both product and design. Use `system-architecture` for significant architecture, contract or module changes.
- Use `prototype` when missing evidence could change the decision. Follow [experiment rules](#document-and-experiment-checks) before creating a workspace.

Load only relevant skills. If a skill is unavailable, follow the documented workflow and report any gaps.

## Writing conventions

Write Git commit messages in English, including the subject and any body. Follow the repository's commit format and include the assigned task ID. For example, `T-023 Add retry handling for failed exports`. Review the message before committing.

Write project documentation and updates in English, including task entries, verification results, decisions and release notes. Keep original quotes, identifiers, literal UI strings and localized content intact. Preserve historical documents and Git history. Reply in the user's language.

## Task records and closeout

### Session handoff

- When starting or resuming, read **Next Steps** in [progress](progress.md). Check the request, branch, working tree, recent commits and linked evidence. Continue the first unfinished, confirmed action under its existing task ID. Reuse valid results.
- If only suggestions remain, explain the leading option and resolve any material choice. A general request to continue preserves existing scope. Recommendations and past one-time approvals grant no new permissions.
- Before pausing, when priorities change and at each round's close, refresh that single summary in place. Show the stage, confirmed next action, ranked suggestions and reasons, blockers or decisions needed, task and file links, and verified results with remaining gaps. Make unknowns and empty fields explicit. Omit private details.
- Retire obsolete or finished actions from the summary. Preserve parallel work and historical evidence in the task records. Skip unchanged summaries.

### Task history

- Give each task a stable ID such as `T-001` and a section in [the task index](progress.md). Record each round of actual changes, the verification performed and its results, and any remaining checks or work. Link retained evidence when available. Reuse the original ID when following up on a task, including in a new chat.
- Put one status line at the top of the task section. Use `- Status **In progress** — <next step>` during work and `- Status **Pending closeout** — <remaining step>` when handing back with work, verification, or a local commit still pending. Reopen a completed task under its original ID when further work continues that task.
- Use `- Status **Completed**` when the agreed deliverables are ready, required checks have passed, and the task's changes and record are committed locally. The completion status can go in that same commit. Confirm that the commit landed before reporting completion.
- Use the English status labels above for new entries. The checker also recognizes legacy Chinese labels. Include the remaining step on the same line for open tasks.

## Verification and delivery

- When planning the first public app release, remind the owner to review the name under [D-005](decisions.md#t-010--2026-12-13) before preparing store listings or uploading a build.
- Before changing behavior or a deliverable, select the affected acceptance scenarios and related paths that share inputs, state, or dependencies. Run the focused checks after the change. Before handing the result to the user for trial, merging a change, or releasing a deliverable, run the project's core regression checks or repeatable acceptance checks. Match the checks to the change and its risk. For documentation-only changes, verify the affected content and references.
- For a reproducible defect, keep a repeatable check that would catch it again. Prefer an automated assertion when the outcome can be checked reliably. Where practical, show the same check failing before the fix and passing after it.
- Record the revision or artifact version, verification environment and method, outcomes, and evidence links when available. Name any failed, skipped, or unrun required checks and their reasons. Keep required verification pending until there is evidence it passed.
- When externally visible behavior or usage changes, update the affected user-facing documentation, examples, demonstrations, or release notes. Check that the materials match the version being delivered.

## Commits and merges

- Before starting an independent task, briefly surface any known unfinished work and check the ownership of uncommitted and staged changes. Separate changes by task when committing. Use independent commits for stages that can be verified and reverted independently. Verify the step and record the outcome before committing. Include the task ID in the commit message and review the full index. Isolate overlapping changes in separate hunks or worktrees when needed.
- When asked to merge into the project's integration branch, inspect the actual incoming commits and diff. Isolate the requested changes if the incoming range includes other unfinished or out-of-scope work. Finish any required dependencies before merging the task.

## Progress replies

- End each reply after task work with a one-line bracketed update giving the task ID, current status, and key result or remaining step. Include the local commit ID when completed. For example, `[T-001｜Pending closeout｜Run integration tests]` or `[T-001｜Completed｜Integration tests passed｜abc1234]`.

## Project documentation

- Update a relevant existing document when it can hold the information clearly. Give durable architecture, interface contracts, verification guidance, and procedures a suitable document and link from the closest relevant index. Link new topics from the [documentation index](README.md). Keep every `AGENTS.md` short. Put project-wide constraints at the root and only distinct local constraints and links in deeper guides. Link new guides from the nearest relevant index. Keep detailed procedures in the linked documents.
- When a confirmed decision is replaced, keep its ID and put the current rule first. Keep the dated prior rule, name the revision that superseded it, and identify the changed part for a partial replacement. Record the reason when documented and link the confirmation, task, and acceptance evidence when available. Keep the confirmation date separate from any verified implementation or release version. Update affected active requirements and acceptance instructions. Point historical guidance that may still be followed to the current rule.
- Record small tasks inline in the task index. Use `tasks/YYYY-MM-DD-T-001-short-description.md` beside it by default when a task needs multiple rounds of investigation, substantial evidence, or a separate file for parallel edits. Keep the original ID and detail file across rounds. Preserve IDs and references to decisions and evidence when moving records, and verify the links.

## Document and experiment checks

Read the [documentation guide](AGENTS.md) before writing. Use the [detail format](writing.md#detail-files) for new task records such as TASK-023. Existing undated files remain valid. Keep substantive changes and verification in the entry body.

Keep experimental code and data outside every Git repository, including ignored directories. Store only text reports in prototypes. Review staged paths and content before every commit. If installed, run `python3 .codex/check_workflow_docs.py --staged` from the project root and fix issues in the intended change before committing. This supplements manual inspection. Do not stage unrelated work or copy experimental code into application sources.

## Project verification

Run `./scripts/check` from the repository root with the tools listed in [local setup](usage.md#run-locally). It checks formatting, runs Swift tests including the host inventory, regenerates the project, builds the two debug apps and validates the staged documentation and whitespace. The compiler type-checks both OS-specific paths. Inspect the generated images under `.build/previews/` for layout changes. They use fixture data.

Use [A1–A5](project-prompt.md) for changes to detection and preview behavior. Compare with real Mac output settings, exercise refresh and the four choices, and run the phone target in Simulator for the empty route and larger type. Record the environment, results and unverified paths in [progress](progress.md). A6 requires separate physical hardware evidence on each target before claiming mode control.

## Public repository checks

- Use a GitHub noreply address for commit authors and committers in this checkout. Do not publish personal contact details, original conversations, home paths, signing identities, local settings, device addresses, serial numbers, Bluetooth captures or raw logs. Use synthetic test fixtures and report categorical results. Review filenames, staged diff and outgoing history manually, including metadata, screenshots and binaries.
- The local pre-push hook scans each outgoing tip with Gitleaks 8 and checks history for personal metadata and private paths. To enable it in a fresh clone, install Gitleaks and run `git config --local core.hooksPath .githooks` after checking for existing hooks. Run `python3 scripts/check_public.py HEAD` to check manually. These checks supplement review and cannot detect every disclosure.
- If the check fails, inspect locally, remove sensitive material from every outgoing revision, and rerun before publishing. Avoid printing secret values. Never push a local backup. Publish only authorized refs.

For a verified Clip, run the optional read-only check documented in the [verification guide](usage.md#verify). Only with express authorization to temporarily change the connected headset, run `SONIQUE_LIVE_SWITCH=restore-after-test swift test --filter switchModesAndRestore`. This changes physical listening modes. It attempts restoration even on test failure. An interruption or disconnect can prevent restoration, so verify the actual result independently. Never run it in CI or as a routine regression.

### End-of-round synchronization

Under [D-004](decisions.md), once a round of work is complete, verify the configured public origin is `skylar-deepmind/Sonique`, review the outgoing commits and metadata, run the applicable tests and privacy checks, and push only the reviewed main branch. Confirm the remote tip matches the local commit. Do not push unrelated changes or force an update. If a check fails or main has diverged, preserve the work, resolve safely within scope and report any remaining sync gap.
