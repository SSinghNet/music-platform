# music-platform

Parent repo for the music services. Each service is a git submodule with its own repo. Shared infrastructure is in `docker-compose.yml`. See `README.md` for cloning, running and adding a service.

`docs/architecture.md` describes how the services fit together, including planned ones. Read `docs/music-central.md` and `docs/legacy-migration.md` before designing or building those.

Planned work is listed in `docs/tasks.md`. When the owner says "do work" or asks what tasks there are, use the `do-work` skill in `.agents/skills/do-work/SKILL.md`. It lists the tasks and implements only what the owner approves.

Before working inside `new-music-agg/`, `music-metadata/`, `music-central/`, `music-ssingh-migration/`, `music-web/` or `music-contracts/`, read that folder's `AGENTS.md`.

## Submodules

- Run `git switch main` inside a service before editing it. `git submodule update` leaves it on a detached commit.
- Merge the change into the service's `main` through a pull request first. Then commit the new pointer here with `git add <service>`, also through a pull request.
- A change to service code never belongs in a parent commit, only the pointer does.
- For a contract change, push and tag `music-contracts` first, then update the version in each service that uses it.

## Kafka

- From the host: `localhost:9092`
- From another container: `kafka:19092`

## Comments and decisions

- Write no comments in code. This includes doc comments, TODOs and commented-out code. The only exceptions are functional directives such as `//go:build` and generated markers such as `// indirect` in `go.mod`.
- Use names and tests to make code clear. Check Go code with `grep -rnE '(^|[[:space:]])//|/\*' --include='*.go' .`, which should print nothing but directives.
- Record why a decision was made in `docs/adr/NNNN-title.md`, with Status, Context, Decision and Consequences. Write one only for a real decision.
- Never invent a reason. If the reason is not in the code, history or an ADR, ask.
- Read the relevant ADRs before changing behaviour they cover.
