# Quickstart — Supabase + Vercel Realtime Sync (003)

## 사전 준비

1. **Supabase 프로젝트** 1개 (free tier). 강사/운영자가 미리 생성한다.
2. **Vercel** 계정 + 이 repo 연결.
3. 로컬 dev에서 [Supabase CLI](https://supabase.com/docs/guides/cli) ≥ 1.x 설치
   (`brew install supabase/tap/supabase`).
4. master에 002까지의 코드가 있는 상태.

## 환경변수

`.env.local` (Vercel 환경변수도 동일 키):

```env
NEXT_PUBLIC_SUPABASE_URL=https://<project-ref>.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=<public anon key>
```

> **금지**: `SUPABASE_SERVICE_ROLE_KEY`는 `.env.local`이나 클라이언트 코드에 절대
> 두지 않는다 (FR-603). 마이그레이션·관리 작업은 Supabase CLI 또는 대시보드에서
> 직접 한다.

빌드 프로파일 분기 (FR-501~503):

| 환경변수 상태 | 동작 |
|---|---|
| 둘 다 있음 | cloud 모드 — 로그인 필수, 다중 기기 동기화, Vercel 배포 권장 |
| 하나라도 비어있음 | 002 호환 폴백 — 로그인 화면은 표시되지만 폼은 표현용, 메인은 sample data + localStorage |

## 로컬 dev (cloud 모드)

```bash
npm install
supabase start                # 로컬 Postgres + GoTrue + Realtime 띄우기
supabase db reset             # supabase/migrations/* 적용 + seed
npm run dev                   # http://localhost:3000
```

로컬 Supabase의 URL/anon key는 `supabase status` 출력에 있음. 이 값을 `.env.local`에
복사하면 로컬 cloud 모드로 dev 가능.

## 로컬 dev (002 호환 모드)

```bash
unset NEXT_PUBLIC_SUPABASE_URL NEXT_PUBLIC_SUPABASE_ANON_KEY
npm run dev
```

또는 `.env.local`을 삭제 / 키를 빈 문자열로. → 002와 동일하게 동작 (SC-103).

## 테스트

```bash
npm test                          # 단위 (mock supabase)
npm run test:integration          # supabase 로컬 스택 위에서 sync·auth 통합
psql -h localhost -p 54322 -U postgres -d postgres \
     -f tests/sql/rls.test.sql    # RLS 정책 단독 검증
```

`supabase start`가 띄운 Postgres의 기본 포트는 54322이며, `supabase status`로
확인.

## 배포

1. Vercel 대시보드에서 이 repo를 import.
2. **Project Settings → Environment Variables**:
   - `NEXT_PUBLIC_SUPABASE_URL` (production, preview)
   - `NEXT_PUBLIC_SUPABASE_ANON_KEY` (production, preview)
3. master push → production URL 자동 배포 (5분 이내, SC-105).
4. 다른 branch push → preview URL.

PR/리뷰 시 preview URL에서 동기화·로그인 흐름을 직접 검증할 것.

## 수동 검증 시나리오 (smoke test)

1. Chrome 일반창 + Safari 또는 Chrome 시크릿창에서 같은 계정으로 로그인.
2. Chrome에서 할 일 추가 → Safari에 새로고침 없이 3초 내 표시 → **SC-101** OK.
3. Safari에서 그 할 일의 체크박스 토글 → Chrome에서 즉시 완료 표시 → **US1
   Scenario 3** OK.
4. Chrome에서 로그아웃 → 메인/캘린더/통계 접근 시 로그인으로 리다이렉트 → **US2
   Scenario 1** OK.
5. Safari의 DevTools 콘솔에서 `supabase.from('tasks').select('*')`를 다른 user_id
   필터로 호출 → 빈 결과 → **SC-102** OK (RLS 강제).
6. Vercel 환경변수에서 `NEXT_PUBLIC_SUPABASE_URL`을 임시 제거하고 preview 배포 →
   로그인 없이 진입 가능, localStorage 모드 → **SC-103** OK.
7. master에 작은 commit/push → 5분 이내 production URL 갱신 → **SC-105** OK.

## 트러블슈팅

- **OAuth 콜백이 localhost로 안 옴**: Supabase 대시보드 Auth → URL Configuration에
  `http://localhost:3000/auth/callback` 등록.
- **Realtime 이벤트가 안 옴**: `realtime.publication`에 `public.tasks`·
  `public.subtasks`가 포함되었는지 `supabase db diff`로 확인.
- **RLS 거부 오류**: `supabase logs db`로 정책 거부 로그 확인.
- **import RPC 실패**: `tests/sql/rls.test.sql`에서 동일 페이로드로 함수 호출해서
  재현, `raise notice`로 디버그.

## 관련 산출물

- 데이터 모델: [data-model.md](./data-model.md)
- SQL 청사진: [contracts/data-model.sql](./contracts/data-model.sql) · [contracts/rls.sql](./contracts/rls.sql)
- Realtime 채널 계약: [contracts/realtime-channels.md](./contracts/realtime-channels.md)
- 의사결정 기록: [research.md](./research.md)
- spec: [spec.md](./spec.md) · plan: [plan.md](./plan.md)
