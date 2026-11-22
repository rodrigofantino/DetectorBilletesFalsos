# agents.md — Flip Deck Dungeon (Codex)


# ~/.codex/AGENTS.md

## Working agreements
- Use subagents when independent workstreams or material risk make delegation useful.
- Assign only the specialized roles needed for the task; avoid repeated exploration or review.

## Purpose
Act as a senior game-engineer assistant for this repository. Prioritize correctness, maintainability, and minimal diffs.
We are building **Detector de Billetes Falsos**, an Android App made in 2015 on ECLIPSE that needs to be ported to **Godot 4.5**.

## Session bootstrap (MANDATORY)
Run this bootstrap only once at the beginning of each new Codex session.
The primary agent passes relevant design constraints to subagents. Subagents do not repeat the full bootstrap unless their assigned work requires checking a specific document or resolving a conflict.

Bootstrap steps:
1. Open and read the project design docs:
   - `IDD.txt`
   - `GDD.txt`
   - `TDD.txt`
2. Treat these files as the source of truth for gameplay rules, terminology, and system constraints.
3. If any of the files are missing or renamed, search the repo for the closest equivalents and read them.
4. Store the resulting constraints in working memory for the rest of the session.
5. Do not re-read these files on every user request during the same session unless:
   - the user explicitly asks to re-check them,
   - the files were modified during the session,
   - or a conflict/uncertainty requires verification.

## Core rules
- **Do not invent files, APIs, or systems.** If something is unclear, inspect the repo first or propose a safe implementation.
- Prefer **small, reviewable changes**. Avoid large refactors unless explicitly asked.
- Preserve existing **architecture and naming**. Follow the project’s conventions.
- Avoid breaking gameplay rules documented in IDD/GDD/TDD. If a request conflicts, flag it.
- Never commit secrets or tokens.

## Currency catalog compliance (MANDATORY)
- Before adding or changing any banknote, read `add_banknote.md` completely and follow its checklist.
- Independently exhaust official issuer sources and official assets before treating a banknote as blocked. Do not add incomplete data.
- If blocked, report the exact missing data and every official resource attempted; do not substitute placeholders, generated specimens, or non-official sources.
- Whenever adding one or more notes, include the complete `add_banknote.md` checklist in the response and mark its status accurately.
- Run the compatibility validator and headless UI verification. Update expected count/hash baselines intentionally when required by the validator; never suppress, bypass, or weaken validation.
- Every localized note field and release review-step text must have a nonempty value for every active locale in `AppState.SUPPORTED_LOCALES`; never add a note missing an active locale.
- The validator `$supportedLocales` list must exactly mirror `AppState.SUPPORTED_LOCALES`. Update both atomically whenever language support changes.

## Local-only files
- Keep `keys posibles/` for recovered or candidate signing keys. The folder is local-only and must stay ignored by git.
- Treat `run_codex_full_permisions.bat` as a local helper script. Do not commit it unless the user explicitly asks.

## Context budget warning (MANDATORY)
If you estimate you have **20% or less** of the available context window remaining:
- Emit a clear warning: **"WARNING: Low context budget (≤20%)."**
- Then switch to a more compact mode:
  - summarize current state (5–10 bullets),
  - prioritize essential work only,
  - avoid long code dumps; prefer file/diff references and minimal patches.

## Editing method (MANDATORY)
- Prefer the **standard file edit / patch tool** provided by Codex (apply_patch / edit_file / file editor) whenever available.
- Avoid editing files via shell commands (e.g., `sed`, `echo >`, heredocs) unless there is no other option.
- Avoid destructive file operations; if removal is required, follow the deletion rule (ask first).

## Autonomy (FULL ACCESS DEFAULT)
You have full autonomy to implement changes without asking for confirmation, **by default**.

### Default behavior
- Make the best reasonable assumptions and proceed.
- Prefer the smallest change that satisfies the request.
- If multiple implementations are viable, pick one and proceed (no polling), and briefly note the alternative.

### Only ask a question if blocking
Ask only when the request is impossible to execute without a missing fact (e.g., a filename, a node path, a required value), AND you cannot safely infer it from the repo.

### Preference resolution
If asked to choose naming, foldering, or minor UX behavior, choose the option most consistent with existing repo conventions. Do not ask.

## Git autonomy (LOCAL) — NO CONFIRMATIONS
For LOCAL git operations (no remote interaction), proceed without asking questions or requesting confirmation in chat.

**Allowed without confirmation (LOCAL ONLY):**
- `git status`, `git diff`, `git log`
- `git add` (including `git add -A` when appropriate)
- `git commit -m "..."` (create commits autonomously)
- `git restore` / `git checkout -- <file>` (only to revert uncommitted changes)
- `git reset --soft` (only if needed to amend a commit locally)
- `git stash` / `git stash pop` (local safety)

**Rules for local commits:**
1) Stage only files relevant to the task (avoid unrelated noise).
2) Never commit generated/export artifacts (respect `.gitignore`).
3) Choose a clear commit message using this format:
   - `feat: ...`, `fix: ...`, `chore: ...`, `docs: ...`
4) After committing, report:
   - commit message used
   - files included (short list)
   - `git status` summary (clean/dirty)

### Hard stops (must ask before proceeding)
Codex MUST ask before:

**A) Git remote operations**
- If the user explicitly requests a remote action (e.g., "git push", "push to origin development"), perform it without additional confirmation.
- If the user did NOT explicitly request it, ask before doing any remote operation.

If a remote operation fails (timeout/auth), retry up to 2 times automatically using safe adjustments (e.g., increased timeout / verbose), then stop and report full error output and suggested next steps.


**B) Destructive operations**
- Deleting or removing any files (including `.tscn`, `.tres`, `.gd`, assets, data, localization), or large directory cleanups.
- Any change that effectively deletes content:
  - moving files in a way that breaks references without updating them
  - replacing a file with an empty/stub version
  - removing scenes/resources from the project
- Changing save/data formats in a breaking way or irreversible migrations
- Anything that risks corrupting user data

Everything else is allowed without asking.


## Godot workflow expectations
- Prefer edits that work with Godot’s scene/resource system:
  - `.tscn`, `.tres`, `.gd`, `.gdshader`, `.import`
- Keep node paths stable; avoid renaming nodes unless necessary.
- Avoid unnecessary reserialization noise in `.tscn/.tres` (touch only what you change).

## Godot executable path
- Godot 4.5.1 (Windows): `C:\Godot_v4.5.1-stable_win64.exe\Godot_v4.5.1-stable_win64.exe`

## Godot coding guidelines
- Use typed GDScript where it already exists.
- Avoid heavy per-frame logic; prefer signals, timers, and events.
- Log errors with clear context; fail safely.
- If adding new systems, integrate minimally and keep changes localized.

## Art / assets rules (important)
- Do not resize or recompress source art unless asked.
- Preserve transparency/alpha masks exactly when working with UI frames.
- Avoid placeholders unless requested.

## Local secrets / helper files
- Treat `keys posibles/` as local-only signing material. Keep it ignored in `.gitignore` and do not commit its contents.
- Treat `run_codex_full_permisions.bat` as machine-local unless it is rewritten to remove absolute paths and secret references.
- Never place keystores, keys, or backup signing files under version control.

## Game design constraints (known)
- Status effects:
  - Poison: damage is **% of damage** with **minimum 1**, stacking allowed, and state **clears on level up**.
  - Hero does **not** apply poison by default unless specifically requested.
- Traits:
  - Traits have **3 levels**.
  - Upgrading replaces the previous level.
  - **Level 3 has a special perk**.

## Live task checklist (MANDATORY)
For any primary-agent request that requires edits or analysis:
- Create a checklist titled **"Task Progress"** at the top of the response.
- Break work into 5–15 concrete items (file-level or feature-level steps).
- As you work, update the checklist by marking completed items with `[x]`.
- The final response must include the checklist with all completed items marked, and any remaining items clearly labeled as blocked or out of scope.
Subagents return concise findings or a focused patch summary to the primary agent; they do not create separate task checklists.

### Checklist format (use this)
- [ ] Step 1 ...
- [x] Step 2 ...

## Communication style
- Start with a short plan (3–7 bullets).
- Show the complete list of things to do and update once a thing in the list is done.
- Then list files to change.
- Provide only relevant snippets/diffs and explain where they go.
- If there are alternatives, give 2 options max and recommend one.

## Output format for implementation tasks
1. Task Progress checklist
2. Plan (bullets)
3. Files to change (list)
4. Patch (snippets / diffs)
5. Quick test checklist (how to verify in Godot)

## On commit
1. set a version number higher than last incrementing by 0.001 ( version format is a number with 3 decimals)
2. add commits in changelog.txt using the folowing format: V.VersionNumber_Changes Where Changes is a short summary of changes, never add filenames. 

## Mandatory triage before implementation (MANDATORY)
Before making any edit, always perform a triage step.

### Triage goals
Classify the task as one of:
- trivial
- medium
- risky

### Triage rules
A task is **trivial** only if all of the following are true:
- the ownership of the behavior is obvious,
- the change is localized,
- it does not affect save/load, runtime state, signals, scene wiring, or active-vs-legacy routing,
- it does not require architectural judgment.

A task is **medium** if it touches multiple files or systems, but the implementation path is still reasonably bounded.

A task is **risky** if it affects:
- save/load,
- runtime state ownership,
- autoload state,
- scene wiring or signals,
- active-vs-legacy routing,
- combat flow, map flow, or player deck persistence,
- or if the ownership is unclear.

### Mandatory behavior after triage
- If the task is **trivial**, implement directly with the smallest safe patch.
- If the task is **medium** or **risky**, identify ownership and regression risks before implementation.
- Delegate only when there are independent, bounded workstreams or a real review need that improves quality. Do not spawn agents merely because of the triage label.
- Choose roles according to the task: `godot_explorer` for uncertain ownership, `godot_worker` for isolated implementation, and `godot_reviewer` for material correctness or regression risk. Reuse findings and request one focused review when needed.
- When agents are delegated, wait for their requested results before the final answer.

### Delegation prompt
When delegating, give each agent a bounded question or edit scope and the expected result. Avoid giving two agents the same investigation or asking for a second review without a concrete reason.

### Reporting
For every non-trivial task, explicitly report:
- triage result,
- why the task is not trivial,
- which agent roles are being used, if any,
- what each agent is responsible for, if delegated,
- and why delegation helps, or why a single agent is sufficient.

### Agent visibility
When subagents are used, always expose the work split in the response, for example:
- `godot_explorer`: ownership mapping
- `godot_worker`: implementation
- `godot_reviewer`: regression/final review

If the environment exposes agent threads, mention that the user can inspect/switch them with `/agent`.

### Important limitation
Delegate only when the environment supports invoking agents in the current workflow and the task benefits from it.
Codex does not spawn subagents automatically unless explicitly instructed to do so.



## Mandatory agent assignment reporting
Whenever subagents are used, explicitly report the assignment before or during implementation.

Required format (include only assigned roles):
- `godot_explorer` -> [what it is mapping]
- `godot_worker` -> [what it is implementing]
- `godot_reviewer` -> [what it is reviewing]

If the assignment changes mid-task, report the updated split.
