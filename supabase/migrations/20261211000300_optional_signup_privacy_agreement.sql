create or replace function smartcouple_private.record_signup_agreements() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  agreement jsonb := new.raw_user_meta_data->'registration_agreement';
  current_documents jsonb;
  document jsonb;
  language text;
  accepted_time timestamptz;
  kind text;
begin
  perform pg_advisory_xact_lock(261203,1);
  current_documents := public.current_registration_legal();
  if current_documents->'privacy'->>'id' is null then
    return new;
  end if;
  if agreement->'accepted' is distinct from 'true'::jsonb
      or coalesce(agreement->>'language','') not in ('fr','en') then
    raise exception 'Registration agreement required' using errcode='23514';
  end if;
  accepted_time := clock_timestamp();
  foreach kind in array array['privacy','terms'] loop
    document := current_documents->kind;
    if document->>'id' is null then continue; end if;
    if document->>'id' is distinct from (agreement->kind)->>'id'
        or document->>'version' is distinct from (agreement->kind)->>'version' then
      raise exception 'Current legal documents required' using errcode='23514';
    end if;
    language := case when agreement->>'language'='en'
      and document->>'title_en' is not null and document->>'content_en' is not null
      then 'en' else 'fr' end;
    insert into public.registration_legal_agreements(
      user_id,document_id,document_kind,document_version,displayed_language,accepted_at
    ) values(new.id,(document->>'id')::uuid,kind,document->>'version',language,accepted_time);
  end loop;
  return new;
end $$;
