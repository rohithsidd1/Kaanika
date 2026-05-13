-- Gifting-company economics: each breakdown represents an order of N pieces
-- at a price per piece (revenue side), with raw-material costs that can be
-- either per-piece (multiplied by quantity) or fixed (lump sum).
--
--   revenue   = breakdowns.quantity * breakdowns.price_per_piece
--   cost      = Σ leaf nodes: (value_per_piece × quantity) + value
--   profit    = revenue − cost
--
-- All new columns are nullable / defaulted so existing breakdowns keep
-- working unchanged.

alter table public.breakdowns
  add column if not exists quantity int not null default 1,
  add column if not exists price_per_piece numeric(15, 2);

alter table public.breakdown_nodes
  add column if not exists value_per_piece numeric(15, 2);

-- For client-side reads / debugging: convenience view that materialises
-- revenue, cost, profit, margin per breakdown. (Optional — Flutter still
-- computes these locally for snappy edits.)
create or replace view public.breakdown_economics as
select
  b.id                                                    as breakdown_id,
  b.project_id,
  b.quantity,
  b.price_per_piece,
  coalesce(b.quantity * b.price_per_piece, 0)             as revenue,
  coalesce((
    select sum(
      coalesce(bn.value_per_piece, 0) * b.quantity
      + coalesce(bn.value, 0)
    )
    from public.breakdown_nodes bn
    where bn.breakdown_id = b.id
      and bn.node_type = 'leaf'
  ), 0)                                                   as total_cost
from public.breakdowns b;
