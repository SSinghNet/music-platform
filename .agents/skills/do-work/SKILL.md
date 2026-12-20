---
name: do-work
description: List the planned tasks for the music platform and implement the ones the owner approves. Use when the owner says "do work", asks what tasks there are, or asks what to work on next.
---

# Do work

The task list is `docs/tasks.md`.

## 1. Show the tasks

1. Read `docs/tasks.md`.
2. Check each status against the repos before reporting it. A task may already be done, or a date or a task it waits on may have passed. Use today's date for dated tasks.
3. Show every task that is not done, with its number, title, status and one line on what it involves. For a waiting or blocked task, say what it waits on.
4. Recommend which task to do next and why, in one or two sentences.
5. Ask which task, or which part, to implement. Do not change anything before the owner approves a task.

## 2. Plan the approved task

1. Read the docs the task names, and the `AGENTS.md` of every repo it touches.
2. Ask about any decision the docs do not settle. Never invent one.
3. Give a short plan: what changes in which repo, and how it will be checked.
4. Ask whether to commit and push when the checks pass. Ask separately before anything outside the repos, such as creating a GitHub repo or touching production.

## 3. Implement

1. Follow the root `AGENTS.md` and each repo's own `AGENTS.md`, including the order for submodules and contract changes.
2. Run every check the task's "Done when" line names, plus the repo's usual tests and checks.
3. Commit and push only if the owner said yes in step 2.

## 4. Record the result

1. Update the task in `docs/tasks.md`: set it to done, or record what remains.
2. Add any new task the work revealed, with a status.
3. Update the other docs with anything decided while working.
4. Report what was done, what the checks showed, and what is left.
