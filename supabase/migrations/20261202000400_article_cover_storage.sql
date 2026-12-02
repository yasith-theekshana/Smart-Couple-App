-- Covers are publicly readable by URL for article cards and the mobile reader.
-- Only verified editorial administrators may upload, and keys are immutable.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('article-covers', 'article-covers', true, 5242880, array['image/jpeg', 'image/png', 'image/webp']);

create policy article_covers_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'article-covers'
    and (select public.is_article_admin())
    and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$'
  );
