-- Multi-assignee tasks (Notion-style).
--
-- Tasks now carry a list of assignees instead of a single one. The legacy
-- `assignee_id` column stays (deprecated) for back-compat reads — new code
-- writes `assignee_ids` only.

alter table public.tasks
  add column if not exists assignee_ids uuid[] not null default '{}';

-- Backfill: if a task already has a single assignee_id, copy it into the
-- array. Skip rows that already have entries in assignee_ids.
update public.tasks
set assignee_ids = array[assignee_id]
where assignee_id is not null
  and (assignee_ids is null or array_length(assignee_ids, 1) is null);

-- GIN index makes "tasks where I'm an assignee" (`?` contains) fast.
create index if not exists tasks_assignee_ids_gin_idx
  on public.tasks using gin (assignee_ids);
