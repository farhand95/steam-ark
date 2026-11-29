---
name: codebase-onboarding
description: Analyze an unfamiliar codebase and generate a structured onboarding guide with architecture map, key entry points, conventions, and a primary GEMINI.md (or CLAUDE.md). Use when joining a new project or setting up an AI agent for the first time in a repo.
metadata:
  origin: ECC
---

# Codebase Onboarding

Systematically analyze an unfamiliar codebase and produce a structured onboarding guide. Designed for developers and AI agents joining a new project or configuring workspace manifests (`GEMINI.md`, `CLAUDE.md`) in an existing repo for the first time.

## When to Use

- First time opening a project with Antigravity / Gemini or Claude Code
- Joining a new team or repository
- User asks "help me understand this codebase"
- User asks to generate or update `GEMINI.md` or `CLAUDE.md` for a project
- User says "onboard me" or "walk me through this repo"

## How It Works

### Phase 1: Reconnaissance

Gather raw signals about the project without reading every file. Run these checks in parallel:

```
1. Package manifest detection
   → package.json, go.mod, Cargo.toml, pyproject.toml, pom.xml, build.gradle,
     Gemfile, composer.json, mix.exs, pubspec.yaml

2. Framework fingerprinting
   → next.config.*, nuxt.config.*, angular.json, vite.config.*, svelte.config.*,
     django settings, flask app factory, fastapi main, rails config

3. Entry point identification
   → main.*, index.*, app.*, server.*, cmd/, src/main/, src/routes/

4. Directory structure snapshot
   → Top 2 levels of the directory tree, ignoring node_modules, vendor,
     .git, dist, build, __pycache__, .next

5. Agent manifest & instruction detection (Prioritize GEMINI.md)
   → GEMINI.md (primary), AGENTS.md, CLAUDE.md, .agents/rules/, .cursorrules,
     .eslintrc*, .prettierrc*, tsconfig.json, Makefile, Dockerfile,
     docker-compose*, .github/workflows/, .env.example, CI configs

6. Test structure detection
   → tests/, test/, __tests__/, *_test.go, *.spec.ts, *.test.js,
     playwright.config.*, pytest.ini, jest.config.*, vitest.config.*
```

### Phase 2: Architecture Mapping

From the reconnaissance data, identify:

**Tech Stack**
- Language(s) and version constraints
- Framework(s) and major libraries
- Database(s) and ORMs
- Build tools and bundlers
- CI/CD platform

**Architecture Pattern**
- Monolith, monorepo, microservices, or serverless
- Frontend/backend split or full-stack
- API style: REST, GraphQL, gRPC, tRPC

**Key Directories**
Map the top-level directories to their purpose:

```
src/routes/      → Application pages & route endpoints
src/lib/         → Shared utilities, stores, and feature modules
src/components/  → Reusable UI primitives
tests/           → Playwright E2E and unit test suites
scripts/         → Build, verification, and deployment scripts
```

**Data Flow**
Trace one request/interaction from entry to response:
- Where does a request enter? (router, handler, page controller)
- How is it validated? (middleware, schemas, guards)
- Where is business logic? (services, models, state controllers)
- How does it reach the database or backend? (Supabase MCP, ORM, REST, repositories)

### Phase 3: Convention Detection

Identify patterns the codebase already follows:

**Naming Conventions**
- File naming: kebab-case, camelCase, PascalCase, snake_case
- Component/class naming patterns
- Test file naming: `*.test.ts`, `*.spec.ts`, `*_test.go`

**Code Patterns**
- Error handling style: try/catch, Result types, error codes
- Dependency injection or direct imports
- State management approach (Svelte 5 Runes, Redux, Zustand)
- Async patterns: promises, async/await

**Git Conventions**
- Branch naming from recent branches
- Commit message style from recent commits
- PR workflow (squash, merge, rebase)
- If the repo has no commits yet or only a shallow history, skip this section and note "Git history unavailable or too shallow to detect conventions"

### Phase 4: Generate Onboarding Artifacts

Produce two outputs:

#### Output 1: Onboarding Guide

```markdown
# Onboarding Guide: [Project Name]

## Overview
[2-3 sentences: what this project does and who it serves]

## Tech Stack
| Layer | Technology | Version | Purpose |
|-------|-----------|---------|---------|
| Language | TypeScript | 5.x | Strictly-typed application logic |
| Framework | SvelteKit | 2.x | Fullstack / SPA architecture |
| Database | Supabase / PostgreSQL | 16 | BaaS with multi-schema partitioning |
| Testing | Playwright | 1.45+ | Unified E2E & visual QA platform |

## Architecture
[Diagram or description of how components and services connect]

## Key Entry Points
- **Routes / UI pages**: `src/routes/` — application views
- **State & Runes**: `src/lib/stores/` — reactive state controllers
- **Backend / Database**: Supabase schemas and edge functions
- **Config**: `playwright.config.ts`, `vite.config.ts`

## Directory Map
[Top-level directory → purpose mapping]

## Request Lifecycle
[Trace one request/interaction from entry to response]

## Conventions
- [File naming pattern]
- [Error handling approach]
- [Testing patterns]
- [Git workflow]

## Common Tasks
- **Run dev server**: `npm run dev`
- **Run tests**: `npx playwright test`
- **Run typecheck**: `npm run check`
- **Build for production**: `npm run build`

## Where to Look
| I want to... | Look at... |
|--------------|-----------|
| Add a route / page | `src/routes/` |
| Add a test spec | `tests/e2e/` |
| Inspect database / schema | Supabase MCP or `supabase/migrations/` |
| Change build config | `vite.config.ts` |
```

#### Output 2: Primary GEMINI.md (with CLAUDE.md / AGENTS.md sync)

Prioritize **`GEMINI.md`** as the authoritative instruction and ecosystem manifest for Antigravity and Gemini agents. If `GEMINI.md` already exists, read it first and enhance it — preserve existing instructions and modular rule imports. If `CLAUDE.md` exists, ensure instructions are synchronized or cross-referenced, keeping `GEMINI.md` as the primary standard.

```markdown
# Project Name: Developer & Agent Guide

> **Scope:** [Core project purpose and boundary]  
> **Working Directory:** [Target subfolder or repository root]  

---

## Tech Stack
- **Framework:** [Detected framework and version]
- **Language:** [Language and runtime version]
- **Database / Backend:** [Detected BaaS / DB]
- **Testing:** [Detected test runner and fixtures]

---

## Code Style & Architecture
- [Detected file and component naming conventions]
- [State management patterns]
- [Error handling invariants]
- [Zero backdoor / security guardrails]

---

## Build & Test Commands
- **Dev:** `[detected dev command]`
- **Build:** `[detected build command]`
- **Check / Lint:** `[detected lint command]`
- **Test:** `[detected test command]`

---

## Key Entry Points
- **Primary Routes / Pages:** `[detected paths]`
- **Core Services / State:** `[detected paths]`
- **Test Specs & Fixtures:** `[detected paths]`
```

## Best Practices

1. **Prioritize GEMINI.md** — treat `GEMINI.md` as the primary instruction source for Google Antigravity / Gemini workspaces. Enhance existing files rather than replacing them.
2. **Don't read everything** — reconnaissance should use Glob and Grep, not Read on every file. Read selectively only for ambiguous signals.
3. **Verify, don't guess** — if a framework is detected from config but the actual code uses something different, trust the code.
4. **Stay concise** — the onboarding guide should be scannable in 2 minutes. Details belong in the code or modular `.agents/rules/`.
5. **Flag unknowns** — if a convention can't be confidently detected, say so rather than guessing.

## Anti-Patterns to Avoid

- Defaulting to `CLAUDE.md` when `GEMINI.md` is the primary workspace standard.
- Generating a manifest that is longer than 100-120 lines without modularizing into `.agents/rules/`.
- Listing every minor dependency — highlight only the ones that shape code architecture.
- Copying the README without adding structural and architectural insight.
