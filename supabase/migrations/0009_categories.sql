-- User-defined categories for organising contacts, catalog items, and gifts.
-- Each category is scoped to ONE type (contact / catalog / gift) so the same
-- name can live in multiple scopes ("Bags" under contacts and under catalogs
-- are separate rows).
--
-- The legacy free-text `category` columns on catalog_items and gifts stay
-- for back-compat; new code reads category_id and falls back to the text
-- column when null.

create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  scope text not null,                                -- 'contact' | 'catalog' | 'gift'
  name text not null,
  color text,                                         -- e.g. '#6366F1' (optional accent)
  icon text,                                          -- material icon name string (optional)
  notes text,                                         -- freeform user notes about the category
  created_by uuid references public.members(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint categories_scope_check
    check (scope in ('contact', 'catalog', 'gift')),
  unique (scope, name)
);

create index if not exists categories_scope_idx on public.categories(scope);

create trigger categories_updated_at
  before update on public.categories
  for each row execute function public.tg_set_updated_at();

-- Assignment columns. ON DELETE SET NULL so deleting a category doesn't
-- delete items that referenced it — they just go back to "uncategorised".
alter table public.contacts
  add column if not exists category_id uuid
    references public.categories(id) on delete set null;

alter table public.catalog_items
  add column if not exists category_id uuid
    references public.categories(id) on delete set null;

alter table public.gifts
  add column if not exists category_id uuid
    references public.categories(id) on delete set null;

-- Gifts get a richer notes field separate from `description` (description
-- stays as the short one-liner; notes is for longer freeform content like
-- pricing tiers, packaging instructions etc.).
alter table public.gifts
  add column if not exists notes text;

create index if not exists contacts_category_id_idx on public.contacts(category_id);
create index if not exists catalog_items_category_id_idx on public.catalog_items(category_id);
create index if not exists gifts_category_id_idx on public.gifts(category_id);

-- Realtime + RLS
alter table public.categories enable row level security;
create policy "authenticated_all" on public.categories
  for all to authenticated using (true) with check (true);

alter publication supabase_realtime add table public.categories;
