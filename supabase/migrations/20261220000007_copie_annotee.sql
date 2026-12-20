-- Copie annotée par le prof (crayon, surligneur) et rendue à l'élève.
-- Le PDF annoté est rangé dans le dossier de l'élève : copies/<élève>/<copie>-corrigee.pdf.
-- L'élève peut déjà lire son dossier ; le prof reçoit le droit d'y écrire.

alter table public.attempts add column if not exists paper_corrected_path text;

create or replace function public.set_corrected_copy(p_attempt_id uuid, p_path text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  update public.attempts
     set paper_corrected_path = p_path
   where id = p_attempt_id
     and p_path = student_id::text || '/' || id::text || '-corrigee.pdf';
  if not found then
    raise exception 'Copie introuvable' using errcode = 'P0002';
  end if;
end;
$$;

revoke execute on function public.set_corrected_copy(uuid, text) from public;
grant execute on function public.set_corrected_copy(uuid, text) to authenticated;
grant execute on function public.set_corrected_copy(uuid, text) to service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    drop policy if exists copies_insert_prof on storage.objects;
    drop policy if exists copies_update_prof on storage.objects;
    execute $p$
      create policy copies_insert_prof on storage.objects
        for insert to authenticated
        with check (bucket_id = 'copies' and public.is_prof())
    $p$;
    execute $p$
      create policy copies_update_prof on storage.objects
        for update to authenticated
        using (bucket_id = 'copies' and public.is_prof())
    $p$;
  end if;
end;
$$;
