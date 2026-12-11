-- Run on a disposable database with the administration and agreement migrations.
begin;

insert into auth.users(id,email,raw_user_meta_data)
values ('30800000-0000-4000-8000-000000000010','unchecked@example.invalid','{}');

do $$ begin
  assert not exists (select 1 from public.registration_legal_agreements
    where user_id = '30800000-0000-4000-8000-000000000010');
end $$;

insert into public.app_legal_versions
  (id,kind,version,title_fr,content_fr,title_en,content_en,effective_on,status)
values
  ('30800000-0000-4000-8000-000000000001','privacy','1','Confidentialite','Texte de test',null,null,current_date-1,'published'),
  ('30800000-0000-4000-8000-000000000002','terms','1','Conditions','Texte de test','Terms','Test terms',current_date-1,'published'),
  ('30800000-0000-4000-8000-000000000003','privacy','2','Brouillon','Texte de test',null,null,current_date-1,'draft'),
  ('30800000-0000-4000-8000-000000000004','terms','2','Conditions futures','Texte de test',null,null,current_date+30,'published');

set local role anon;
do $$
declare docs jsonb := public.current_registration_legal();
begin
  assert docs->'privacy'->>'version'='1';
  assert docs->'terms'->>'version'='1';
  assert not has_table_privilege('anon','public.app_legal_versions','select');
  assert not has_table_privilege('anon','public.registration_legal_agreements','select');
end $$;
reset role;

select set_config('sc_test.registration_metadata', '{
  "registration_agreement": {
    "accepted": true, "language": "en",
    "privacy": {"id":"30800000-0000-4000-8000-000000000001","version":"1"},
    "terms": {"id":"30800000-0000-4000-8000-000000000002","version":"1"}
  }
}', true);

insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
values ('30800000-0000-4000-8000-000000000011','accepted@example.invalid',null,
  current_setting('sc_test.registration_metadata')::jsonb);

do $$
begin
  assert (select count(*) from public.registration_legal_agreements
    where user_id='30800000-0000-4000-8000-000000000011')=2;
  assert exists (select from public.registration_legal_agreements
    where document_kind='privacy' and displayed_language='fr'
    and document_version='1' and accepted_at >= transaction_timestamp());
  assert exists (select from public.registration_legal_agreements
    where document_kind='terms' and displayed_language='en' and document_version='1');
  begin
    insert into public.registration_legal_agreements
      select * from public.registration_legal_agreements limit 1;
    raise exception 'Duplicate agreement was stored';
  exception when unique_violation then null; end;
  begin
    delete from public.app_legal_versions where id='30800000-0000-4000-8000-000000000004';
    raise exception 'Published version was deletable';
  exception when object_not_in_prerequisite_state then null; end;
end $$;

update auth.users set email_confirmed_at=now()
where id='30800000-0000-4000-8000-000000000011';
set local role authenticated;
set local request.jwt.claim.sub='30800000-0000-4000-8000-000000000011';
do $$
begin
  assert (select count(*) from public.registration_legal_agreements)=2;
  assert not has_table_privilege('authenticated','public.registration_legal_agreements','insert,update,delete');
  assert not exists (select from public.app_legal_versions where status='draft');
  begin
    insert into public.app_legal_versions(kind,version,title_fr,content_fr,effective_on,status)
    values('privacy','99','Test','Test',current_date,'published');
    raise exception 'Non-administrator could publish';
  exception when insufficient_privilege then null; end;
end $$;
set local request.jwt.claim.sub='30800000-0000-4000-8000-000000000099';
do $$ begin assert not exists (select from public.registration_legal_agreements); end $$;
reset role;

update public.app_legal_versions set status='published'
where id='30800000-0000-4000-8000-000000000003';
do $$
begin
  begin
    insert into auth.users(id,email,raw_user_meta_data)
    values ('30800000-0000-4000-8000-000000000012','outdated@example.invalid',
      current_setting('sc_test.registration_metadata')::jsonb);
    raise exception 'Signup used an outdated version';
  exception when check_violation then null; end;
  assert not exists (select from auth.users where id='30800000-0000-4000-8000-000000000012');
  assert (select count(*) from public.registration_legal_agreements
    where user_id='30800000-0000-4000-8000-000000000011' and document_version='1')=2;
end $$;

rollback;
