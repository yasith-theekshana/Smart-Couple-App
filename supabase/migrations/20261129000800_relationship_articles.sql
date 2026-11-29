create table public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted_at timestamptz not null default statement_timestamp()
);
alter table public.admin_users enable row level security;
revoke all on public.admin_users from public, anon, authenticated, service_role;

create function public.is_article_admin()
returns boolean
language sql stable security definer set search_path = '' as $$
  select smartcouple_private.is_verified() and exists (
    select 1 from public.admin_users where user_id = (select auth.uid())
  );
$$;
revoke execute on function public.is_article_admin() from public, anon, authenticated, service_role;
grant execute on function public.is_article_admin() to authenticated;

create table public.relationship_articles (
  id uuid primary key default gen_random_uuid(),
  title_fr text not null check (char_length(btrim(title_fr)) between 1 and 160),
  title_en text check (title_en is null or char_length(btrim(title_en)) between 1 and 160),
  summary_fr text not null check (char_length(btrim(summary_fr)) between 1 and 500),
  summary_en text check (summary_en is null or char_length(btrim(summary_en)) between 1 and 500),
  content_fr text not null check (char_length(btrim(content_fr)) between 1 and 50000),
  content_en text check (content_en is null or char_length(btrim(content_en)) between 1 and 50000),
  category text not null check (char_length(btrim(category)) between 1 and 60),
  cover_image_url text check (cover_image_url is null or
    (char_length(cover_image_url) <= 2048 and cover_image_url ~ '^https://[^[:space:][:cntrl:]]+$')),
  status text not null default 'draft' check (status in ('draft', 'published')),
  author_id uuid default auth.uid() references auth.users(id) on delete set null,
  published_at timestamptz,
  created_at timestamptz not null default statement_timestamp(),
  updated_at timestamptz not null default statement_timestamp(),
  check ((status = 'published') = (published_at is not null))
);
create index relationship_articles_updated_idx
  on public.relationship_articles (updated_at desc);
create index relationship_articles_published_idx
  on public.relationship_articles (published_at desc) where status = 'published';
alter table public.relationship_articles enable row level security;
revoke all on public.relationship_articles from public, anon, authenticated, service_role;
grant select, delete on public.relationship_articles to authenticated;
grant insert (title_fr, title_en, summary_fr, summary_en, content_fr, content_en,
  category, cover_image_url, status), update (title_fr, title_en, summary_fr,
  summary_en, content_fr, content_en, category, cover_image_url, status)
  on public.relationship_articles to authenticated;

create policy relationship_articles_read on public.relationship_articles
  for select to authenticated using (
    (select public.is_article_admin()) or (status = 'published' and (select smartcouple_private.is_verified()))
  );
create policy relationship_articles_add on public.relationship_articles
  for insert to authenticated with check ((select public.is_article_admin()) and author_id = (select auth.uid()));
create policy relationship_articles_edit on public.relationship_articles
  for update to authenticated using ((select public.is_article_admin()))
  with check ((select public.is_article_admin()));
create policy relationship_articles_remove on public.relationship_articles
  for delete to authenticated using ((select public.is_article_admin()));

create function smartcouple_private.set_article_publication()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status <> 'published' then
    new.published_at := null;
  elsif tg_op = 'INSERT' then
    new.published_at := statement_timestamp();
  elsif old.status <> 'published' then
    new.published_at := statement_timestamp();
  end if;
  return new;
end;
$$;
revoke execute on function smartcouple_private.set_article_publication() from public, anon, authenticated, service_role;
create trigger publish_relationship_articles before insert or update of status on public.relationship_articles
  for each row execute function smartcouple_private.set_article_publication();
create trigger touch_relationship_articles before update on public.relationship_articles
  for each row execute function smartcouple_private.touch_updated_at();
