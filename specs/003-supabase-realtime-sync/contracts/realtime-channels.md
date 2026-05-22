# Realtime Channels Contract — 003

## 채널 정의

| 채널 이름 | 테이블 | 필터 | 이벤트 | 페이로드 |
|---|---|---|---|---|
| `tasks-user:<uid>`    | `public.tasks`    | `user_id=eq.<uid>` | `INSERT`, `UPDATE`, `DELETE` | postgres_changes row diff |
| `subtasks-user:<uid>` | `public.subtasks` | `user_id=eq.<uid>` | `INSERT`, `UPDATE`, `DELETE` | postgres_changes row diff |

## 구독 생명주기

```
[로그인 직후]
  └─ subscribe(tasks-user:<uid>)
  └─ subscribe(subtasks-user:<uid>)
       └─ SUBSCRIBED → 한 번의 전체 fetch + reconcile (R-12 / FR-205)

[변경 이벤트 수신]
  └─ payload.new.client_id == this.clientId ? 무시 (R-4 / FR-204)
     아니면
       UPDATE: payload.new.updated_at > local.updated_at 일 때만 적용
       INSERT: store에 추가
       DELETE: store에서 제거, 상세 패널 열려있으면 빈 상태로 (Edge Case 4)

[로그아웃 / 컴포넌트 unmount]
  └─ unsubscribe 두 채널 모두

[채널 끊김 (CHANNEL_ERROR / TIMED_OUT)]
  └─ 자동 재구독 (supabase-js 기본 동작)
  └─ 재구독 성공 시 SUBSCRIBED 진입 → 전체 fetch + reconcile
```

## 보안

- 채널 구독의 클라이언트 측 필터는 편의일 뿐, **진짜 보안 경계는 RLS**다. 클라이언트가
  필터를 `user_id=eq.<다른_사용자>`로 위조해도 RLS가 거부해서 행이 흐르지 않는다.
- `realtime.publication`에 `public.tasks`·`public.subtasks` 두 테이블이 포함되어
  있어야 한다 (Supabase 대시보드 또는 마이그레이션에서 설정).

## Acceptance 매핑

| 채널 이벤트 | spec 인수 시나리오 |
|---|---|
| `tasks INSERT` (다른 디바이스) | US1 Scenario 2 (3초 내 새 할 일 반영) |
| `tasks UPDATE` (done 토글) | US1 Scenario 3 (완료 상태 동기화) |
| `subtasks INSERT` | US1 Scenario 4 (서브태스크 추가 동기화) |
| `tasks DELETE` | US1 Scenario 5 (삭제 동기화 + 상세 패널 비움) |
| 채널 재구독 후 fetch | SC-106 (끊김→복구 시 자동 누락 복구) |

## 비용 / 한계 (Supabase free tier)

- 동시 구독 사용자 수와 메시지 수에 한도 있음. 본 spec의 강의 실습 시나리오 (동시
  사용자 < 100, 사용자당 채널 2개 → 동시 채널 < 200)에서는 한계 내.
- 메시지 폭증을 막기 위해 `tasks`·`subtasks` 외의 테이블은 publication에 추가하지
  않는다.
