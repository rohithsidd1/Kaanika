-- Project summaries v2: derive revenue & cost from the project's breakdowns.
-- When a project has breakdowns with quantity × price_per_piece set, the
-- sum is authoritative. When it doesn't (e.g. user manually entered
-- client_amount / material_cost on the project itself), fall back to those
-- columns. The fallback supports projects that haven't built breakdowns yet.

-- The return-table columns change (revenue + total_cost added). Postgres
-- requires the function be dropped before such a signature change.
drop function if exists public.project_summaries();

create or replace function public.project_summaries()
returns table (
  project_id        uuid,
  revenue           numeric,   -- preferred: sum of breakdown revenues
  total_cost        numeric,   -- preferred: sum of leaf costs across breakdowns
  total_value       numeric,   -- alias of revenue (back-compat with old client)
  breakdown_count   int,
  total_tasks       int,
  done_tasks        int,
  member_ids        uuid[]
)
language sql
stable
as $$
  with breakdown_revenue as (
    select b.project_id,
           sum(b.quantity * b.price_per_piece) as r
    from public.breakdowns b
    where b.price_per_piece is not null
    group by b.project_id
  ),
  breakdown_costs as (
    select b.project_id,
           sum(
             coalesce(bn.value_per_piece, 0) * b.quantity
             + coalesce(bn.value, 0)
           ) as c
    from public.breakdowns b
    join public.breakdown_nodes bn on bn.breakdown_id = b.id
    where bn.node_type = 'leaf'
    group by b.project_id
  )
  select
    p.id,
    coalesce(br.r, p.client_amount, 0)               as revenue,
    coalesce(bc.c, p.material_cost, 0)               as total_cost,
    coalesce(br.r, p.client_amount, 0)               as total_value,
    coalesce((
      select count(*)::int from public.breakdowns b where b.project_id = p.id
    ), 0)                                            as breakdown_count,
    coalesce((
      select count(*)::int from public.tasks t where t.project_id = p.id
    ), 0)                                            as total_tasks,
    coalesce((
      select count(*)::int
      from public.tasks t
      where t.project_id = p.id and t.status = 'done'
    ), 0)                                            as done_tasks,
    coalesce((
      select array_agg(distinct t.assignee_id)
      from public.tasks t
      where t.project_id = p.id and t.assignee_id is not null
    ), '{}'::uuid[])                                 as member_ids
  from public.projects p
  left join breakdown_revenue br on br.project_id = p.id
  left join breakdown_costs   bc on bc.project_id = p.id;
$$;
