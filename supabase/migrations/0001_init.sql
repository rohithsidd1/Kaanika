-- Kaanika initial schema
-- Internal tool for a 4-person company. All members are peers (no admin).
-- Policy: any authenticated user can read/write everything.

-- ============================================================
-- Extensions
-- ============================================================
create extension if not exists "uuid-ossp";
create extension if not exists "vector";

-- ============================================================
-- Helper: updated_at trigger
-- ============================================================
create or replace function public.tg_set_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ============================================================
-- Members (linked 1:1 to auth.users)
-- ============================================================
create table public.members (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  name text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger members_updated_at
  before update on public.members
  for each row execute function public.tg_set_updated_at();

-- Auto-create a member row when a new auth user signs up
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.members (id, email, name, avatar_url)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', new.email),
    new.raw_user_meta_data->>'avatar_url'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============================================================
-- Projects
-- ============================================================
create table public.projects (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  description text,
  status text not null default 'active',           -- active | on_hold | completed | cancelled
  priority text not null default 'medium',         -- low | medium | high
  start_date date,
  end_date date,
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index projects_status_idx on public.projects(status);
create index projects_created_by_idx on public.projects(created_by);

create trigger projects_updated_at
  before update on public.projects
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- Breakdowns (hierarchical project cost/revenue trees)
-- THE HEADLINE FEATURE
-- ============================================================
create table public.breakdowns (
  id uuid primary key default uuid_generate_v4(),
  project_id uuid not null references public.projects(id) on delete cascade,
  name text not null default 'Breakdown',
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index breakdowns_project_id_idx on public.breakdowns(project_id);

create trigger breakdowns_updated_at
  before update on public.breakdowns
  for each row execute function public.tg_set_updated_at();

-- Tree nodes. Self-referencing via parent_id.
create table public.breakdown_nodes (
  id uuid primary key default uuid_generate_v4(),
  breakdown_id uuid not null references public.breakdowns(id) on delete cascade,
  parent_id uuid references public.breakdown_nodes(id) on delete cascade,
  name text not null,
  value numeric(15, 2),                            -- leaf value; null for parents (auto-summed)
  formula text,                                     -- e.g. 'sum:children', 'Total * 1.07'
  node_type text not null default 'leaf',           -- leaf | group | formula
  position int not null default 0,                  -- ordering among siblings
  updated_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index breakdown_nodes_breakdown_id_idx on public.breakdown_nodes(breakdown_id);
create index breakdown_nodes_parent_id_idx on public.breakdown_nodes(parent_id);
create index breakdown_nodes_position_idx on public.breakdown_nodes(breakdown_id, parent_id, position);

create trigger breakdown_nodes_updated_at
  before update on public.breakdown_nodes
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- Tasks
-- ============================================================
create table public.tasks (
  id uuid primary key default uuid_generate_v4(),
  project_id uuid references public.projects(id) on delete cascade,
  title text not null,
  description text,
  status text not null default 'todo',              -- todo | doing | done
  priority text not null default 'medium',          -- low | medium | high
  assignee_id uuid references public.members(id),
  due_date date,
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index tasks_project_id_idx on public.tasks(project_id);
create index tasks_assignee_id_idx on public.tasks(assignee_id);
create index tasks_status_idx on public.tasks(status);

create trigger tasks_updated_at
  before update on public.tasks
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- Contacts (clients + suppliers — segregated by `type`)
-- ============================================================
create table public.contacts (
  id uuid primary key default uuid_generate_v4(),
  type text not null,                               -- 'client' | 'supplier'
  name text not null,
  company text,
  phone text,
  email text,
  address text,
  tags text[] default '{}',
  notes text,
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint contacts_type_check check (type in ('client', 'supplier'))
);

create index contacts_type_idx on public.contacts(type);
create index contacts_name_idx on public.contacts using gin (to_tsvector('english', name));

create trigger contacts_updated_at
  before update on public.contacts
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- Catalog items (segregated by `owner_type`)
-- ============================================================
create table public.catalog_items (
  id uuid primary key default uuid_generate_v4(),
  owner_type text not null,                         -- 'ours' | 'supplier'
  supplier_id uuid references public.contacts(id) on delete set null,
  category text,
  name text not null,
  description text,
  price numeric(15, 2),
  unit text,                                        -- 'piece', 'kg', 'hour', etc.
  image_url text,
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint catalog_items_owner_check check (owner_type in ('ours', 'supplier'))
);

create index catalog_items_owner_type_idx on public.catalog_items(owner_type);
create index catalog_items_category_idx on public.catalog_items(category);
create index catalog_items_supplier_id_idx on public.catalog_items(supplier_id);

create trigger catalog_items_updated_at
  before update on public.catalog_items
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- Gifts
-- ============================================================
create table public.gifts (
  id uuid primary key default uuid_generate_v4(),
  category text,                                    -- 'corporate', 'wedding', 'festival', etc.
  name text not null,
  description text,
  price numeric(15, 2),
  occasion text,
  image_url text,
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index gifts_category_idx on public.gifts(category);

create trigger gifts_updated_at
  before update on public.gifts
  for each row execute function public.tg_set_updated_at();

-- ============================================================
-- AI embeddings (pgvector — for semantic search across all entities)
-- ============================================================
create table public.ai_embeddings (
  id uuid primary key default uuid_generate_v4(),
  entity_type text not null,                        -- 'project', 'breakdown', 'task', 'contact', 'catalog_item', 'gift'
  entity_id uuid not null,
  text_content text not null,                       -- what was embedded
  embedding vector(768),                            -- Gemini text-embedding-004 is 768-dim
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (entity_type, entity_id)
);

-- Use HNSW for fast cosine similarity search
create index ai_embeddings_vector_idx on public.ai_embeddings
  using hnsw (embedding vector_cosine_ops);

create index ai_embeddings_entity_idx on public.ai_embeddings(entity_type, entity_id);

create trigger ai_embeddings_updated_at
  before update on public.ai_embeddings
  for each row execute function public.tg_set_updated_at();

-- Semantic search RPC (called from the app via supabase.rpc)
create or replace function public.match_embeddings(
  query_embedding vector(768),
  match_count int default 10,
  filter_entity_type text default null
)
returns table (
  entity_type text,
  entity_id uuid,
  text_content text,
  similarity float
)
language sql stable as $$
  select
    e.entity_type,
    e.entity_id,
    e.text_content,
    1 - (e.embedding <=> query_embedding) as similarity
  from public.ai_embeddings e
  where filter_entity_type is null or e.entity_type = filter_entity_type
  order by e.embedding <=> query_embedding
  limit match_count;
$$;

-- ============================================================
-- Activity log (audit trail — write everything for safety)
-- ============================================================
create table public.activity_log (
  id uuid primary key default uuid_generate_v4(),
  actor_id uuid references public.members(id),
  action text not null,                             -- 'create' | 'update' | 'delete'
  entity_type text not null,                        -- 'project', 'task', etc.
  entity_id uuid,
  payload jsonb,
  created_at timestamptz not null default now()
);

create index activity_log_actor_idx on public.activity_log(actor_id);
create index activity_log_entity_idx on public.activity_log(entity_type, entity_id);
create index activity_log_created_at_idx on public.activity_log(created_at desc);

-- ============================================================
-- Files metadata (for Supabase Storage references)
-- ============================================================
create table public.files (
  id uuid primary key default uuid_generate_v4(),
  bucket text not null,
  path text not null,
  filename text not null,
  mime_type text,
  size_bytes bigint,
  entity_type text,                                 -- which table this attaches to
  entity_id uuid,
  uploaded_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  unique (bucket, path)
);

create index files_entity_idx on public.files(entity_type, entity_id);

-- ============================================================
-- Row Level Security
-- All members are peers — any authenticated user can do anything.
-- RLS is still ON to prevent anonymous access.
-- ============================================================
alter table public.members        enable row level security;
alter table public.projects       enable row level security;
alter table public.breakdowns     enable row level security;
alter table public.breakdown_nodes enable row level security;
alter table public.tasks          enable row level security;
alter table public.contacts       enable row level security;
alter table public.catalog_items  enable row level security;
alter table public.gifts          enable row level security;
alter table public.ai_embeddings  enable row level security;
alter table public.activity_log   enable row level security;
alter table public.files          enable row level security;

-- Helper policy: any logged-in user can do anything
do $$
declare t text;
begin
  for t in select unnest(array[
    'members','projects','breakdowns','breakdown_nodes','tasks',
    'contacts','catalog_items','gifts','ai_embeddings','activity_log','files'
  ]) loop
    execute format('create policy "authenticated_all" on public.%I for all to authenticated using (true) with check (true);', t);
  end loop;
end $$;

-- ============================================================
-- Realtime: publish tables that need live sync
-- ============================================================
alter publication supabase_realtime add table public.tasks;
alter publication supabase_realtime add table public.breakdown_nodes;
alter publication supabase_realtime add table public.breakdowns;
alter publication supabase_realtime add table public.projects;

-- ============================================================
-- Storage bucket for attachments (created via API; documented here)
-- Run in Supabase dashboard or via supabase storage create:
--   supabase storage create attachments --public=false
-- ============================================================
