---
workflow_version: "1.1"
---

# Documentation rules

## Language

Write project documentation in English, including headings, descriptions, metadata values, decisions, progress entries, implementation prompts, verification evidence summaries and experiment reports. Use descriptive English names for new files and folders. Retain exact identifiers, paths, quotations, localized examples and source text. Preserve existing filenames and historical entries. Write additions in English.

## When to create a document

Read the task and related decisions. Record small changes inline. Create a separate file for substantial evidence, extended investigation, independent maintenance or important trade-offs. Keep a summary, status and link in the decision index. Maintain one authoritative copy. Reuse the task ID for follow-ups and the decision ID for revisions across tasks. Update only affected areas.

Create directories when adding the first record. Update the README and relevant indexes. Categories may include requirements, product, design, architecture, decisions, research, prototypes, tasks and verification. Check for an equivalent category before adding a new one. Add a nested AGENTS.md only for distinct local rules and link it from the entry point.

## Detail files

- Use `YYYY-MM-DD-T-023-short-description.md` with the project time zone and original creation date. Keep existing paths and IDs. Root entry points, README, AGENTS and legacy records are exempt from the detail format.
- Use one YAML line per field for `id`, `task`, `title`, `type`, `status`, `created`, `updated`, `owner` and `related`. Use ISO dates and an inline list for related IDs. Give each detail file a unique ID using a suitable prefix such as REQ, PROD, SCR, ADR, ARCH, EXP or TASK. Link the task to its T-number in progress. Multiple documents may share a task ID.
- Start with context, goals and scope. Fill every template field. Use digits only for document and task number placeholders. Mark unknowns explicitly. Include relative links to related records. Add the same metadata to standalone prompts or comparison tables in category folders.
- Use `clarify-intent` for requirements and prompts, `product-design` for products, comparisons and experiences, `system-architecture` for architecture and decisions, and `prototype` for experiment findings. Adapt the body for other categories.
- Keep probe workspaces outside Git repositories. Reserved workspace names include .agent-prototypes, agent-prototypes, .probe-workspace and .prototype-code. Save only written findings under prototypes. Keep scripts, code, data and raw logs out of the repository.
- Use `type: architecture-decision` and the headings Why, Reject and Revisit When for technical decisions. Brief decisions can cover all three inline.
- Distinguish confirmed, proposed and deferred items from observations and recommendations. Put the current confirmed revision first. Preserve dates, superseded decisions, scope of changes and links between requirements, designs, decisions and verification. Implementation alone does not establish approval.
