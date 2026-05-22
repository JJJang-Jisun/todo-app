-- 003 spec — Postgres schema (blueprint).
-- 실제 마이그레이션 파일은 supabase/migrations/0001_init_schema.sql 에 동일 내용으로 둔다.

create extension if not exists "pgcrypto";

-- profiles ------------------------------------------------------------
create table public.profiles (
    id           uuid primary key references auth.users(id) on delete cascade,
    display_name text,
    theme        text not null default 'light' check (theme in ('light','dark')),
    created_at   timestamptz not null default now(),
    updated_at   timestamptz not null default now()
);

-- tasks ---------------------------------------------------------------
create table public.tasks (
    id          uuid primary key default gen_random_uuid(),
    user_id     uuid not null references auth.users(id) on delete cascade,
    title       text not null check (length(trim(title)) > 0),
    due_date    date,
    priority    text not null default 'none' check (priority in ('high','normal','low','none')),
    category_id text not null,
    starred     boolean not null default false,
    done        boolean not null default false,
    notes       text not null default '',
    client_id   uuid,
    created_at  timestamptz not null default now(),
    updated_at  timestamptz not null default now()
);

create index tasks_user_due_idx  on public.tasks(user_id, due_date);
create index tasks_user_done_idx on public.tasks(user_id, done);

-- subtasks ------------------------------------------------------------
create table public.subtasks (
    id         uuid primary key default gen_random_uuid(),
    task_id    uuid not null references public.tasks(id)    on delete cascade,
    user_id    uuid not null references auth.users(id)      on delete cascade,
    text       text not null check (length(trim(text)) > 0),
    done       boolean not null default false,
    position   int not null default 0,
    created_at timestamptz not null default now()
);

create index subtasks_task_position_idx on public.subtasks(task_id, position);

-- updated_at 자동 갱신 ----------------------------------------------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
    new.updated_at = now();
    return new;
end;
$$;

create trigger profiles_touch
    before update on public.profiles
    for each row execute function public.touch_updated_at();

create trigger tasks_touch
    before update on public.tasks
    for each row execute function public.touch_updated_at();
