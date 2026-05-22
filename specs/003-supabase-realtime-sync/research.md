# Phase 0 Research — Supabase + Vercel Realtime Sync

본 문서는 [plan.md](./plan.md)의 Technical Context에서 도출된 unknown / dependency
/ 통합 패턴에 대한 의사결정 기록이다. 각 항목은 *Decision · Rationale ·
Alternatives considered* 3단 구조.

## R-1. Supabase 클라이언트 라이브러리 선택

- **Decision**: `@supabase/supabase-js` v2 + `@supabase/ssr`.
- **Rationale**: 공식 라이브러리. App Router의 Server Component / Route Handler /
  Middleware에서 쿠키 기반 세션을 안전하게 다루는 헬퍼를 제공. 2025년 이후 권장
  스택.
- **Alternatives considered**:
  - `@supabase/auth-helpers-nextjs` — deprecated. `@supabase/ssr`로 대체됨.
  - 직접 PostgREST + WebSocket 호출 — RLS 헤더·refresh token 관리를 자작해야 함.
    헌법 III YAGNI 위반.

## R-2. OAuth 콜백 흐름

- **Decision**: Route Handler `app/(auth)/callback/route.ts`에서
  `supabase.auth.exchangeCodeForSession`을 호출한 뒤 원래 보호된 경로로 리다이렉트.
- **Rationale**: App Router 표준 패턴. Middleware를 거치지 않고 쿠키 설정을 안전히
  수행. preview/production 양쪽에서 같은 코드 경로.
- **Alternatives considered**:
  - 클라이언트 측 `getSessionFromUrl` — 라우팅 도중 인증 상태가 일시적으로 깨질 수
    있어 권장 X.

## R-3. Realtime 구독 패턴 — 단일 사용자 전체 데이터

- **Decision**: 사용자당 두 채널 구독 — `tasks-user:<uid>`, `subtasks-user:<uid>`.
  postgres_changes 이벤트(INSERT/UPDATE/DELETE) 모두 listen. 필터는 `user_id=eq.<uid>`.
- **Rationale**: 같은 사용자의 모든 변경을 한 번에 받음. 채널 수 일정 (사용자당
  2개), RLS와 일관.
- **Alternatives considered**:
  - task별 채널 — 채널 수 폭증, 구독 비용 증가.
  - global broadcast — RLS 정책 우회 위험.

## R-4. 자기 echo 무시 (FR-204)

- **Decision**: 변경 발생 시 클라이언트가 부여한 `client_id` (UUID)를 row에
  포함시켜 INSERT/UPDATE. Realtime 이벤트 도착 시 payload의 `client_id`가 이번
  세션의 client_id와 같으면 무시.
- **Rationale**: 낙관적 UI 갱신 후 Realtime echo로 두 번 갱신되는 문제 방지. Supabase
  Realtime은 자기 변경도 echo한다.
- **Alternatives considered**:
  - 낙관적 UI 포기, Realtime 이벤트만으로 갱신 — US1의 즉시성 손상.

## R-5. RLS 정책 형태

- **Decision**: `profiles`/`tasks`/`subtasks` 세 테이블 모두 `auth.uid()`를 본인
  ID와 비교하는 `for all` 정책. `subtasks`는 추가로 부모 task의 owner 일치를 EXISTS
  서브쿼리로 검증.
- **Rationale**: 최소 권한 + 100% RLS 강제 (SC-102). 앱 레이어 신뢰 금지.
- **Alternatives considered**:
  - 앱 레이어 owner 검증만 — 클라이언트 직통 PostgREST에서 우회 가능.

## R-6. 002 호환 빌드 프로파일 분기 (FR-501~503)

- **Decision**: `src/lib/supabase/env.ts`에서 `NEXT_PUBLIC_SUPABASE_URL`과
  `NEXT_PUBLIC_SUPABASE_ANON_KEY`가 모두 비어있지 않은지 한 곳에서 검사하고
  `IS_CLOUD: boolean` 상수를 export. 모든 분기(RouteGuard, ImportDialog,
  repository adapter)는 이 상수에 의존한다.
- **Rationale**: 분기 한 곳 집중 (FR-503). 환경변수 누락 시 002 동작 보장.
- **Alternatives considered**:
  - 별도 `BUILD_PROFILE` env var — Vercel 환경변수와 코드 양쪽을 동기화해야 해서
    휴먼 에러 위험 증가.

## R-7. import 다이얼로그 트랜잭션 (US3)

- **Decision**: 클라이언트가 batch payload를 만들어 Postgres 함수
  `public.import_local_data(payload jsonb)`를 1회 호출. 함수 내부에서 모든 insert를
  실행하고, 함수가 정상 종료해야 commit, 예외 발생 시 자동 rollback.
- **Rationale**: 부분 import 금지 (FR-402 / SC-104). 클라이언트가 여러 번 호출하면
  네트워크 실패 시 부분 성공이 가능.
- **Alternatives considered**:
  - 클라이언트 individual insert + 보상 트랜잭션 — 복잡도 ↑, atomic 보장 불가.

## R-8. Vercel 배포 트리거

- **Decision**: Vercel ↔ GitHub 연동. master push → production, 다른 branch push →
  preview. 환경변수 두 셋(production / preview).
- **Rationale**: 표준 패턴, 별도 CI 스크립트 불필요.
- **Alternatives considered**:
  - GitHub Actions에서 `vercel deploy` 명령 직접 호출 — 추가 시크릿/중복 워크플로우.

## R-9. 통계 화면 — 본 spec 범위 변경 없음

- **Decision**: spec 002 FR-037의 고정 합성값 유지. live 집계는 본 spec 범위 밖.
- **Rationale**: 사용자 명시 범위에 통계 변경 없음. 범위 팽창 방지.
- **Alternatives considered**:
  - cloud 모드에서 live 집계 — 별도 feature spec으로 분리하는 게 맞음.

## R-10. 테스트 환경

- **Decision**:
  - 단위: Supabase 클라이언트 mock (`vi.mock('@supabase/supabase-js')`).
  - 통합: CI에서 `supabase start`로 로컬 Postgres + GoTrue + Realtime 띄우고 두
    클라이언트 인스턴스로 실 검증.
  - RLS: `psql` + `tests/sql/rls.test.sql`로 다른 사용자 데이터 접근이 거부되는지
    단언.
- **Rationale**: 단위는 빠르게, 통합은 진짜 환경에서 RLS·Realtime까지 검증
  (TR-102, TR-103, SC-102).
- **Alternatives considered**:
  - 모든 테스트를 mock — RLS 보장 불가, SC-102 검증 불가.

## R-11. 충돌 해결 — last-write-wins

- **Decision**: UPDATE의 경우 row의 `updated_at` 비교. payload의 `updated_at`이
  로컬 객체보다 newer일 때만 적용. equal/older는 무시.
- **Rationale**: 단순함, US1 시나리오에서 사용자가 같은 항목을 동시에 편집하는
  경우가 드물고, 일관된 종결 상태로 수렴.
- **Alternatives considered**:
  - CRDT — 본 spec 범위 밖, YAGNI.
  - 충돌 UI 표시 — UX 복잡, 강의 범위 밖.

## R-12. Realtime 재연결 시 누락 복구 (FR-205)

- **Decision**: 채널이 `SUBSCRIBED` 상태로 다시 들어올 때 한 번
  `tasks`·`subtasks` 전체를 fetch하고 store와 reconcile.
- **Rationale**: 끊긴 동안의 변경을 한 번에 따라잡음. 사용자가 새로고침할 필요
  없음 (SC-106).
- **Alternatives considered**:
  - Realtime cursor / WAL position 기반 따라잡기 — Supabase의 supabase-js 단계에서
    안정적인 API 아님. YAGNI.
