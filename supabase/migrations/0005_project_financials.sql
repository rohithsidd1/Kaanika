-- Projects: track money the client pays in, and money we spend on raw materials.
-- Profit/loss is derived on the client: client_amount - material_cost.

alter table public.projects
  add column if not exists client_amount numeric(15, 2),
  add column if not exists material_cost numeric(15, 2);
