-- Run on a disposable Supabase database after the article migration.
begin;
insert into auth.users (id, email, email_confirmed_at, raw_user_meta_data) values
  ('71300000-0000-4000-8000-000000000001', 'article-admin@example.invalid', now(), '{}'),
  ('71300000-0000-4000-8000-000000000002', 'article-reader@example.invalid', now(), '{}'),
  ('71300000-0000-4000-8000-000000000003', 'article-unverified@example.invalid', null, '{}');
insert into public.admin_users (user_id) values
  ('71300000-0000-4000-8000-000000000001'),
  ('71300000-0000-4000-8000-000000000003');

set local role authenticated;
set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000001';
insert into public.relationship_articles (title_fr, summary_fr, content_fr, category)
values ('Article de vérification', 'Résumé', '# Contenu', 'Communication');
select set_config('smartcouple.article', id::text, true)
from public.relationship_articles where title_fr = 'Article de vérification';
do $$ begin
  assert public.is_article_admin();
  assert (select status = 'draft' and published_at is null and author_id = auth.uid()
    from public.relationship_articles where id = current_setting('smartcouple.article')::uuid);
end $$;

set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000002';
do $$ begin
  assert not public.is_article_admin();
  assert not exists (select from public.relationship_articles where id = current_setting('smartcouple.article')::uuid);
  begin
    insert into public.admin_users (user_id) values (auth.uid());
    raise exception 'Reader can assign administrator privileges';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.relationship_articles (title_fr, summary_fr, content_fr, category)
    values ('Interdit', 'Résumé', 'Contenu', 'Communication');
    raise exception 'Reader can create an article';
  exception when insufficient_privilege then null;
  end;
end $$;

set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000001';
update public.relationship_articles set status = 'published'
where id = current_setting('smartcouple.article')::uuid;

set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000002';
do $$ begin
  assert (select published_at is not null from public.relationship_articles
    where id = current_setting('smartcouple.article')::uuid);
  update public.relationship_articles set status = 'draft'
  where id = current_setting('smartcouple.article')::uuid;
  assert not found;
  delete from public.relationship_articles where id = current_setting('smartcouple.article')::uuid;
  assert not found;
end $$;

set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000003';
do $$ begin
  assert not public.is_article_admin();
  assert not exists (select from public.relationship_articles where id = current_setting('smartcouple.article')::uuid);
end $$;

set local request.jwt.claim.sub = '71300000-0000-4000-8000-000000000001';
update public.relationship_articles set status = 'draft'
where id = current_setting('smartcouple.article')::uuid;
do $$ begin
  assert (select published_at is null from public.relationship_articles
    where id = current_setting('smartcouple.article')::uuid);
end $$;
rollback;
