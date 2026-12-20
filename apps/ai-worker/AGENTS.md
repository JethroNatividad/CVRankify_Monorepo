# apps/ai-worker

Python 3.11 BullMQ consumer. Job names, payloads, and the `statusAI` enum are defined in the root
`AGENTS.md`, and the three-file edit rule for adding a job type lives there too. Nothing here validates
any of it.

## Run

- The venv must be `apps/ai-worker/env`; the scripts hardcode `env/bin/python`.
- Start from `apps/ai-worker`: imports are `from src....` and `load_dotenv()` reads the `.env` symlink
  beside them. `bun --filter ai-worker dev` runs `dev.py`, a watchdog that restarts `main.py` on `.py`
  changes.
- `main.py` routes by `job.name`, warms models via `preload_models()` at startup, then blocks on a
  shutdown event.

## Layering

- `src/workers/*` orchestrate: read `job.data`, call services, persist status through `APIClient`.
- `src/services/*` stay free of I/O apart from Ollama, and wrap failures as
  `ValueError(f"Failed to <verb>: {e}") from e`.
- `src/utils/ollama.py` is the only way to reach a model. `src/config/settings.py` holds env (every var
  required, no defaults); `src/config/constants.py` holds the enums.
- All persistence is tRPC over HTTP through `src/services/api_client.py` — 30 s timeout, no retry.

## Models

- Every prompt lives in `modelfiles/<name>/Modelfile` as the SYSTEM message; Python sends raw content
  only. All derive from `qwen3.5:4b` at temperature 0.
- Tags are hardcoded in `resume_parser.py` and `resume_scoring.py`. Directory names use underscores and
  most tags use dashes, but `skills_score` and `exp_relevance_eval` keep their underscores.
- No `format="json"` and no retry. `clean_response()` strips the `</think>` block and code fences, so
  valid JSON rests on prompt discipline. `json_fixer` exists but nothing calls it.
- `num_ctx` is 8192 (10192 for the skills extractor) and each extractor receives the full resume, so long
  resumes are truncated rather than chunked.

## Traps

- **Silent failure is the design.** Both workers catch every exception, write `statusAI: failed`, and
  return, so BullMQ records the job as completed: retries are unset (default 1) and MySQL is the only
  place a failure shows up.
- Concurrency is 1, and blocking `requests`/`ollama`/`pypdfium2` calls run under `asyncio.to_thread`.
  Raising concurrency without making the handlers async will block the event loop.
- Extraction is `pypdfium2` on bytes in memory — no OCR. A scanned PDF yields empty text and three LLM
  calls against it, not an error. The README's tesseract/poppler packages are unused; `unstructured` is
  pinned but never imported.
- `preload_models()` warms six models on every boot and every watchdog restart, and a failed load only
  prints and continues.
- Scoring semantics: skill weight `>= 10` means required, and an unmatched required skill disqualifies;
  criteria weights sum to 1. Education and experience scores add a bonus above 100, so `overallScoreAI`
  can exceed 100 too.
- `reParseApplicants` in `apps/web/src/server/api/routers/job.ts` queues `process-resume` without
  `resumePath`, so every applicant it touches fails. Copy the payload shape from `applicant.ts`.
- `extraction_worker.py` prints the whole resume and `resume_parser.py` prints full model output — PII in
  container logs.
- `minio_client.py` calls `get_settings()` at import, so anything importing it needs the full env,
  including bare test collection.
- `queue_score_resume` round-trips through the web app, so `API_BASE_URL` must be reachable from here.

## Verify

`env/bin/pytest` from `apps/ai-worker` — the suite is live, as the root file warns. There is no
`conftest.py` or pytest config; imports resolve because every test directory is a package under `tests/`.
