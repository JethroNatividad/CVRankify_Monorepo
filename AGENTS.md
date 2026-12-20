# CVRankify

Bun-workspace monorepo (`workspaces: ["apps/*"]`) with two apps that talk over Redis and HTTP:

```
apps/web        Next 15 App Router · React 19 · tRPC v11 · Prisma/MySQL · NextAuth v5 beta · Tailwind v4
apps/ai-worker  Python 3.11 · BullMQ consumer · Ollama · persists only through the web tRPC API
```

Trust the code over the docs. All three `README.md` files are stale: T3 boilerplate and `npm` commands in
`apps/web`, tesseract/poppler that no code uses, and remnants of a deleted `apps/new-ai-worker`.

## Bring it up

1. Infra only: `docker compose -f dev.docker-compose.yml up -d` (MySQL 3306, Redis 6379, MinIO 9000/9001).
   Plain `docker compose up` builds the production stack instead. There are no healthchecks, so give MySQL
   a few seconds before step 3.
2. Env: `setup-env.sh` copies `.env.example` to the root `.env`. Append
   `API_BASE_URL=http://localhost:3000` — the worker requires it and `.env.example` omits it. Add
   `OLLAMA_HOST` if Ollama isn't on `127.0.0.1:11434`. **One env home**: the root `.env`; the script
   symlinks it into both apps and overwrites any real per-app file.
3. Deps and schema: `bun install`, `bun --filter ai-worker setup` (creates the `env` venv),
   `bun run db:generate`. Note `db:generate` is `prisma migrate dev` — it prompts for a migration name and
   needs MySQL up; client codegen is the `postinstall` hook. `bun run setup` chains these, but it stalls at
   `db:generate` when MySQL is down or nobody can answer the prompt, and it prints a harmless `ln` error
   for the deleted `apps/new-ai-worker`. Running the steps directly is more reliable.
4. Hand-built models: `ollama pull qwen3.5:4b`, then the `ollama create` commands in
   `apps/ai-worker/README.md` (the one part of that README that is accurate). Nothing automates this, and a
   missing model still starts the worker cleanly — it fails at the first job.
5. `bun run dev` — web on :3000, worker running under its restart watchdog.

## The app boundary

- **Worker → web is HTTP only.** Python has no MySQL driver; every write is
  `POST {API_BASE_URL}/api/trpc/applicant.<procedure>` with body `{"json": {...}}` and header
  `x-api-key: AI_SERVICE_API_KEY`, checked by `externalAIProcedure`. A mismatched key 401s every callback.
- **Queue payloads**, queue `REDIS_QUEUE_NAME`, produced by `apps/web/src/lib/queue.ts`:
  - `process-resume` → `{applicantId, resumePath}`, `priority: 5`
  - `score-applicant` → `{applicantId, applicantData, jobData}`, `priority: 1`; both blobs are
    `JSON.stringify`'d strings that Python re-parses. Lower number wins, so scoring finishes before a new
    extraction starts.
- **Adding a job type is a three-file edit**: a named branch in `apps/ai-worker/main.py` `process()` that
  returns a string, a plain **sync** `def <name>_worker(job)` in `apps/ai-worker/src/workers/`, and a
  producer in a web router. An unrecognized name returns `None` and is marked complete — silent failure.
- **`Applicant.statusAI` is a three-file edit**: `ApplicantStatus` in
  `apps/ai-worker/src/config/constants.py`, the `z.enum` in `apps/web/src/server/api/routers/applicant.ts`,
  and the column comment in `apps/web/prisma/schema.prisma`. The ladder is
  pending → parsing → processing → completed | failed | disqualified.
- **Upload has two hops**: `POST /api/upload` stores the file in MinIO, the returned object key goes into
  `Applicant.resume`, then it is queued as `resumePath`. A `process-resume` payload without `resumePath`
  fails the applicant.

## Checks

Nothing enforces these — no CI, no git hooks. Run them yourself.

- `bun --filter web check` — lint plus typecheck; lint is type-aware, so type errors fail it.
- `bun --filter web format:write`
- `env/bin/pytest` from `apps/ai-worker` — tests are live: real Ollama, the running web server, and
  applicant id 1 in the real database.

Commit messages have no enforced convention (history mixes `feat:`, `Feat:`, and bare subjects); write a
descriptive subject line.

## Read next

- Working in `apps/web` → `apps/web/AGENTS.md`
- Working in `apps/ai-worker` → `apps/ai-worker/AGENTS.md`

When a trap listed here is fixed, delete its line — this file's failure mode is stale sediment, not being
wrong on day one.
