-- 003 spec — RLS policies + import RPC (blueprint).
-- 실제 마이그레이션 파일은 supabase/migrations/0002_rls_policies.sql 에 동일 내용으로 둔다.

alter table public.profiles enable row level security;
alter table public.tasks    enable row level security;
alter table public.subtasks enable row level security;

-- profiles: 본인 행만 -----------------------------------------------
create policy profiles_self_all on public.profiles
    for all
    using       (id = auth.uid())
    with check  (id = auth.uid());

-- tasks: user_id 본인 -----------------------------------------------
create policy tasks_self_all on public.tasks
    for all
    using       (user_id = auth.uid())
    with check  (user_id = auth.uid());

-- subtasks: user_id 본인 AND 부모 task의 user_id 일치 ---------------
create policy subtasks_self_all on public.subtasks
    for all
    using (
        user_id = auth.uid()
        and exists (
            select 1 from public.tasks t
             where t.id = subtasks.task_id
               and t.user_id = auth.uid()
        )
    )
    with check (
        user_id = auth.uid()
        and exists (
            select 1 from public.tasks t
             where t.id = subtasks.task_id
               and t.user_id = auth.uid()
        )
    );

-- import RPC (US3 / R-7) --------------------------------------------
-- atomic single-call import; failure rolls back the whole batch.
create or replace function public.import_local_data(payload jsonb)
returns void
language plpgsql
security definer            -- function definer 권한으로 실행되지만 auth.uid()는 호출자 컨텍스트
set search_path = public
as $$
declare
    uid uuid := auth.uid();
    rec_task record;
    rec_sub  record;
begin
    if uid is null then
        raise exception 'not authenticated';
    end if;

    -- tasks
    for rec_task in
        select * from jsonb_to_recordset(payload -> 'tasks') as t(
            id          uuid,
            title       text,
            due_date    date,
            priority    text,
            category_id text,
            starred     boolean,
            done        boolean,
            notes       text,
            client_id   uuid
        )
    loop
        insert into public.tasks
            (id, user_id, title, due_date, priority, category_id,
             starred, done, notes, client_id)
        values
            (rec_task.id, uid, rec_task.title, rec_task.due_date,
             coalesce(rec_task.priority, 'none'),
             rec_task.category_id,
             coalesce(rec_task.starred, false),
             coalesce(rec_task.done, false),
             coalesce(rec_task.notes, ''),
             rec_task.client_id);
    end loop;

    -- subtasks
    for rec_sub in
        select * from jsonb_to_recordset(payload -> 'subtasks') as s(
            id       uuid,
            task_id  uuid,
            text     text,
            done     boolean,
            position int
        )
    loop
        insert into public.subtasks
            (id, task_id, user_id, text, done, position)
        values
            (rec_sub.id, rec_sub.task_id, uid, rec_sub.text,
             coalesce(rec_sub.done, false),
             coalesce(rec_sub.position, 0));
    end loop;
end;
$$;

revoke all     on function public.import_local_data(jsonb) from public;
grant  execute on function public.import_local_data(jsonb) to authenticated;
