# Working on Teum

Keep project knowledge in this repository. A contributor should be able to resume a task from the files alone.

## Before each task

1. Read the [folder architecture](docs/01-folder-architecture.md), [specs](docs/02-specs.md), [product plan](docs/03-product-plan.md) and [TODO index](docs/todo/00-todo-list.md). The numbered documents take precedence over this file if they disagree.
2. Check the scope against the product plan. Read any related TODO, summarize it and confirm its inclusion if the request leaves that open. Leave unrelated work intact.
3. Identify the owner of the behavior and the checks in [Contributing](CONTRIBUTING.md). Check how the change affects desk time, work credit, privacy and both languages.
4. Update affected numbered documents before implementing agreed changes.

## Engineering rules

- Keep timing decisions in Foundation code. Use the existing activity samples and one-shot scheduling in `TeumApp`. Test boundaries with a simulated clock.
- Keep activity local. Use synthetic data, isolated preferences and mock shortcuts for tests and screenshots.
- For report recovery changes, test relaunches on the checkpoint date and on another date. Check the visible report and its saved copy after the next midnight in a temporary directory.
- Preserve native AppKit behavior, accessible labels, light and dark appearances, and English and Korean strings. Reminders must leave keyboard focus in the foreground app.
- Use neutral UI copy unless the design or request calls for another voice. Movement reminders intentionally speak like a friend. Only show status indicators for meaningful changing states. Avoid decorative overlines and playback controls unless requested.
- Run `make check` and, for UI work, `make check-ui` in a desktop session. Inspect the affected snapshots under `.build/`.

## Leaving a record

- Keep the three numbered documents at the top of `docs/`. Preserve existing public guide links. Put additional material in subfolders.
- Record significant changes, decisions, reasoning and verification in [reports](docs/reports/) using the [report template](docs/reports/_template.md) and `yymmdd-HHMM-NN-task-keyword.md`.
- For deferred work, copy the [TODO template](docs/todo/_template.md) and index its filename, trigger and goal. Record completion in a report before removing the TODO file and index entry.
