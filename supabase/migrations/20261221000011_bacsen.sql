-- BACSEN : épreuves du bac publiées par le prof, avec leur correction,
-- classées par année. Les élèves les consultent, seul le prof les publie.
-- Les PDF sont convertis en pages (images) par l'app, comme les exercices PDF.
-- Ce script peut être exécuté plusieurs fois sans risque.

create table if not exists public.bac_papers (
  id uuid primary key default gen_random_uuid(),
  year int not null check (year between 1960 and 2100),
  session text not null default 'normale' check (session in ('normale', 'remplacement')),
  subject text not null default 'Mathématiques' check (length(trim(subject)) > 0),
  pages text[] not null check (cardinality(pages) > 0),
  correction_pages text[] not null default '{}',
  created_at timestamptz not null default now(),
  unique (year, session, subject)
);

alter table public.bac_papers enable row level security;

drop policy if exists bac_papers_read on public.bac_papers;
create policy bac_papers_read on public.bac_papers
  for select to authenticated using (true);

drop policy if exists bac_papers_write on public.bac_papers;
create policy bac_papers_write on public.bac_papers
  for all to authenticated
  using (public.is_prof()) with check (public.is_prof());

revoke all on public.bac_papers from anon;
grant select, insert, update, delete on public.bac_papers to authenticated;
grant all on public.bac_papers to service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('bacsen', 'bacsen', false, 2097152, array['image/jpeg'])
    on conflict (id) do nothing;

    drop policy if exists bacsen_read on storage.objects;
    drop policy if exists bacsen_write on storage.objects;
    execute $p$
      create policy bacsen_read on storage.objects
        for select to authenticated using (bucket_id = 'bacsen')
    $p$;
    execute $p$
      create policy bacsen_write on storage.objects
        for all to authenticated
        using (bucket_id = 'bacsen' and public.is_prof())
        with check (bucket_id = 'bacsen' and public.is_prof())
    $p$;
  end if;
end;
$$;

-- L'API voit la nouvelle table tout de suite.
notify pgrst, 'reload schema';
