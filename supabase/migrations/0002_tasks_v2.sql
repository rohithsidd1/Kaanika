-- Tasks v2: add tags for richer Notion-style task cards.
-- Existing status values ('todo', 'doing', 'done') stay valid;
-- the app now also writes 'backlog' and 'review'.

alter table public.tasks
  add column if not exists tags text[] not null default '{}';

create index if not exists tasks_tags_idx on public.tasks using gin (tags);

-- Backfill any existing rows so the array is non-null
update public.tasks set tags = '{}' where tags is null;
