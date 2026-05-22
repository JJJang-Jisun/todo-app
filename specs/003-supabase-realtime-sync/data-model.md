# Data Model — Supabase + Vercel Realtime Sync (Phase 1)

본 문서는 [spec.md](./spec.md)의 Key Entities를 Postgres 스키마와 클라이언트 모델로
풀어쓴 것이다. 실제 마이그레이션 파일은
[`contracts/data-model.sql`](./contracts/data-model.sql) 및
[`contracts/rls.sql`](./contracts/rls.sql) 청사진을 따른다.

## 1. 엔티티 ↔ 스키마 매핑

### 1.1 `public.profiles`

| 컬럼 | 타입 | 제약 | 비고 |
|---|---|---|---|
| `id` | uuid | PK, references `auth.users(id)` on delete cascade | Supabase 사용자 ID |
| `display_name` | text | nullable | OAuth provider에서 받은 표시 이름 |
| `theme` | text | check (`light`, `dark`) default `light` | 002 ThemePreference cloud 버전 |
| `created_at` | timestamptz | default `now()` | |
| `updated_at` | timestamptz | default `now()`, trigger로 자동 갱신 | |

- **관계**: 1:1 with `auth.users`
- **상태 전이**: 단순 속성 묶음, 별도 상태 없음
- **검증**: `theme` enum 강제

### 1.2 `public.tasks`

| 컬럼 | 타입 | 제약 | 비고 |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `user_id` | uuid | not null, references `auth.users(id)` on delete cascade | RLS 핵심 |
| `title` | text | not null, check `length(trim(title)) > 0` | FR-011 (공백만 거부) |
| `due_date` | date | nullable | 002 모델과 동일 |
| `priority` | text | check (`high`,`normal`,`low`,`none`) default `none` | |
| `category_id` | text | not null | 클라이언트 상수 5종 매핑 (FR-302) |
| `starred` | boolean | default `false` | 즐겨찾기 |
| `done` | boolean | default `false` | 완료 |
| `notes` | text | default `''` | 메모 |
| `client_id` | uuid | nullable | echo 무시용 (R-4 / FR-204) |
| `created_at` | timestamptz | default `now()` | |
| `updated_at` | timestamptz | default `now()`, trigger | last-write-wins 비교 기준 |

- **인덱스**: `(user_id, due_date)`, `(user_id, done)`
- **상태 전이**: `done` false ↔ true (FR-012)

### 1.3 `public.subtasks`

| 컬럼 | 타입 | 제약 | 비고 |
|---|---|---|---|
| `id` | uuid | PK, default `gen_random_uuid()` | |
| `task_id` | uuid | not null, references `public.tasks(id)` on delete cascade | 부모 task |
| `user_id` | uuid | not null, references `auth.users(id)` on delete cascade | RLS denorm |
| `text` | text | not null, check `length(trim(text)) > 0` | FR-030 |
| `done` | boolean | default `false` | |
| `position` | int | not null default `0` | 순서 |
| `created_at` | timestamptz | default `now()` | |

- **인덱스**: `(task_id, position)`
- **RLS**: 자기 user_id + 부모 task의 owner 일치 (R-5)

## 2. 클라이언트 모델

- 002에서 정의된 TypeScript `Task` / `Subtask` / `Category` 타입을 그대로 사용한다.
  cloud 모드에서 추가되는 컬럼 `user_id` · `created_at` · `updated_at` ·
  `client_id`는 UI에 노출하지 않고 store 레이어에서만 다룬다.
- **Category는 cloud DB에 저장하지 않는다** (FR-302). 디자인 번들의 고정 5종(디자인
  / 개발 / 회의 / 기획 / 개인)을 클라이언트 상수로 유지.
- **`client_id`**: 브라우저 세션이 시작될 때 한 번 생성하고 그 세션의 모든 INSERT /
  UPDATE에 포함시킨다. 페이지 새로고침 시 새 client_id 발급 OK (오래된 echo는 자연
  무시).

## 3. 관계 다이어그램 (텍스트)

```
auth.users (Supabase 내장)
   │ 1
   ├──────── 1 ─── profiles
   │
   │ 1
   └──────── * ─── tasks
                   │ 1
                   └─── * ─── subtasks
                              └─── user_id ─── auth.users  (denormalized for RLS)
```

## 4. 동기화 시맨틱

| 이벤트 | 클라이언트 동작 |
|---|---|
| INSERT (echo가 아님) | store에 추가, UI 갱신 |
| INSERT (echo: 내 client_id) | 무시 (낙관적 UI에서 이미 추가됨) |
| UPDATE (echo가 아님, newer `updated_at`) | store 객체 갱신, UI 갱신 |
| UPDATE (echo이거나 older `updated_at`) | 무시 |
| DELETE (echo가 아님) | store에서 제거, 상세 패널 열려있었으면 빈 상태 (Edge Case 4) |
| DELETE (echo: 내 client_id) | 무시 |
| 채널 `SUBSCRIBED` 상태 진입 | 전체 fetch + reconcile (R-12) |

## 5. 빌드 프로파일별 행동 (FR-501~503)

| 환경변수 상태 | `IS_CLOUD` | 사용 store | UI 동작 |
|---|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL`·`_ANON_KEY` 모두 있음 | `true` | cloud (Supabase + Realtime) | 로그인 필수, 다중 기기 동기화 |
| 둘 중 하나라도 비어있음 | `false` | local (002 localStorage) | 로그인 화면이지만 폼은 표현용, 메인은 sample data + localStorage |

## 6. import 페이로드 형식 (US3 / R-7)

`public.import_local_data(payload jsonb)` 호출 시 페이로드:

```json
{
  "tasks": [
    {
      "id": "uuid",
      "title": "...",
      "due_date": "2026-05-16",
      "priority": "high",
      "category_id": "design",
      "starred": false,
      "done": false,
      "notes": "...",
      "client_id": "uuid"
    }
  ],
  "subtasks": [
    {
      "id": "uuid",
      "task_id": "uuid",
      "text": "...",
      "done": false,
      "position": 0
    }
  ]
}
```

- 함수는 호출자의 `auth.uid()`를 모든 행의 `user_id`로 강제한다 — 클라이언트가
  `user_id`를 보내지 않더라도 보안에 영향 없음.
- 함수가 정상 종료 = 전체 commit, 예외 = 전체 rollback (FR-402).
