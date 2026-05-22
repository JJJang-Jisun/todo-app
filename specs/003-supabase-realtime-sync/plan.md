# Implementation Plan: Supabase + Vercel 멀티 디바이스 실시간 동기화

**Branch**: `lectures` (강의 회차로 점진 도입; `lecture-N` 태그로 마일스톤)
**Date**: 2026-05-22
**Spec**: [spec.md](./spec.md)
**Input**: Feature specification from `specs/003-supabase-realtime-sync/spec.md`

## Summary

기존 002 todo-app의 localStorage 모델 위에 **Supabase + Vercel** 인프라를 옵트인
형태로 도입한다. 핵심 목표는 한 사용자가 여러 기기에서 같은 계정으로 접속할 때
변경이 **3초 내 동기화**되는 것 (US1 / SC-101). 구현은 Supabase Auth (Google /
GitHub OAuth + email/password), Postgres + RLS, Realtime 구독, Vercel 자동 배포로
구성된다. `NEXT_PUBLIC_SUPABASE_URL` 환경변수가 없는 빌드 프로파일에서는 002
모드로 폴백한다 (FR-501~503).

## Technical Context

**Language/Version**: TypeScript 5.x (strict, no implicit `any`) — 002와 동일.
**Primary Dependencies**:
- Next.js 15 App Router (기존)
- React 18 (기존)
- `@supabase/supabase-js` v2 (신규)
- `@supabase/ssr` (신규 — App Router용 쿠키 기반 세션 헬퍼)

**Storage**:
- Supabase Postgres (`profiles`, `tasks`, `subtasks`) — cloud 모드에서 primary
- `localStorage` — 002 호환 빌드 + cloud 모드의 import 소스

**Testing**:
- Vitest + React Testing Library (기존)
- Supabase 클라이언트 mock (단위)
- `supabase start` 로컬 스택 위에서 통합 테스트 (sync · RLS · auth)
- SQL 단언 (`tests/sql/rls.test.sql`)

**Target Platform**: Vercel (production / preview), 모던 브라우저 최신 버전.
**Project Type**: Web application (Next.js fullstack — Server Component +
Client Component + Route Handler 혼합).
**Performance Goals**:
- 다중 디바이스 동기화 p95 < 3초 (SC-101)
- 초기 페이지 로드 LCP < 2.5초 (Vercel CDN)

**Constraints**:
- 002 localStorage 빌드 프로파일 100% 호환 유지 (FR-501~503 / SC-103)
- service role key는 클라이언트 번들에 절대 포함 금지 (FR-603)
- RLS 100% 강제 (SC-102) — 앱 레이어 신뢰 금지

**Scale/Scope**:
- 강의 실습용 — 동시 사용자 < 100, 사용자당 task < 1,000.
- Supabase free tier 한계 내.

## Constitution Check

*GATE: Phase 0 research 시작 전 통과해야 함. Phase 1 설계 후 재확인.*

| 원칙 (v1.2.0) | 평가 | 비고 |
|---|---|---|
| I. Test-First (NON-NEGOTIABLE) | ✅ PASS | TR-101~104로 비협상 원칙 유지. Supabase 클라이언트 mock, RLS SQL 테스트, 두 클라이언트 통합 테스트를 모두 사전 작성. |
| II. Design Fidelity | ✅ PASS | 디자인 토큰·시각 변경 없음. 로그인 화면이 실제 인증으로 바뀌지만 시각은 002와 동일. import 다이얼로그만 신규 UI. |
| III. Simplicity & YAGNI (v1.2.0) | ✅ PASS — *per-feature extension* | 헌법 v1.2.0이 명시한 Supabase + Vercel escape hatch 사용. 정당화는 Complexity Tracking 표 참조. |
| IV. Component Modularity | ✅ PASS | Supabase 통합은 `src/lib/supabase/`로 격리. 화면 코드는 추상화된 store 어댑터로 cloud/local 분기를 알지 못함. |
| V. Accessibility | ✅ PASS | 신규 UI(import 다이얼로그, OAuth 콜백)도 시맨틱·키보드 조작·focus-visible 준수. |
| VI. Lecture-Branch Hygiene (NON-NEGOTIABLE) | ✅ PASS | `lectures` 브랜치에서 forward-only로 누적 commit. master의 002 baseline·`lecture-N` 태그 불변. |

**결정**: 모든 게이트 통과. Phase 0로 진행.

## Project Structure

### Documentation (this feature)

```text
specs/003-supabase-realtime-sync/
├── spec.md
├── plan.md                       # 이 파일
├── research.md                   # Phase 0 산출물
├── data-model.md                 # Phase 1 산출물
├── quickstart.md                 # Phase 1 산출물
├── contracts/
│   ├── data-model.sql            # 테이블 정의 (DDL 청사진)
│   ├── rls.sql                   # RLS 정책 + import RPC
│   └── realtime-channels.md      # Realtime 채널 계약
├── checklists/
│   └── requirements.md
└── tasks.md                      # /speckit-tasks 산출물 (이 명령 범위 밖)
```

### Source Code (repository root)

```text
src/
├── app/
│   ├── layout.tsx                # 기존 + AuthProvider (cloud 모드일 때)
│   ├── page.tsx                  # 로그인 화면 (실제 인증 wiring 추가)
│   ├── (auth)/
│   │   ├── callback/route.ts     # 신규: OAuth 콜백 핸들러
│   │   └── signout/route.ts      # 신규: 로그아웃 액션
│   ├── main/                     # 기존, RouteGuard로 보호
│   ├── calendar/                 # 기존, RouteGuard로 보호
│   └── stats/                    # 기존, RouteGuard로 보호
├── components/
│   ├── login/                    # 기존 UI에 Supabase OAuth 버튼 연결
│   ├── shared/
│   │   ├── ImportDialog.tsx      # 신규 — US3
│   │   └── RouteGuard.tsx        # 신규 — 미로그인 리다이렉트
│   └── (calendar/main/stats 기존)
├── lib/
│   ├── supabase/                 # 신규 모듈
│   │   ├── client.ts             # 브라우저 클라이언트
│   │   ├── server.ts             # Server Component / Route Handler용
│   │   ├── env.ts                # 환경변수 검증 + IS_CLOUD 상수 (FR-503)
│   │   ├── realtime.ts           # Realtime 구독 헬퍼
│   │   └── repository.ts         # task/subtask CRUD 추상화
│   ├── store/                    # 기존 task-store에 cloud/local 어댑터 분기
│   └── (date helpers 등 기존)
└── styles/                       # 변경 없음

tests/
├── unit/
│   ├── lib/supabase/*.test.ts    # 신규
│   └── (기존)
├── integration/
│   ├── sync.test.ts              # 신규 — 두 클라이언트 인스턴스
│   └── auth-flow.test.ts         # 신규
└── sql/
    └── rls.test.sql              # 신규

supabase/                         # 신규 — supabase CLI 표준 구조
├── config.toml
├── migrations/
│   ├── 0001_init_schema.sql      # contracts/data-model.sql과 같은 내용
│   └── 0002_rls_policies.sql     # contracts/rls.sql과 같은 내용
└── seed.sql                      # dev용 (선택)
```

**Structure Decision**: Next.js App Router 단일 프로젝트를 유지하고, `src/lib/supabase/`를 신규 모듈로 격리한다. 기존 `src/lib/store/`는 cloud/local 어댑터 분기를 갖도록 확장하되, 컴포넌트는 분기 자체를 모르도록 한다. Supabase CLI 표준 디렉토리(`supabase/migrations/`)는 repo 루트에 둔다. `contracts/`의 SQL은 마이그레이션의 청사진(spec 산출물)이고, 실제 적용 파일은 `supabase/migrations/`에 둔다.

## Complexity Tracking

> 헌법 v1.2.0 Principle III "Per-Feature Extensions" 조항에 따른 backend 도입 정당화.

| Violation / 도입 | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Supabase Postgres + Realtime 도입 | US1(다중 기기 3초 내 동기화)은 client-only로 달성 불가. P2P/IndexedDB-only는 NAT·신뢰 문제. | localStorage + URL 공유 / IndexedDB-only는 다중 기기 시나리오 자체를 만족 못함 |
| Supabase Auth (Google/GitHub/email) | 다중 기기에서 "누구의 데이터인지" 식별이 RLS의 전제. anon 모드는 RLS와 양립 불가. | 자체 토큰 발급 + 세션 갱신 구현은 OAuth 흐름·refresh token 안전성 비용이 Supabase Auth보다 큼 |
| Vercel 배포 | 강의 실습 결과물을 공개 URL로 제공하는 가치 (US4). Next.js 15와 가장 통합된 호스팅. | self-host는 강의 범위 밖 운영 부담. GitHub Pages는 Server Component·Route Handler 미지원. |
| 002 localStorage 코드 보존 | 헌법 v1.2.0 FR-501~503의 opt-in 빌드 프로파일 요구 + 강의 baseline 보존 (Principle VI). | 코드 통일을 위해 localStorage 제거는 헌법 위반 + 수강생 baseline 파괴 |

---

## Post-Design Constitution Re-Check (Phase 1 이후)

*Phase 1 산출물(`research.md` · `data-model.md` · `contracts/` · `quickstart.md` · agent context update) 작성 후 재평가:*

| 원칙 | 재평가 |
|---|---|
| I. Test-First | ✅ `data-model.sql` · `rls.sql` · `realtime-channels.md` 각각에 대응하는 테스트 파일 경로가 Structure에 명시됨 (`tests/sql/rls.test.sql`, `tests/integration/sync.test.ts`, `tests/integration/auth-flow.test.ts`). 모두 사전 작성 대상. |
| II. Design Fidelity | ✅ 신규 UI(`ImportDialog`)는 디자인 토큰만 사용. 기존 화면 시각 변경 0. |
| III. Simplicity & YAGNI | ✅ 도입된 모든 외부 서비스가 spec 003의 FR에 직접 대응 — Auth (US2), DB+RLS (US1·data privacy), Realtime (US1), Vercel (US4). 추가 abstraction 없음. |
| IV. Component Modularity | ✅ `lib/supabase/{client,server,env,realtime,repository}.ts` + `lib/store/` 어댑터로 격리. 컴포넌트는 분기 모름. |
| V. Accessibility | ✅ 신규 UI는 시맨틱 / 키보드 / focus 요구를 그대로 적용. |
| VI. Lecture-Branch Hygiene | ✅ `supabase/migrations/`는 새 파일이므로 `lecture-N` 태그를 깨지 않음. master 이력 보존. |

**Phase 2(`/speckit-tasks`) 진입 가능.**
