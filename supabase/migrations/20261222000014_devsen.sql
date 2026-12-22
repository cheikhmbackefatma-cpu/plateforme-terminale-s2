-- DevSen : devoirs de différents lycées publiés par le prof, avec une
-- description libre et leur correction. Les élèves les consultent, seul le
-- prof les publie. Même principe que BacSen.
-- Ce script peut être exécuté plusieurs fois sans risque.

create table if not exists public.dev_papers (
  id uuid primary key default gen_random_uuid(),
  -- Texte libre du prof : lycée, numéro du devoir, année…
  description text not null check (length(trim(description)) > 0),
  subject text not null default 'Mathématiques' check (length(trim(subject)) > 0),
  pages text[] not null check (cardinality(pages) > 0),
  correction_pages text[] not null default '{}',
  created_at timestamptz not null default now()
);

alter table public.dev_papers enable row level security;

drop policy if exists dev_papers_read on public.dev_papers;
create policy dev_papers_read on public.dev_papers
  for select to authenticated using (true);

drop policy if exists dev_papers_write on public.dev_papers;
create policy dev_papers_write on public.dev_papers
  for all to authenticated
  using (public.is_prof()) with check (public.is_prof());

revoke all on public.dev_papers from anon;
grant select, insert, update, delete on public.dev_papers to authenticated;
grant all on public.dev_papers to service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('devsen', 'devsen', false, 2097152, array['image/jpeg'])
    on conflict (id) do nothing;

    drop policy if exists devsen_read on storage.objects;
    drop policy if exists devsen_write on storage.objects;
    execute $p$
      create policy devsen_read on storage.objects
        for select to authenticated using (bucket_id = 'devsen')
    $p$;
    execute $p$
      create policy devsen_write on storage.objects
        for all to authenticated
        using (bucket_id = 'devsen' and public.is_prof())
        with check (bucket_id = 'devsen' and public.is_prof())
    $p$;
  end if;
end;
$$;

-- L'API voit la nouvelle table tout de suite.
notify pgrst, 'reload schema';
