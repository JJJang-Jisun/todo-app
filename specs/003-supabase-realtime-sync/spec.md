# Feature Specification: Supabase 기반 멀티 디바이스 실시간 동기화 + Vercel 배포

**Feature Branch**: `lectures` (강의 회차로 점진 도입)
**Created**: 2026-05-22
**Status**: Draft
**Input**: User description: "supabase, vercel로 할거니까 잘부탁해"

## Notes (이 spec의 위치)

본 spec은 [`specs/002-todo-app-full`](../002-todo-app-full/spec.md)이 정의한
localStorage 단일 사용자 앱 위에, **Supabase + Vercel**을 도입하는 별도 feature다.
헌법 v1.2.0의 "Per-Feature Extensions" 조항에 따라 backend 도입이 허용된 첫 spec이며,
도입 범위는 사용자가 명시한 **실시간 동기화**가 핵심 가치다.

핵심 의도:
- **한 사용자가 여러 기기**(노트북·휴대폰·태블릿)에서 같은 할 일 목록을 보고, 한 쪽에서의
  변경이 즉시 다른 쪽에 반영된다. 다중 사용자 협업(공유 목록)은 범위 밖.
- 002의 localStorage 구현은 **그대로 보존**된다. Supabase 환경변수가 없으면 앱은 002와
  동일하게 동작한다 (로컬 단일 사용자 모드).
- 배포는 Vercel로 단일화한다.

## Clarifications

### Session 2026-05-22

- Q: Supabase 도입 범위는? (multiSelect 가능 — auth / DB / realtime / 배포만)
  → A: **Realtime 동기화가 핵심 가치**. Realtime은 단독 사용이 불가능하므로 그것을
  성립시키는 **Auth + Postgres(RLS) + Realtime**을 인프라로 함께 도입한다. 인증
  공급자는 Google·GitHub OAuth + email/password 3종.
- Q: 단일 사용자 다중 기기 vs 다중 사용자 협업? → A: **단일 사용자 다중 기기**만.
  공유 할 일 목록·게스트 초대·역할 권한은 범위 밖.
- Q: 002의 localStorage 구현은 어떻게 되나? → A: 보존. Supabase 환경변수가 없으면
  로컬 단일 사용자 모드로 폴백. 헌법 v1.2.0의 opt-in 빌드 프로파일 원칙을 따른다.
- Q: 기존 localStorage 데이터를 첫 로그인 시 어떻게? → A: **첫 로그인 시 일회성
  import 옵션**을 제공한다. 사용자가 명시적으로 "로컬 데이터 가져오기"를 선택해야 한다.
  자동 import는 하지 않는다 (다른 기기와의 충돌 방지).
- Q: 통계 화면(FR-037)의 고정 합성값은 유지? → A: 본 spec 범위에서는 **여전히 고정
  합성값**. live 집계로 전환은 별도 후속 feature.
- Q: 오프라인 지원은? → A: 본 spec **범위 밖**. 온라인 상태에서만 동기화 보장. 향후
  feature에서 다룬다.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - 같은 계정으로 두 기기에서 동시에 작업한다 (Priority: P1)

사용자가 노트북에서 로그인해 할 일을 만들고, 별도 휴대폰에서 같은 계정으로 로그인하면
같은 할 일이 보이고, 한 쪽에서의 변경(추가·완료·수정·삭제·서브태스크)이 다른 쪽에
**3초 이내**에 자동 반영된다.

**Why this priority**: 이 동기화가 동작하지 않으면 본 spec 도입의 핵심 가치가 0이다.

**Independent Test**: 두 개의 다른 브라우저 세션(또는 시크릿창)에서 같은 계정으로
로그인 → 한 쪽에서 할 일 추가/완료/삭제 → 다른 쪽에서 새로고침 없이 3초 이내 반영
확인.

**Acceptance Scenarios**:

1. **Given** 사용자가 디바이스 A에서 로그인되어 있을 때, **When** 디바이스 B에서 같은
   계정으로 로그인하면, **Then** 디바이스 A의 할 일 목록이 디바이스 B에도 동일하게
   표시된다.
2. **Given** 두 디바이스가 같은 계정으로 동시 접속 중일 때, **When** 디바이스 A에서
   할 일을 추가하면, **Then** 디바이스 B에 새로고침 없이 3초 이내에 새 할 일이
   나타난다.
3. **Given** 두 디바이스가 동시 접속 중일 때, **When** A에서 할 일을 완료 체크하면,
   **Then** B의 같은 할 일도 완료 상태로 갱신되고, "오늘" 뷰에서 사라지고 "완료"
   뷰에 나타난다.
4. **Given** 두 디바이스가 동시 접속 중일 때, **When** A에서 서브태스크를 추가하면,
   **Then** B의 상세 패널에도 새 서브태스크가 나타나고 진행률이 갱신된다.
5. **Given** 두 디바이스가 동시 접속 중일 때, **When** A에서 할 일을 삭제하면,
   **Then** B에서 그 할 일이 사라진다. B의 상세 패널에 그 할 일이 열려 있었다면
   빈 상태로 돌아간다.

---

### User Story 2 - 실제 인증으로 로그인한다 (Priority: P1)

사용자는 로그인 화면에서 **Google / GitHub OAuth 또는 email/password**로 실제로
인증한다 (002의 표현용 더미 로그인을 대체). 인증 없이는 메인·캘린더·통계에 접근할
수 없다.

**Why this priority**: 다중 디바이스 동기화는 "누구의 데이터인지" 식별이 전제다.
US1과 묶여서 P1.

**Independent Test**: 로그인 없이 `/main` 접근 시 로그인 화면으로 리다이렉트되는지,
OAuth 또는 email/password로 로그인하면 메인으로 진입하는지, 로그아웃 후 다시 로그인
시 데이터가 보이는지 확인.

**Acceptance Scenarios**:

1. **Given** 사용자가 로그아웃 상태일 때, **When** `/main`·`/calendar`·`/stats`에
   접근하면, **Then** 로그인 화면으로 리다이렉트된다.
2. **Given** 로그인 화면에서, **When** Google 또는 GitHub 버튼을 누르면, **Then**
   해당 OAuth 공급자의 인증 플로우로 이동하고, 성공 후 메인 화면("오늘" 뷰)으로
   복귀한다.
3. **Given** 로그인 화면에서, **When** email/password를 입력하고 로그인 버튼을 누르면,
   **Then** 자격 증명이 맞으면 메인으로 이동하고, 틀리면 명확한 오류 메시지가 표시된다.
4. **Given** 로그인된 사용자가 있을 때, **When** SideNav 또는 사용자 메뉴에서 로그아웃을
   선택하면, **Then** 세션이 종료되고 로그인 화면으로 돌아간다.
5. **Given** 한 번 로그인한 사용자가 브라우저를 닫았다가 다시 열 때, **When**
   "로그인 상태 유지" 체크 시, **Then** 세션이 살아 있어 자동으로 메인으로 진입한다.

---

### User Story 3 - 기존 localStorage 할 일을 첫 로그인 시 가져온다 (Priority: P2)

수강생/사용자가 002 단계에서 만든 로컬 할 일을 잃지 않고, **첫 로그인 시 명시적으로**
계정에 import할 수 있다.

**Why this priority**: 강의 진행 흐름상 002 → 003 단계에서 데이터가 사라지면 학습
경험이 깨진다. 다만 자동 import는 다른 기기와 충돌하므로 명시적 선택으로 둔다.

**Independent Test**: 002 모드에서 할 일 N개를 만든 뒤 003 로그인 → import 다이얼로그
표시 → "가져오기" 선택 시 N개가 서버에 저장되고 다른 기기에서도 보이는지 확인.

**Acceptance Scenarios**:

1. **Given** localStorage에 사용자 데이터가 있고 사용자가 처음 로그인했을 때, **When**
   메인에 진입하면, **Then** "로컬 데이터 N개를 이 계정으로 가져오시겠습니까?" 다이얼로그가
   1회 표시된다.
2. **Given** 다이얼로그에서 "가져오기"를 선택하면, **Then** 로컬 데이터가 서버에
   업로드되고, localStorage의 import 플래그가 갱신되어 다시 묻지 않는다.
3. **Given** 다이얼로그에서 "건너뛰기"를 선택하면, **Then** 로컬 데이터는 변경되지
   않고, 서버에는 빈 상태(또는 기존 서버 데이터)가 사용되며, 플래그가 갱신되어 다시
   묻지 않는다.
4. **Given** localStorage에 데이터가 없거나 import 플래그가 이미 갱신되어 있으면,
   **Then** 다이얼로그는 표시되지 않는다.

---

### User Story 4 - Vercel에 배포되어 누구나 URL로 접근한다 (Priority: P2)

앱은 Vercel에 배포되어 **공개 URL**(`https://<project>.vercel.app` 또는 커스텀 도메인)로
접근 가능하며, master 브랜치의 변경이 자동 빌드·배포된다.

**Why this priority**: 강의 실습용 repo의 결과물이 누구나 볼 수 있는 URL로 존재하는 것이
교육 가치를 크게 높이지만, 동기화·인증 자체보다는 우선순위 낮다.

**Independent Test**: master에 commit/push → Vercel 배포 자동 트리거 → 공개 URL에서
앱이 동작하는지(로그인·동기화 포함) 확인.

**Acceptance Scenarios**:

1. **Given** master에 새 commit이 push되었을 때, **When** Vercel CI를 확인하면,
   **Then** 자동 빌드가 트리거되고 성공 시 production URL이 갱신된다.
2. **Given** 빌드된 production URL에 접근했을 때, **When** 사용자가 로그인하면,
   **Then** US1·US2의 모든 인수 시나리오가 정상 동작한다.
3. **Given** Supabase 환경변수가 누락된 미리보기 배포에서, **When** 사용자가 진입하면,
   **Then** 앱은 002 호환 로컬 단일 사용자 모드로 폴백하고 로그인을 요구하지 않는다.

---

### Edge Cases

- **동시 편집 충돌**: 두 디바이스가 같은 할 일을 거의 동시에 수정하면, **마지막 쓰기가
  이긴다**(last-write-wins). UI는 충돌을 별도 표시하지 않는다.
- **네트워크 단절 중 변경**: Realtime이 끊긴 동안 사용자가 변경하면, 변경은 로컬에
  버퍼링되지 않고 **에러 토스트**로 표시되며 사용자가 재시도해야 한다 (오프라인 큐는 범위 밖).
- **로그인 만료**: 세션이 만료되면 다음 변경 시도 시 로그인 화면으로 리다이렉트되고,
  로그인 후 원래 화면으로 복귀한다.
- **다른 계정으로 재로그인**: 한 디바이스에서 로그아웃 후 다른 계정으로 로그인하면
  화면이 새 계정의 데이터로 교체된다 (이전 계정 데이터는 캐시되지 않는다).
- **localStorage import 중 실패**: 일부 항목 업로드가 실패하면 전체를 롤백하고
  다이얼로그를 다시 표시한다 (부분 import 금지).
- **RLS 우회 시도**: 다른 사용자의 데이터를 읽으려는 클라이언트 요청은 Postgres RLS
  레벨에서 거부된다 (앱 코드의 신뢰에 의존하지 않는다).

## Requirements *(mandatory)*

### Functional Requirements

#### 인증 (US2)

- **FR-101**: 시스템은 Supabase Auth로 Google / GitHub OAuth 및 email/password
  로그인을 제공해야 한다.
- **FR-102**: 비로그인 사용자가 `/main`·`/calendar`·`/stats`에 접근하면 로그인
  화면으로 리다이렉트되어야 한다.
- **FR-103**: 로그인 성공 시 사용자는 마지막으로 시도한 보호된 경로(없으면 "오늘"
  뷰)로 이동해야 한다.
- **FR-104**: 시스템은 로그아웃 액션을 제공하고, 실행 시 클라이언트 세션과 Realtime
  구독을 정리해야 한다.
- **FR-105**: "로그인 상태 유지" 체크 시 Supabase 세션이 리프레시 토큰으로 자동 갱신
  되어야 한다.

#### 동기화 (US1)

- **FR-201**: 시스템은 인증된 사용자의 tasks·subtasks 테이블에 대해 Supabase Realtime
  구독을 활성화해야 한다.
- **FR-202**: 한 디바이스에서의 추가/수정/완료/삭제는 같은 사용자의 다른 디바이스에
  **3초 이내**에 반영되어야 한다.
- **FR-203**: 시스템은 Postgres Row-Level Security로 `user_id = auth.uid()` 행만
  사용자가 SELECT/INSERT/UPDATE/DELETE할 수 있게 강제해야 한다.
- **FR-204**: 클라이언트는 자기가 발생시킨 변경 이벤트를 받아 UI를 두 번 갱신하지 않는
  멱등(idempotent) 처리 또는 echo 무시 처리를 해야 한다.
- **FR-205**: Realtime 연결이 끊겼다가 복구되면 자동 재구독하고, 끊긴 동안 누락된
  변경을 한 번의 전체 동기화로 복구해야 한다.

#### 데이터 모델 / 영속화

- **FR-301**: 시스템은 Supabase Postgres에 다음 테이블을 갖는다 (정확한 컬럼은
  data-model.md에서 확정): `profiles`, `tasks`, `subtasks`. 각 행은 `user_id`를
  가진다.
- **FR-302**: 카테고리는 디자인 번들의 고정 5종을 클라이언트 상수로 유지한다. (002와
  동일) 사용자별 카테고리 정의는 본 spec 범위 밖.
- **FR-303**: 시스템은 OAuth 로그인 시 `profiles` 행을 멱등하게 생성·갱신해야 한다.

#### 로컬 → 클라우드 import (US3)

- **FR-401**: 시스템은 사용자의 첫 로그인 시 localStorage에 데이터가 있고 import
  플래그가 없을 때, 명시적 가져오기 다이얼로그를 1회 표시해야 한다.
- **FR-402**: 가져오기를 선택하면 로컬 데이터를 단일 트랜잭션으로 서버에 업로드하고,
  실패 시 전체 롤백해야 한다. 성공 시 localStorage의 import 플래그를 갱신한다.
- **FR-403**: 건너뛰기를 선택하면 import 플래그만 갱신하고 데이터는 그대로 둔다.

#### 빌드 프로파일 / 폴백 (헌법 v1.2.0)

- **FR-501**: Supabase 환경변수(`NEXT_PUBLIC_SUPABASE_URL`,
  `NEXT_PUBLIC_SUPABASE_ANON_KEY`)가 없으면 앱은 002와 동일한 localStorage 단일
  사용자 모드로 동작해야 한다 (로그인 요구 없음).
- **FR-502**: 환경변수가 있으면 인증·동기화·RLS가 전부 활성화된다.
- **FR-503**: 빌드 프로파일 분기는 런타임 환경변수 검사 한 곳에 모이며, 각 화면 코드가
  분기를 가지지 않아야 한다.

#### 배포 (US4)

- **FR-601**: 시스템은 Vercel에 자동 배포되어야 하며, master push가 production 배포를
  트리거해야 한다.
- **FR-602**: PR/feature branch push는 preview 배포를 트리거해야 한다.
- **FR-603**: Supabase 환경변수는 Vercel 환경변수로 관리되며, 클라이언트 안전한 키
  (anon key)만 `NEXT_PUBLIC_` prefix로 노출된다. service role key는 절대 클라이언트
  번들에 포함되지 않는다.

### Testing Requirements *(헌법 원칙 I — 비협상)*

- **TR-101**: Supabase 클라이언트 래퍼와 Realtime 구독 로직은 mock된 Supabase 클라이언트
  대상 단위 테스트가 구현 전에 작성되어야 한다.
- **TR-102**: 다중 디바이스 동기화 시나리오는 두 개의 클라이언트 인스턴스를 띄운
  통합 테스트로 검증되어야 한다 (실제 Supabase 프로젝트 또는 supabase local에 대해).
- **TR-103**: RLS 정책은 다른 사용자의 데이터를 읽으려는 시도가 거부되는 SQL/통합
  테스트로 검증되어야 한다.
- **TR-104**: 환경변수 누락 시 002 호환 폴백 동작에 대한 테스트가 작성되어야 한다.

### Key Entities

- **AuthUser**: Supabase `auth.users`의 행. id (uuid), email, provider, created_at.
- **Profile**: 앱 레벨 사용자 프로필. user_id (auth.uid 참조), display_name, theme
  preference.
- **Task**: 할 일 (Cloud 버전). 002의 Task와 동일 필드 + `user_id`, `created_at`,
  `updated_at`.
- **Subtask**: 서브태스크 (Cloud 버전). 002와 동일 + `task_id`, `user_id`.
- **Category**: 클라이언트 상수 (DB 저장 안 함, 002와 동일 5종).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-101**: 두 디바이스 간 변경 반영이 95th percentile에서 **3초 이내**에 일어난다.
- **SC-102**: 모든 RLS 침해 시도(다른 사용자 데이터 SELECT/UPDATE/DELETE)는 100%
  Postgres 레벨에서 차단된다.
- **SC-103**: Supabase 환경변수 없이 빌드된 production 결과물은 002의 모든 인수
  시나리오를 100% 통과한다 (localStorage 모드 완전 호환).
- **SC-104**: 첫 로그인 시 import 다이얼로그를 통한 로컬 데이터 이전이 N개 항목에 대해
  성공률 100% 또는 전체 롤백이다 (부분 성공 없음).
- **SC-105**: master에 commit/push되면 5분 이내 Vercel production URL이 갱신된다.
- **SC-106**: Realtime 구독이 끊어졌다가 복구될 때 누락 변경이 1회의 자동 동기화로
  복구되며, 사용자가 새로고침할 필요가 없다.
- **SC-107**: Supabase 클라이언트 래퍼와 동기화 로직 테스트가 모두 구현 전 실패한 이력을
  가지고 통과한다 (TDD 준수).

## Assumptions

- 단일 사용자가 여러 기기에서 같은 계정으로 접속하는 시나리오만 지원한다. 두 사용자가
  같은 할 일 목록을 공유·협업하는 시나리오는 범위 밖이다.
- Supabase free tier로 시작한다. 사용량이 free tier 한계를 초과하면 별도 후속 결정.
- Realtime은 "온라인 상태"를 가정한다. 오프라인 큐·CRDT·이력 충돌 해결은 범위 밖이고,
  마지막 쓰기가 이긴다 (last-write-wins).
- 카테고리는 002와 동일하게 클라이언트 상수 5종을 유지한다. 사용자별 카테고리 정의는
  후속 feature.
- 통계 화면(FR-037)은 002의 고정 합성값을 유지한다. live 집계 전환은 후속 feature.
- Vercel 무료 플랜의 한계(빌드 시간·서버리스 함수 호출 수)는 본 spec의 트래픽 가정으로
  충분하다. 한계 초과 시 별도 결정.
- Supabase 프로젝트(URL·anon key) 생성·관리는 인간 운영자(강사)가 한다. 본 spec은
  키가 주어졌다는 가정으로 시작한다.
- `lectures` 브랜치에서 forward-only로 진행한다. 본 spec의 구현 task는 `lecture-N`
  태그를 깨지 않는 방식으로 누적 commit으로 들어간다 (헌법 VI).
- 002의 localStorage 코드는 그대로 보존되며 본 spec은 그 위에 옵트인 레이어를 추가한다
  (헌법 v1.2.0의 Per-Feature Extensions 원칙).
