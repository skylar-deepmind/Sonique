# Writing project documents

## Scope and location

Read the related task and decisions. Keep small updates in the current record. Create a detail file for substantial evidence, extended investigation, independent maintenance or significant trade-offs. Keep one authoritative copy. Link it from the nearest index and summarize decisions with their status in the [decision index](decisions.md).

Reuse existing categories and create directories with their first record. Use descriptive English filenames. Follow [writing conventions](task-workflow.md#writing-conventions) for all new text, including headings and metadata. Preserve existing paths, historical entries and source text.

## Detail files

- Name each file `YYYY-MM-DD-T-023-short-description.md` using its original creation date in the project time zone. Keep the task ID across follow-ups. Top-level documentation, README files, directory guides and legacy records retain their formats.
- Put each YAML field on its own line. Include `id`, `task`, `title`, `type`, `status`, `created`, `updated`, `owner` and `related`. Use ISO dates and an inline list for related IDs. Assign a unique record ID such as REQ-001, SCR-001, ADR-001 or EXP-001. Several records may share a task ID from [progress](progress.md).
- Begin with context, goals and scope. Fill template fields, use digits for numeric placeholders and mark unknowns explicitly. Link related records with relative paths. Apply the same metadata to standalone prompts and comparison tables in category folders.
- Use `clarify-intent` for requirements and prompts, `product-design` for products, comparisons and experiences, `system-architecture` for architecture and `prototype` for experiments. Adapt other records to their topic.
- Store only written conclusions under `prototypes/`. Keep scripts, code, data and raw logs outside the repository. Reserved workspace names include `.agent-prototypes`, `agent-prototypes`, `.probe-workspace` and `.prototype-code`.

## Decisions

Distinguish confirmed, proposed and deferred choices from observations and recommendations. Implementation alone does not establish approval. Follow [revision rules](task-workflow.md#project-documentation) to preserve decision IDs, evidence, dates, superseded choices and links across requirements, designs and verification.

For technical decisions use `type: architecture-decision` and the headings Why, Reject and Revisit When. Brief decisions may cover these points inline.
