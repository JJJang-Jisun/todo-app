---
description: "Task list for 003-supabase-realtime-sync"
---

# Tasks: Supabase + Vercel 멀티 디바이스 실시간 동기화

**Input**: Design documents from `specs/003-supabase-realtime-sync/`
**Prerequisites**: [plan.md](./plan.md), [spec.md](./spec.md), [research.md](./research.md), [data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md)

**Tests**: TDD는 **비협상** (헌법 v1.2.0 Principle I). 모든 user story 안에서 테스트가 구현 앞에 오며 사전에 실패가 관찰되어야 한다 (`/speckit-tasks`의 "tests optional" 기본값을 무효화).

**Organization**: 사용자 스토리(US1·US2·US3·US4)별로 phase가 분할되고, 각 phase는 **lecture-N** 강의 회차와 1:1로 매핑된다 (헌법 VI Lecture-Branch Hygiene과 정합). 강의 끝에서 `lecture-N` 태그를 push한다.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: 다른 파일·서로 의존 없음 → 병렬 가능
- **[Story]**: US1 / US2 / US3 / US4 (Setup·Foundational·Polish는 라벨 없음)
- 모든 task는 정확한 파일 경로를 포함

## 강의 회차 매핑

| 강의 | 범위 | 인수 시점 (SC) | 태그 |
|---|---|---|---|
| **lecture-1** | Phase 1 Setup + Phase 2 Foundational | 002 호환 fallback 유지 (SC-103) | `lecture-1` |
| **lecture-2** | Phase 3 US2 Auth (P1) | OAuth/email 로그인 + RouteGuard | `lecture-2` |
| **lecture-3** | Phase 4 US1 Realtime Sync (P1) | 3초 내 다중 기기 동기화 (SC-101) | `lecture-3` |
| **lecture-4** | Phase 5 US3 localStorage Import (P2) | atomic import (SC-104) | `lecture-4` |
| **lecture-5** | Phase 6 US4 Vercel Deploy (P2) | master push → prod 5분 (SC-105) | `lecture-5` |
| **lecture-6** | Phase 7 Polish | 전체 SC 통과 확인 + 문서 | `lecture-6` |

---

## Phase 1: Setup (Lecture 1, Part A)

**Purpose**: 의존성 추가, 환경 설정 파일, supabase CLI 구조 초기화

- [ ] T001 Add `@supabase/supabase-js` ^2 and `@supabase/ssr` ^0.5 to `package.json` and run `npm install`
- [ ] T002 [P] Create `.env.local.example` with `NEXT_PUBLIC_SUPABASE_URL=` and `NEXT_PUBLIC_SUPABASE_ANON_KEY=` placeholders and a comment pointing to [quickstart.md](./quickstart.md)
- [ ] T003 [P] Initialize Supabase CLI structure: create `supabase/config.toml` (run `supabase init` or copy minimal config; commit only non-secret files)
- [ ] T004 [P] Update [README.md](../../README.md) to add a "Supabase 모드 / 002 호환 모드" 토글 안내 단락 (link to [quickstart.md](./quickstart.md))
- [ ] T005 [P] Add `supabase/` and `.env.local` patterns to `.gitignore` (config.toml은 commit, seed/local DB 데이터는 ignore)

**Checkpoint (Lecture 1A)**: 의존성 설치되고 `npm run build`가 여전히 성공해야 한다. 환경변수는 아직 없으므로 002 모드로 빌드된다.

---

## Phase 2: Foundational (Lecture 1, Part B — Blocking)

**Purpose**: 모든 user story가 의존하는 Supabase 기본 모듈, 마이그레이션, 빌드 프로파일 분기. **이 phase가 끝나기 전 어떤 user story도 시작할 수 없다.**

### Tests (작성 → 실패 확인 → 다음 단계)

- [ ] T006 [P] Write unit test for `IS_CLOUD` logic in `tests/unit/lib/supabase/env.test.ts` — empty / partial / full env 조합 모두 검증 (FR-501~503)
- [ ] T007 [P] Write unit test for browser client factory in `tests/unit/lib/supabase/client.test.ts` — `IS_CLOUD=false`일 때 null/stub, true일 때 실제 클라이언트 반환
- [ ] T008 [P] Write unit test for server client factory in `tests/unit/lib/supabase/server.test.ts` — App Router cookies wiring 검증
- [ ] T009 [P] Write `tests/sql/rls.test.sql` — 두 가짜 사용자(`uid_a`, `uid_b`) 시드 후 `auth.uid()` 모킹 (set local jwt) → `uid_a`가 `uid_b`의 task SELECT/UPDATE/DELETE 시도 시 0행 또는 거부되는지 단언 (TR-103 / SC-102)

### Implementation

- [ ] T010 [P] Implement `src/lib/supabase/env.ts` — `IS_CLOUD` boolean export, env validation, 두 키 모두 비어있지 않을 때만 true (FR-503)
- [ ] T011 [P] Implement `src/lib/supabase/client.ts` — `createBrowserClient` from `@supabase/ssr`, `IS_CLOUD=false`일 때 throw 대신 null safe stub
- [ ] T012 [P] Implement `src/lib/supabase/server.ts` — `createServerClient` for Server Components / Route Handlers with Next.js cookies
- [ ] T013 Create `supabase/migrations/0001_init_schema.sql` by copying contents of [contracts/data-model.sql](./contracts/data-model.sql)
- [ ] T014 Create `supabase/migrations/0002_rls_policies.sql` by copying contents of [contracts/rls.sql](./contracts/rls.sql)
- [ ] T015 Verify migration applies cleanly: run `supabase db reset` locally, then run `psql -f tests/sql/rls.test.sql` and confirm all assertions pass (T009 GREEN)
- [ ] T016 Extend `src/lib/store/` with a thin **adapter interface** (`TaskStoreAdapter`): same shape as 002 store; default impl wraps existing localStorage code. Cloud adapter will be added in US1.
- [ ] T017 Implement `src/components/shared/RouteGuard.tsx` — when `IS_CLOUD=false` pass-through; when true and session missing, redirect to `/` (FR-102). Wire into `/main`, `/calendar`, `/stats` `layout.tsx` files.
- [ ] T018 [P] Write a smoke test in `tests/unit/components/shared/RouteGuard.test.tsx` — both modes covered

**Checkpoint (Lecture 1 complete)**: 002 호환 모드(env 없음)에서 `npm test`·`npm run build`·`npm run dev` 모두 100% 그대로 통과해야 한다 (SC-103 1차 검증). RLS SQL 테스트도 로컬 supabase 위에서 통과. → **tag `lecture-1`**

---

## Phase 3: User Story 2 - 실제 인증으로 로그인한다 (Priority: P1) 🎯 Lecture 2

**Goal**: Google / GitHub OAuth + email/password 로그인이 동작하고, 보호된 경로는 로그인 없이는 접근할 수 없다 (FR-101~105 / US2).

**Independent Test**: 로그인 없이 `/main` 접근 → `/`로 리다이렉트. OAuth 또는 email/password 로그인 → 메인 진입. 로그아웃 → 다시 `/`로 이동.

**Parallel note**: US1과 P1 동급. US1의 일부 task(T026~T028: realtime 모듈 자체)는 US2 완료 전에도 *테스트 및 모듈 골격*만 작성 가능 (병렬 슬롯). 단 통합 wiring(T031~T036)은 US2 의 세션이 있어야 의미가 있으므로 직렬.

### Tests for User Story 2 (구현 전 작성 → 실패 확인)

- [ ] T019 [P] [US2] Write `tests/integration/auth-flow.test.ts` — mock supabase Auth, simulate OAuth callback with code, assert session cookie set + redirect to `/main`
- [ ] T020 [P] [US2] Write `tests/unit/components/login/LoginForm.test.tsx` — email/password 입력 → `signInWithPassword` 호출, 실패 시 에러 메시지 노출
- [ ] T021 [P] [US2] Write `tests/unit/components/shared/RouteGuard.test.tsx` (이미 T018 있음, US2용 케이스 추가) — `IS_CLOUD=true` + 세션 없음 → `/` redirect 검증
- [ ] T022 [P] [US2] Write `tests/unit/lib/supabase/repository.test.ts` skeleton — 세션 없이 호출 시 빈 결과 / throw 없이 처리 (방어적)

### Implementation for User Story 2

- [ ] T023 [US2] Implement `src/lib/supabase/repository.ts` — `getTasks` / `createTask` / `updateTask` / `deleteTask` + `getSubtasks` / `createSubtask` / `updateSubtask` / `deleteSubtask`. Uses `supabase.from('tasks')` / `subtasks`. `user_id` 자동 채움(현재 세션 uid).
- [ ] T024 [P] [US2] Implement `src/app/(auth)/callback/route.ts` — Route Handler: get `code` from query, call `supabase.auth.exchangeCodeForSession(code)`, redirect to `next` query param (default `/main`)
- [ ] T025 [P] [US2] Implement `src/app/(auth)/signout/route.ts` — Route Handler: `supabase.auth.signOut()`, redirect to `/`
- [ ] T026 [US2] Wire `src/components/login/*` — Google/GitHub 버튼이 `supabase.auth.signInWithOAuth({ provider, options: { redirectTo: <callback url> } })` 호출. Email/password 폼이 `signInWithPassword`.
- [ ] T027 [US2] Add inline error UI in `src/components/login/LoginForm.tsx` — 잘못된 자격증명 시 디자인 토큰 기반 빨강 텍스트 (Acceptance Scenario 3)
- [ ] T028 [US2] Add "로그아웃" action to SideNav footer in `src/components/shared/SideNav.tsx` — POST form to `/signout` route (또는 client `supabase.auth.signOut`); `IS_CLOUD=false`일 때는 숨김
- [ ] T029 [US2] "로그인 상태 유지" 체크박스를 Supabase `persistSession` 옵션과 연결 (FR-105). Default behavior 검증.

**Checkpoint (Lecture 2 complete)**: 로그인 없이 `/main` 접근 시 리다이렉트 OK. OAuth + email/password 모두 로그인 동작. 002 모드에서는 RouteGuard pass-through 유지. → **tag `lecture-2`**

---

## Phase 4: User Story 1 - 같은 계정으로 두 기기에서 동시에 작업한다 (Priority: P1) 🎯 Lecture 3

**Goal**: 같은 사용자의 두 디바이스 간 변경이 3초 내 동기화된다 (FR-201~205 / US1 / SC-101).

**Independent Test**: 두 브라우저 세션(시크릿/일반)에서 같은 계정으로 로그인 → A에서 추가/완료/삭제 → B에 3초 내 반영.

### Tests for User Story 1 (구현 전 작성 → 실패 확인)

- [ ] T030 [P] [US1] Write `tests/integration/sync.test.ts` — 두 supabase-js 클라이언트 인스턴스로 같은 user에 접속, A에서 INSERT → B에서 3초 내 event 수신 단언 (SC-101)
- [ ] T031 [P] [US1] Write `tests/unit/lib/supabase/realtime.test.ts` — echo 무시: `payload.new.client_id === self.clientId` → store 갱신 호출 안 됨 (FR-204)
- [ ] T032 [P] [US1] Write same file additional case — UPDATE with older `updated_at` 무시 (last-write-wins, Edge Case 1)
- [ ] T033 [P] [US1] Write same file additional case — 채널 `SUBSCRIBED` 진입 시 전체 fetch + reconcile 호출 (R-12 / FR-205 / SC-106)
- [ ] T034 [P] [US1] Write `tests/integration/sync-delete-detail.test.ts` — A에서 DELETE → B에서 그 task의 상세 패널이 빈 상태로 (Edge Case 4 / US1 Scenario 5)

### Implementation for User Story 1

- [ ] T035 [US1] Implement `src/lib/supabase/realtime.ts` — `subscribeUserChannels(uid, { onTaskChange, onSubtaskChange })`: 두 채널 구독 (`tasks-user:<uid>`, `subtasks-user:<uid>`), filter `user_id=eq.<uid>`. echo 무시, LWW 비교, reconcile 콜백. 클라이언트 `client_id`(UUID)는 모듈 lazy init.
- [ ] T036 [P] [US1] Implement client_id session util in `src/lib/supabase/clientId.ts` — module-scoped UUID, exported `getClientId()` (used by both realtime.ts and repository.ts)
- [ ] T037 [US1] Extend `src/lib/supabase/repository.ts` from T023 — every INSERT/UPDATE includes `client_id: getClientId()` (FR-204)
- [ ] T038 [US1] Implement cloud-mode adapter in `src/lib/store/cloudAdapter.ts` — wraps repository for CRUD, attaches realtime subscription, applies events to in-memory store. Implements `TaskStoreAdapter` from T016.
- [ ] T039 [US1] Switch `src/lib/store/index.ts` to pick adapter based on `IS_CLOUD` — component code unchanged (FR-503 single branch point)
- [ ] T040 [P] [US1] Add error toast on Realtime `CHANNEL_ERROR` / `TIMED_OUT` in `src/lib/supabase/realtime.ts` — surface to UI via store event (Edge Case: 네트워크 단절)
- [ ] T041 [US1] Ensure `src/components/main/DetailPanel.tsx` (and similar) listens for store DELETE events and clears selection when current task disappears (Edge Case 4)
- [ ] T042 [US1] Update `src/components/main/CategoryDot.tsx` (or equivalent) to read `category_id` from DB row through client constant map (FR-302)

**Checkpoint (Lecture 3 complete)**: 두 디바이스 동기화 3초 내 검증 (SC-101). Echo 무시 / LWW / reconcile 모두 GREEN. RLS는 여전히 강제됨. → **tag `lecture-3`**

---

## Phase 5: User Story 3 - 기존 localStorage 할 일을 첫 로그인 시 가져온다 (Priority: P2) 🎯 Lecture 4

**Goal**: 첫 로그인 시 localStorage 데이터를 명시적 다이얼로그로 1회 import할 수 있다 (FR-401~403 / US3).

**Independent Test**: 002 모드에서 task N개 생성 → 003 로그인 → import 다이얼로그 → "가져오기" → 서버에 N개, 다른 기기에서 보임. 부분 실패 시 전체 롤백 (SC-104).

### Tests for User Story 3

- [ ] T043 [P] [US3] Write `tests/unit/components/shared/ImportDialog.test.tsx` — local 데이터 + flag 없음 → 1회 표시, flag 있음 또는 데이터 없음 → 비표시
- [ ] T044 [P] [US3] Write `tests/unit/lib/import.test.ts` — 002 task/subtask 형태 → RPC payload jsonb 모양 변환
- [ ] T045 [P] [US3] Write `tests/integration/import-rpc.test.ts` — payload로 `supabase.rpc('import_local_data', { payload })` 호출 시 모든 row 존재; 인위적 실패 시 전체 롤백 (SC-104)

### Implementation for User Story 3

- [ ] T046 [US3] Implement `src/lib/import.ts` — `buildImportPayload(): { tasks, subtasks }` from localStorage; `runImport(): Promise<void>` calling `supabase.rpc('import_local_data')`
- [ ] T047 [US3] Implement `src/components/shared/ImportDialog.tsx` — modal with 가져오기 / 건너뛰기 / 다음에 buttons. 디자인 토큰 사용. focus trap, ESC close, aria-label.
- [ ] T048 [US3] Implement localStorage flag at `src/lib/import.ts` — `markImported(): void`, `hasImported(): boolean`
- [ ] T049 [US3] Wire `ImportDialog` into `src/app/main/layout.tsx` — show once per session if `IS_CLOUD && session && !hasImported() && hasLocalData()`
- [ ] T050 [US3] Add full rollback error toast on import failure — surface RPC exception to user (Edge Case: import 중 실패)

**Checkpoint (Lecture 4 complete)**: 002 → 003 마이그레이션 사용자 경험 완결. 부분 import 없음 검증. → **tag `lecture-4`**

---

## Phase 6: User Story 4 - Vercel에 배포되어 누구나 URL로 접근한다 (Priority: P2) 🎯 Lecture 5

**Goal**: master push → Vercel production URL 자동 갱신; preview URL on feature branch; 002 호환 빌드 프로파일 검증 (FR-601~603 / US4 / SC-103·105).

**Independent Test**: master에 small commit/push → Vercel build trigger → 5분 내 production URL에서 동작 확인. 환경변수 빈 preview에서 002 모드 폴백 확인.

### Tests for User Story 4

- [ ] T051 [P] [US4] Write `tests/manual/vercel-fallback.md` — manual smoke test plan: env vars 없는 preview deploy → 로그인 없이 진입, localStorage 모드 (SC-103 final)
- [ ] T052 [P] [US4] Add CI smoke build to `package.json` scripts — `test:build:fallback` runs `unset NEXT_PUBLIC_SUPABASE_URL && next build`

### Implementation for User Story 4

- [ ] T053 [US4] Add `vercel.json` only if Next.js default routing is insufficient (대부분 불필요 — 생략 가능, 그 경우 task를 closed로 표시)
- [ ] T054 [P] [US4] Refresh [quickstart.md](./quickstart.md) "배포" 섹션을 실제 Vercel project URL로 갱신 (production URL 기록)
- [ ] T055 [P] [US4] Add Vercel deploy badge to [README.md](../../README.md) (Vercel 대시보드의 SVG 배지 URL 사용)
- [ ] T056 [US4] Vercel project 환경변수 등록: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` (production + preview 두 셋) — manual ops task, document in commit message
- [ ] T057 [US4] First production deploy: push lecture-5 branch to master, observe deploy, record production URL in README and update [quickstart.md](./quickstart.md) verification scenarios

**Checkpoint (Lecture 5 complete)**: production URL 동작, preview URL 동작, fallback build smoke test 통과. → **tag `lecture-5`**

---

## Phase 7: Polish & Cross-Cutting (Lecture 6)

**Purpose**: 모든 SC의 최종 검증, 문서 정합성, 강의 자료 마감.

- [ ] T058 [P] Run full test suite: `npm test` (unit) + `npm run test:integration` + `psql -f tests/sql/rls.test.sql` — all GREEN. Record results in commit message.
- [ ] T059 [P] Verify SC-101 (sync p95 < 3s) with manual two-window timing test (10 trials). Record median + p95 in [quickstart.md](./quickstart.md) verification scenarios section.
- [ ] T060 [P] Verify SC-102 (RLS) — DevTools 콘솔에서 cross-user `select` 호출 → 빈 결과 또는 거부. Record screenshot in `docs/sc-102-evidence.md` (create if missing).
- [ ] T061 [P] Verify SC-103 (fallback build) — env 없이 빌드한 결과물이 002의 모든 acceptance scenario를 100% 통과. Reuse 002 test suite as smoke (`npm test` in 002 mode).
- [ ] T062 [P] Verify SC-104 (import atomicity) — 인위적 실패 케이스로 부분 import 없음 재확인.
- [ ] T063 [P] Verify SC-105 (deploy SLO) — 마지막 commit timestamp 와 Vercel production deploy timestamp 차이 < 5min.
- [ ] T064 [P] Verify SC-106 (reconcile) — 두 디바이스 켜놓고 한 쪽 wifi off → 변경 → wifi on → 자동 reconcile.
- [ ] T065 [P] Verify SC-107 (TDD evidence) — `git log --all --grep="\[RED\]"` 또는 commit history로 각 테스트가 구현 전 commit에 들어갔는지 확인.
- [ ] T066 Update [README.md](../../README.md) with final architecture overview, link to production URL, lecture-N tag guide.
- [ ] T067 Update [CLAUDE.md](../../CLAUDE.md) SPECKIT marker if it changed (currently points to 003 plan — verify).
- [ ] T068 Final lecture-6 tag and short changelog entry in spec.md Notes section.

**Checkpoint (Lecture 6 complete)**: spec 003 모든 SC GREEN, 모든 lecture 태그 push됨, README/quickstart 최신화. **003 feature DELIVERED.**

---

## Dependencies & Execution Order

### Phase 의존성

```
Phase 1 (Setup, L1A)  ──► Phase 2 (Foundational, L1B)
                              │
                              ├──► Phase 3 US2 Auth (L2)
                              │       │
                              │       └──► Phase 4 US1 Realtime Sync (L3)
                              │                  │
                              │                  ├──► Phase 5 US3 Import (L4)
                              │                  │
                              │                  └──► Phase 6 US4 Deploy (L5)
                              │                              │
                              └──────────────────────────────► Phase 7 Polish (L6)
```

### User Story 의존성

- **US2 (Auth, P1)**: Foundational 완료 후 시작 가능. 의존 없음.
- **US1 (Realtime Sync, P1)**: Foundational 완료 후 시작 가능 *원칙적으로 US2와 병렬* (아래 병렬 노트 참조). 통합 wiring(T038~T039)은 US2의 세션 흐름이 있어야 의미가 있어서 순서적으로 US2 후. **테스트와 모듈 골격**(T030~T036)은 US2와 병렬 작성 가능.
- **US3 (Import, P2)**: US1 + US2 완료 후 (RPC 호출이 인증된 세션과 cloud adapter를 전제).
- **US4 (Deploy, P2)**: US1 + US2 + US3 완료된 코드를 배포. 단 SC-103 fallback 검증은 US1~US3과 독립적으로 언제든 실행 가능.

### Parallel Opportunities (사용자 요청)

> **"US1·US2가 P1이라 Foundational 끝나면 두 P1을 병렬로 가능?"**
>
> **결론**: 부분 가능. 두 명 이상의 개발자/수강생이 있으면 다음 슬라이스를 동시에 진행할 수 있다.

```
Lecture 1 끝난 시점:
  ├─ Developer A (US2 트랙)
  │     T019~T029 (인증 테스트 + Route Handler + 폼 wiring)
  │
  └─ Developer B (US1 트랙 — 테스트와 격리된 모듈)
        T030~T034 (realtime 테스트), T035~T036 (realtime.ts + clientId.ts)
        
        ※ T037 (repository에 client_id 주입) 이후 task는 US2의 T023 (repository 골격) 
          완료를 기다림 → 이 지점에서 동기화 포인트 발생.

동기화 포인트(handoff):
  US2의 T023 (repository.ts 골격) ↔ US1의 T037 (client_id 추가 확장)
  → 둘 다 PR/branch가 만나는 시점.

이후 US1 트랙은 T038~T042로 진행, US2 트랙은 lecture-2 마감 작업으로 정리.
```

단일 개발자/수강생이면 강의 순서대로(L2 → L3) 직렬 진행하는 게 더 단순하고 권장.

### Within Each User Story

- 테스트(`Tests for User Story N`) → **반드시 먼저 작성, RED 확인** → 구현 (헌법 I).
- 같은 phase 안의 [P] task는 서로 다른 파일이며 병렬 가능.
- repository / adapter / realtime module 같이 한 파일 안의 점진 확장은 [P] 미부여.

---

## Parallel Example: User Story 2 (Lecture 2)

```bash
# 테스트는 병렬로 4개 동시 작성:
Task: "Write tests/integration/auth-flow.test.ts"  (T019)
Task: "Write tests/unit/components/login/LoginForm.test.tsx"  (T020)
Task: "Add cloud-mode case to tests/unit/components/shared/RouteGuard.test.tsx"  (T021)
Task: "Write tests/unit/lib/supabase/repository.test.ts skeleton"  (T022)

# 모두 RED 확인 후, 구현 단계:
Task: "Implement src/lib/supabase/repository.ts"  (T023, 직렬)
# T024 (callback route) 와 T025 (signout route) 는 병렬 가능:
Task: "Implement src/app/(auth)/callback/route.ts"  (T024)
Task: "Implement src/app/(auth)/signout/route.ts"  (T025)
# 폼 wiring은 repository 완료 후
Task: "Wire src/components/login/*"  (T026)
```

## Parallel Example: Polish (Lecture 6)

```bash
# 모든 검증 SC를 병렬로 (서로 독립적인 측정):
Task: "Verify SC-101 sync p95"  (T059)
Task: "Verify SC-102 RLS evidence"  (T060)
Task: "Verify SC-103 fallback build"  (T061)
Task: "Verify SC-104 import atomicity"  (T062)
Task: "Verify SC-105 deploy SLO"  (T063)
Task: "Verify SC-106 reconcile"  (T064)
Task: "Verify SC-107 TDD evidence"  (T065)
```

---

## Implementation Strategy

### MVP (Lecture 1 + 2 + 3 only)

1. Lecture 1: Setup + Foundational. → 002 호환 fallback 유지 확인.
2. Lecture 2: US2 Auth. → 로그인이 동작하는 cloud 모드.
3. Lecture 3: US1 Realtime Sync. → **MVP 완성**: 두 기기 간 3초 내 동기화.

**STOP and VALIDATE**: 강의 3 끝 시점에 SC-101 / SC-102 / SC-103 세 가지가 만족되면 본 spec의 핵심 가치는 이미 deliverable. Lecture 4·5는 마이그레이션 UX와 공개 배포로 가치를 더하는 부가 단계.

### Incremental Delivery

1. Lecture 1 → 의존성·인프라 OK (`lecture-1` tag).
2. Lecture 2 → 인증 OK (`lecture-2` tag).
3. Lecture 3 → 동기화 OK = **MVP 배포 가능** (`lecture-3` tag).
4. Lecture 4 → import UX 추가 (`lecture-4` tag).
5. Lecture 5 → Vercel production 공개 (`lecture-5` tag).
6. Lecture 6 → 마감 (`lecture-6` tag).

### Parallel Team Strategy (참고)

수강생이 두 명 이상이면:

- 학생 A: US2 트랙 (L2 task 진행)
- 학생 B: US1 트랙 (L3 task 중 격리된 부분 — 위 Parallel Opportunities 참조)
- 동기화 포인트에서 PR 합류 → L3 후반부 함께 진행

단일 학생/실습이면 L1 → L2 → L3 → L4 → L5 → L6 직렬 권장.

---

## Notes

- [P] = 서로 다른 파일, 의존 없음 → 병렬 OK
- [US1] / [US2] / [US3] / [US4] = 사용자 스토리 매핑 (추적용)
- 각 lecture 끝에서 `lecture-N` 태그를 push, **태그는 불변** (헌법 VI Lecture-Branch Hygiene)
- 테스트는 반드시 구현 전 RED 확인 (헌법 I)
- 한 task에서 같은 파일을 두 번 수정해야 한다면 두 task로 분리하지 말고 한 task에서 묶어서 진행
- 각 phase checkpoint에서 **002 호환 빌드 프로파일이 여전히 동작하는지** 확인 (FR-501~503)
- 비밀키(`SUPABASE_SERVICE_ROLE_KEY` 등)는 task 결과물에 절대 포함하지 않는다 (FR-603)
