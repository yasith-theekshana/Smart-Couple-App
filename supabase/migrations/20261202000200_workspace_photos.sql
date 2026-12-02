create table public.workspace_photos (
  couple_id uuid primary key references public.couples(id) on delete cascade,
  photo_base64 text not null check (
    octet_length(photo_base64) between 4 and 699052
    and photo_base64 ~ '^[A-Za-z0-9+/]+={0,2}$'
    and octet_length(decode(photo_base64, 'base64')) between 1 and 524288
  )
);

alter table public.workspace_photos enable row level security;
revoke all on public.workspace_photos from public, anon, authenticated, service_role;
grant select, insert (couple_id, photo_base64), update (photo_base64)
  on public.workspace_photos to authenticated;

create policy workspace_photos_read on public.workspace_photos
  for select to authenticated
  using (smartcouple_private.is_couple_member(couple_id));
create policy workspace_photos_insert on public.workspace_photos
  for insert to authenticated
  with check (smartcouple_private.is_couple_member(couple_id));
create policy workspace_photos_update on public.workspace_photos
  for update to authenticated
  using (smartcouple_private.is_couple_member(couple_id))
  with check (smartcouple_private.is_couple_member(couple_id));

create trigger broadcast_workspace_photos after insert or update on public.workspace_photos
  for each row execute function smartcouple_private.household_updates();

create function public.create_couple_with_photo(
  workspace_name text, workspace_currency text, workspace_photo text
) returns uuid language plpgsql set search_path = '' as $$
declare
  new_id uuid;
begin
  new_id := public.create_couple(workspace_name, workspace_currency);
  insert into public.workspace_photos (couple_id, photo_base64)
  values (new_id, workspace_photo);
  return new_id;
end;
$$;

create function public.set_workspace_photo(workspace_id uuid, workspace_photo text)
returns void language sql set search_path = '' as $$
  insert into public.workspace_photos (couple_id, photo_base64)
  values (workspace_id, workspace_photo)
  on conflict (couple_id) do update set photo_base64 = excluded.photo_base64;
$$;

create function public.update_couple_settings_with_photo(
  workspace_id uuid, workspace_name text, workspace_currency text, workspace_photo text
) returns void language plpgsql set search_path = '' as $$
begin
  perform public.update_couple_settings(workspace_id, workspace_name, workspace_currency);
  perform public.set_workspace_photo(workspace_id, workspace_photo);
end;
$$;

revoke execute on function public.create_couple_with_photo(text, text, text),
  public.update_couple_settings_with_photo(uuid, text, text, text),
  public.set_workspace_photo(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.create_couple_with_photo(text, text, text),
  public.update_couple_settings_with_photo(uuid, text, text, text),
  public.set_workspace_photo(uuid, text)
  to authenticated;
