begin;
-- The operations migration must be applied after the approved editor exists,
-- or the owner must assign this one row later.
insert into auth.users(id,email,email_confirmed_at,created_at,last_sign_in_at,raw_user_meta_data)
values ('45000000-0000-4000-8000-000000000001','couplesmart751@gmail.com',now(),now(),now(),'{}'),
       ('45000000-0000-4000-8000-000000000002','reader@example.invalid',now(),now(),null,'{}'),
       ('45000000-0000-4000-8000-000000000003','pending@example.invalid',null,now(),null,'{}');
insert into public.admin_users(user_id) values
 ('45000000-0000-4000-8000-000000000001'),('45000000-0000-4000-8000-000000000002');
insert into public.operations_admin(user_id) values ('45000000-0000-4000-8000-000000000001');
insert into public.profiles(id,username,preferred_language) values ('45000000-0000-4000-8000-000000000002','private fixture name','en')
on conflict (id) do update set preferred_language='en';
insert into public.couples(name,created_by) values ('private workspace fixture','45000000-0000-4000-8000-000000000002');

set local role authenticated;
set local request.jwt.claim.sub='45000000-0000-4000-8000-000000000001';
do $checks$
declare
  users jsonb := public.operations_users('reader',true,'not_banned','en','signin',true,0);
  spaces jsonb := public.operations_workspaces();
  dashboard jsonb := public.operations_dashboard('7');
begin
  assert public.is_operations_admin();
  assert (users->>'total')::int=1 and users->'rows'->0->>'email'='reader@example.invalid';
  assert (select count(*) from jsonb_object_keys(users->'rows'->0))=6;
  assert not (users->'rows'->0 ? 'username') and not (users->'rows'->0 ? 'id');
  assert jsonb_typeof(spaces->'rows'->0)='string';
  assert (dashboard->'users'->>'unverified')::int >= 1;
  assert jsonb_array_length(dashboard->'registrations')=7;
  assert jsonb_array_length(public.operations_dashboard('30')->'registrations')=30;
end $checks$;
insert into public.app_announcements(title_fr,message_fr,kind,status,starts_at,expires_at) values
 ('Visible','Message','general','published',now()-interval '1 day',now()+interval '1 day'),
 ('Draft','Message','general','draft',now()-interval '1 day',null),
 ('Future','Message','update','published',now()+interval '1 day',null),
 ('Expired','Message','feature','published',now()-interval '2 days',now()-interval '1 day');
insert into public.app_legal_versions(kind,version,title_fr,content_fr,effective_on,status) values
 ('privacy','1','Initial','Old',current_date-2,'published'),
 ('privacy','2','Current','New',current_date-1,'published'),
 ('privacy','3','Future','Future',current_date+1,'published'),
 ('privacy','4','Draft','Draft',current_date,'draft');
do $checks$
begin
  update public.app_legal_versions set title_fr='Forbidden' where kind='privacy' and version='2';
  assert not found;
  assert public.current_app_legal('privacy')->>'version'='2';
  begin
    insert into public.app_release_settings(latest_version,latest_build,minimum_version,minimum_build,apk_url,released_on,support_email)
    values('1.0.0',2,'1.1.0',3,'https://example.invalid/test.apk',current_date,'help@example.invalid');
    raise exception 'invalid settings accepted';
  exception when check_violation then null;
  end;
end $checks$;
insert into public.app_release_settings(latest_version,latest_build,minimum_version,minimum_build,apk_url,released_on,support_email)
values('1.0.1',2,'1.0.0',1,'https://example.invalid/test.apk',current_date,'help@example.invalid');

set local request.jwt.claim.sub='45000000-0000-4000-8000-000000000002';
do $checks$
begin
  assert public.is_article_admin() and not public.is_operations_admin();
  assert (select array_agg(title_fr) from public.app_announcements)=array['Visible'];
  assert not exists(select from public.app_legal_versions);
  begin
    perform public.operations_users();
    raise exception 'User metadata leaked';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.operations_workspaces();
    raise exception 'Workspace metadata leaked';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.operations_dashboard();
    raise exception 'Dashboard metrics leaked';
  exception when insufficient_privilege then null;
  end;
  update public.app_release_settings set latest_build=5;
  assert not found;
  update public.app_announcements set title_fr='Forbidden';
  assert not found;
  update public.app_legal_versions set status='published';
  assert not found;
end $checks$;

reset role;
set local role anon;
do $checks$
begin
  assert public.current_app_legal('privacy')->>'version'='2';
  assert public.current_app_legal('terms') is null;
  assert (select latest_build from public.app_release_settings)=2;
  assert not has_function_privilege('anon','public.operations_users(text,boolean,text,text,text,boolean,integer)','EXECUTE');
  assert not has_table_privilege('anon','public.app_announcements','SELECT');
  assert not has_table_privilege('authenticated','public.operations_admin','INSERT');
end $checks$;
rollback;
