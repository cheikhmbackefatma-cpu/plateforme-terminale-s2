-- Retirer une évaluation déjà publiée, sans rien supprimer.
--
-- * withdraw_evaluation : l'évaluation n'est plus proposée aux élèves qui ne l'ont
--   pas faite. Ceux qui ont déjà rendu une copie gardent leur note et leur corrigé.
-- * L'évaluation garde sa date de publication : submit_attempt accepte donc encore
--   les copies commencées hors ligne avant le retrait. Aucune copie n'est perdue,
--   et la grille de suivi ne change pas.
-- * restore_evaluation : le prof la remet en publication.
--
-- Ce fichier peut être exécuté plusieurs fois sans risque.

alter table public.evaluations
  add column if not exists withdrawn_at timestamptz;

grant select (withdrawn_at) on public.evaluations to authenticated;

-- La vue student_evaluations suit cette règle (security_invoker) : les anciennes
-- versions de l'app élève en profitent sans mise à jour.
drop policy if exists evaluations_student on public.evaluations;
create policy evaluations_student on public.evaluations
  for select using (
    published_at is not null
    and exists (
      select 1 from public.class_members m
      where m.class_id = evaluations.class_id and m.student_id = auth.uid()
    )
    and (
      withdrawn_at is null
      or exists (
        select 1 from public.attempts a
        where a.evaluation_id = evaluations.id and a.student_id = auth.uid()
      )
    )
  );

create or replace function public.withdraw_evaluation(p_evaluation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  update public.evaluations
     set withdrawn_at = coalesce(withdrawn_at, now())
   where id = p_evaluation_id and published_at is not null;
  if not found then
    raise exception 'Cette évaluation n''est pas publiée' using errcode = 'P0001';
  end if;
end;
$$;

create or replace function public.restore_evaluation(p_evaluation_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  update public.evaluations
     set withdrawn_at = null
   where id = p_evaluation_id and published_at is not null;
  if not found then
    raise exception 'Cette évaluation n''est pas publiée' using errcode = 'P0001';
  end if;
end;
$$;

-- Publier à nouveau le sujet (aucune copie reçue) met aussi fin au retrait.
create or replace function public.publish_evaluation(
  p_evaluation_id uuid,
  p_questions jsonb,      -- [{"question_id","exercise_id","points"}] dans l'ordre
  p_package text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_q jsonb;
  v_pos int := 0;
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  if exists (select 1 from public.attempts where evaluation_id = p_evaluation_id) then
    raise exception 'Des copies ont déjà été reçues : les questions ne peuvent plus changer'
      using errcode = 'P0001';
  end if;
  delete from public.evaluation_questions where evaluation_id = p_evaluation_id;
  for v_q in select * from jsonb_array_elements(p_questions) loop
    v_pos := v_pos + 1;
    insert into public.evaluation_questions (evaluation_id, question_id, exercise_id, position, points)
    values (p_evaluation_id, (v_q ->> 'question_id')::uuid, (v_q ->> 'exercise_id')::uuid,
            v_pos, (v_q ->> 'points')::numeric);
  end loop;
  update public.evaluations
     set package = p_package, package_size = length(p_package), published_at = now(),
         withdrawn_at = null
   where id = p_evaluation_id;
end;
$$;

revoke execute on function public.withdraw_evaluation(uuid) from public;
revoke execute on function public.restore_evaluation(uuid) from public;
grant execute on function public.withdraw_evaluation(uuid) to authenticated, service_role;
grant execute on function public.restore_evaluation(uuid) to authenticated, service_role;

-- L'API voit la nouvelle colonne et les nouvelles fonctions tout de suite.
notify pgrst, 'reload schema';
