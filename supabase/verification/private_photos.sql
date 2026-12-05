-- Run only against a disposable migrated database.
begin;
grant usage on schema storage to authenticated, anon;
grant select, insert, update, delete on storage.objects to authenticated;
grant select on storage.objects to anon;
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('72100000-0000-4000-8000-000000000001', 'photo-owner@example.invalid', now(), '{}'),
  ('72100000-0000-4000-8000-000000000002', 'photo-partner@example.invalid', now(), '{}'),
  ('72100000-0000-4000-8000-000000000003', 'photo-outsider@example.invalid', now(), '{}');
select smartcouple_private.backfill_profiles();

set local role authenticated;
set local request.jwt.claim.sub = '72100000-0000-4000-8000-000000000001';
select set_config('smartcouple.photo_workspace', public.create_couple('Private photo fixture')::text, true);
select set_config('smartcouple.photo_invite', public.create_partner_invitation(
  current_setting('smartcouple.photo_workspace')::uuid, 'photo-partner@example.invalid')::text, true);
do $$ begin
  begin
    insert into storage.objects (bucket_id, name)
      values ('smartcouple-profile-photos', auth.uid()::text || '/photo');
    raise exception 'Direct personal upload was allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects (bucket_id, name)
      values ('smartcouple-workspace-photos', current_setting('smartcouple.photo_workspace') || '/photo');
    raise exception 'Direct workspace upload was allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
insert into storage.objects (bucket_id, name)
values ('smartcouple-profile-photos', '72100000-0000-4000-8000-000000000001/photo');
insert into storage.objects (bucket_id, name)
values ('smartcouple-workspace-photos', current_setting('smartcouple.photo_workspace') || '/photo');
do $$ begin
  assert (select count(*) = 2 and bool_and(not public) and bool_and(file_size_limit = 524288)
    from storage.buckets where id in ('smartcouple-profile-photos', 'smartcouple-workspace-photos'));
end $$;

set local role authenticated;
set local request.jwt.claim.sub = '72100000-0000-4000-8000-000000000002';
select public.accept_partner_invitation(current_setting('smartcouple.photo_invite')::uuid);
do $$ begin
  assert (select count(*) = 0 from storage.objects where bucket_id = 'smartcouple-profile-photos');
  assert (select count(*) = 0 from storage.objects where bucket_id = 'smartcouple-workspace-photos');
  assert (select count(*) = 2 from public.workspace_member_names(
    current_setting('smartcouple.photo_workspace')::uuid));
end $$;
select public.leave_workspace(current_setting('smartcouple.photo_workspace')::uuid);

do $$ begin
  assert (select count(*) = 0 from storage.objects where bucket_id = 'smartcouple-workspace-photos');
end $$;
set local request.jwt.claim.sub = '72100000-0000-4000-8000-000000000003';
do $$ begin
  assert (select count(*) = 0 from storage.objects);
  begin
    insert into storage.objects (bucket_id, name)
      values ('smartcouple-profile-photos', '72100000-0000-4000-8000-000000000001/photo');
    raise exception 'Outsider profile upload was allowed';
  exception when insufficient_privilege then null;
  end;
end $$;

set local role anon;
do $$ begin
  assert (select count(*) = 0 from storage.objects);
end $$;
rollback;
