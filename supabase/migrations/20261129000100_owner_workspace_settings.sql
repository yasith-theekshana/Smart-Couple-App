create function public.update_couple_settings(
  workspace_id uuid,
  workspace_name text,
  workspace_currency text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
begin
  if caller is null or not smartcouple_private.is_verified() then
    raise exception 'Verified account required' using errcode = '42501';
  end if;

  update public.couples as c
  set name = pg_catalog.regexp_replace(workspace_name, '^[[:space:]]+|[[:space:]]+$', '', 'g'),
      currency = workspace_currency
  where c.id = workspace_id and c.created_by = caller
    and exists (
      select 1 from public.couple_members as m
      where m.couple_id = c.id and m.user_id = caller and m.role = 'owner'
    );

  if not found then
    raise exception 'Workspace owner required' using errcode = '42501';
  end if;
end;
$$;

revoke execute on function public.update_couple_settings(uuid, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.update_couple_settings(uuid, text, text)
  to authenticated;
