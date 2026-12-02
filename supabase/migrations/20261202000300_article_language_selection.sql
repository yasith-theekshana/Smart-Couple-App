-- Keep existing French articles (including partial English translations) valid.
-- English-only articles require all three English fields and no French fields.
alter table public.relationship_articles
  alter column title_fr drop not null,
  alter column summary_fr drop not null,
  alter column content_fr drop not null,
  add constraint relationship_articles_content_language_check check (
    (title_fr is not null and summary_fr is not null and content_fr is not null)
    or (
      title_fr is null and summary_fr is null and content_fr is null
      and title_en is not null and summary_en is not null and content_en is not null
    )
  );
