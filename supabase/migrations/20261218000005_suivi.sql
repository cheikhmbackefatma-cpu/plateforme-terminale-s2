-- Étape 6 : grille de suivi et tableau de bord du prof.

-- Chapitres couverts par chaque évaluation publiée (filtre de la grille).
-- Le prof voit tout ; l'élève, les évaluations publiées de ses classes.
create or replace function public.evaluation_chapters()
returns table (evaluation_id uuid, chapter_id smallint)
language sql
stable
security definer
set search_path = public
as $$
  select distinct eq.evaluation_id, x.chapter_id
  from public.evaluation_questions eq
  join public.exercises x on x.id = eq.exercise_id
  join public.evaluations e on e.id = eq.evaluation_id
  where e.published_at is not null
    and (public.is_prof() or exists (
      select 1 from public.class_members m
      where m.class_id = e.class_id and m.student_id = auth.uid()
    ));
$$;

-- Moyenne de la classe par évaluation (notes finales seulement).
-- L'élève ne voit la moyenne qu'une fois l'évaluation fermée.
create or replace function public.evaluation_averages()
returns table (evaluation_id uuid, average numeric, graded int)
language sql
stable
security definer
set search_path = public
as $$
  select a.evaluation_id, round(avg(a.note20), 2), count(*)::int
  from public.attempts a
  join public.evaluations e on e.id = a.evaluation_id
  where a.note20 is not null
    and (public.is_prof() or (
      e.closes_at <= now() and exists (
        select 1 from public.class_members m
        where m.class_id = e.class_id and m.student_id = auth.uid()
      )))
  group by a.evaluation_id;
$$;

-- Taux de réussite par question d'une évaluation (prof uniquement).
create or replace function public.question_stats(p_evaluation_id uuid)
returns table (question_id uuid, exercise_id uuid, q_position int, type public.question_type,
               prompt text, points numeric, attempts int, answered int, correct int)
language plpgsql
stable
security definer
set search_path = public
as $$
#variable_conflict use_column
begin
  if not public.is_prof() then
    raise exception 'Réservé au professeur' using errcode = '42501';
  end if;
  return query
  select eq.question_id, eq.exercise_id, eq.position, q.type, q.prompt, eq.points,
         count(a.id)::int,
         count(a.id) filter (where a.responses ? (eq.question_id::text))::int,
         count(a.id) filter (
           where public.is_correct(q.type, k.answer, a.responses -> (eq.question_id::text))
         )::int
  from public.evaluation_questions eq
  join public.questions q on q.id = eq.question_id
  join public.question_keys k on k.question_id = eq.question_id
  left join public.attempts a on a.evaluation_id = eq.evaluation_id
  where eq.evaluation_id = p_evaluation_id
  group by eq.question_id, eq.exercise_id, eq.position, q.type, q.prompt, eq.points
  order by eq.position;
end;
$$;

revoke execute on function public.evaluation_chapters() from public;
revoke execute on function public.evaluation_averages() from public;
revoke execute on function public.question_stats(uuid) from public;
grant execute on function public.evaluation_chapters() to authenticated;
grant execute on function public.evaluation_averages() to authenticated;
grant execute on function public.question_stats(uuid) to authenticated;
