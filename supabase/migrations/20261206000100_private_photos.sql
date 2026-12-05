insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('smartcouple-profile-photos', 'smartcouple-profile-photos', false, 524288, array['image/jpeg', 'image/png', 'image/webp']),
  ('smartcouple-workspace-photos', 'smartcouple-workspace-photos', false, 524288, array['image/jpeg', 'image/png', 'image/webp']);

-- Only the authenticated subject may read their personal image.
create policy smartcouple_profile_photo_access on storage.objects
for all to authenticated
using (
  bucket_id = 'smartcouple-profile-photos'
  and name = (select auth.uid())::text || '/photo'
  and (select smartcouple_private.is_verified())
)
with check (
  bucket_id = 'smartcouple-profile-photos'
  and name = (select auth.uid())::text || '/photo'
  and (select smartcouple_private.is_verified())
);

-- Workspace access is evaluated against current membership on each download.
-- Workspace writes are mediated by a trusted function so a member's Auth
-- account never owns the shared object.
create policy smartcouple_workspace_photo_read on storage.objects
for select to authenticated
using (
  bucket_id = 'smartcouple-workspace-photos'
  and case when name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/photo$'
    then smartcouple_private.is_couple_member(split_part(name, '/', 1)::uuid)
    else false
  end
);

create function public.complete_workspace_photo_change(workspace_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.workspace_photos where couple_id = workspace_id;
  perform realtime.send('{}'::jsonb, 'workspace_photos', 'household:' || workspace_id, true);
end;
$$;

revoke all on function public.complete_workspace_photo_change(uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.complete_workspace_photo_change(uuid) to service_role;
