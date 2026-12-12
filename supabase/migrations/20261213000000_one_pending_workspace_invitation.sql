begin;

lock table public.invitations in share row exclusive mode;

update public.invitations
set status = 'expired', updated_at = statement_timestamp()
where status = 'pending' and expires_at <= statement_timestamp();

-- If an older workspace still has multiple active invitations, its owner must
-- cancel the extras first. The unique index rolls this migration back on conflict.
create unique index invitations_one_pending_per_workspace
  on public.invitations(couple_id) where status = 'pending';

drop index public.invitations_one_pending_per_email;

commit;
