# apps/web

Next 15 App Router, React 19, tRPC v11, Prisma on MySQL, NextAuth v5 beta, Tailwind v4, shadcn/ui.
Cross-app contracts — queue payloads, `statusAI`, env layout — are in the root `AGENTS.md`.

## Layout

- `src/app` — every route. `_components/` holds shared UI; each route keeps its own `_components/` beside
  its `page.tsx`. `api/` holds the route handlers.
- `src/server` — `api/trpc.ts` (procedure tiers), `api/root.ts` (router registry), `api/routers/*`,
  `auth/`, `db.ts` (Prisma singleton).
- `src/lib` — `queue.ts`, `minio.ts`, `types.ts` (serialized DTOs), `utils.ts` (`cn`).
- `src/trpc` — `react.tsx` (client), `server.ts` (RSC caller, `HydrateClient`).
- Imports use the `~/*` alias. There is no `components/` or `hooks/` directory despite what
  `components.json` aliases suggest.

## Procedures

- A new router is a file in `src/server/api/routers/` **plus** a manual entry in `root.ts`.
- Tiers: `publicProcedure`, `protectedProcedure`, `externalAIProcedure` (`x-api-key`, for worker callbacks,
  no session).
- Ownership is per procedure: after fetching an applicant or job, compare `job.createdById` with
  `ctx.session.user.id` yourself. Any new procedure that returns user data needs that check.
- `.input()` is zod with explicit bounds; success payloads are `{ success: true, ... }`.
- Routers throw bare `Error`, which surfaces as a 500. Field-level errors use the `"field:message"` string
  that `setup-form` splits back out.
- No Prisma `Decimal` crosses tRPC or RSC props: map to `Number`/`String` and extend the `Omit<...>` DTOs
  in `src/lib/types.ts`.

## Pages

- `page.tsx`/`layout.tsx` are async server components calling `api` from `~/trpc/server`. Anything with
  state or hooks gets `"use client"` and drives `~/trpc/react`.
- Access guards live in layouts and pages (`dashboard/layout.tsx` redirects to `/auth/signin`);
  `src/middleware.ts` only sets the `x-pathname` header, which the `/setup` first-run gate reads.
- Next 15: `params` and `searchParams` are Promises — `await params` in pages and route handlers.
- There is no route segment config anywhere. The root layout's `headers()` and `auth()` calls make every
  route dynamic, so `revalidate` or `force-static` will not behave as expected.

## Style

- kebab-case filenames, PascalCase components. App components default-export; `_components/ui/*` shadcn
  primitives named-export.
- Forms: zod schema, `useForm({ resolver: zodResolver(...) })`, shadcn `Form`, `sonner` toast, and
  `utils.<router>.<proc>.invalidate()` on success.
- Tailwind v4 is CSS-first: no `tailwind.config.*`. Use tokens (`bg-muted`, `text-muted-foreground`,
  `border-border`), never raw colors. Icons from `lucide-react`.
- Env is read through `~/env`; a new var goes into both the schema and `runtimeEnv` in `src/env.js`.
  `AI_SERVICE_API_KEY` is read raw in `trpc.ts` and is deliberately absent from that schema.

## Traps

- `src/lib/queue.ts` opens a Redis connection at import time — keep it inside server routers.
- `/api/upload` has no auth check; the public apply flow depends on that.
- There are no `NEXT_PUBLIC_*` vars; browser-facing data arrives through tRPC or RSC props.
- `db:seed` points at a missing `prisma/seed.ts`; the first admin is created at `/setup`.
- No `loading.tsx` or `error.tsx` exist; detail pages call `notFound()` instead.
- `routers/post.ts` is still-registered T3 boilerplate, reachable as `post.hello`.
- `no-misused-promises` is configured with `checksVoidReturn.attributes: false`, which is what makes
  `onSubmit={form.handleSubmit(asyncFn)}` legal. Intended — leave the config alone.

## Verify

`bun --filter web check`
