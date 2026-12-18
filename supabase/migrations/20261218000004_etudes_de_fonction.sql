-- Étape 5 : études de fonction — partie rédigée sur papier
--
-- Les résultats (limites, dérivée, signe, tableau, courbe) sont corrigés
-- automatiquement. Le raisonnement rédigé sur papier est photographié dans l'app,
-- converti en un PDF léger, envoyé à la synchronisation, puis corrigé par le prof
-- avec une grille de critères. Note finale = partie automatique + partie corrigée.

alter table public.evaluations
  add column paper_points numeric(5,2) not null default 0 check (paper_points >= 0),
  -- [{"id":"limites","label":"Justification des limites","points":2}, ...]
  add column rubric jsonb not null default '[]'::jsonb;

grant select (paper_points, rubric) on public.evaluations to authenticated;

create or replace view public.student_evaluations
with (security_invoker = true)
as
select e.id, e.class_id, e.title, e.kind, e.duration_minutes, e.opens_at, e.closes_at,
       e.shuffle, e.max_attempts, e.network_rule, e.package_size, e.published_at,
       e.paper_points
from public.evaluations e
where e.published_at is not null;

alter table public.attempts
  add column paper_status text not null default 'aucune'
    check (paper_status in ('aucune', 'attendue', 'recue', 'corrigee')),
  add column paper_path text,
  add column paper_pages int,
  add column paper_captured_at timestamptz,
  add column paper_delay_seconds int,           -- délai entre la fin et les photos
  add column paper_score numeric(6,2),
  add column paper_rubric jsonb,                -- {"limites": 1.5, ...}
  add column paper_annotations jsonb not null default '[]'::jsonb,  -- [{"page":1,"text":"..."}]
  add column paper_comment text,
  add column graded_at timestamptz;

create or replace function public.compute_note20(
  p_auto numeric, p_auto_total numeric, p_paper numeric, p_paper_total numeric
)
returns numeric
language sql
immutable
as $$
  select case
    when coalesce(p_auto_total, 0) + coalesce(p_paper_total, 0) <= 0 then 0
    else round((coalesce(p_auto, 0) + coalesce(p_paper, 0))
               / (coalesce(p_auto_total, 0) + coalesce(p_paper_total, 0)) * 80) / 4
  end;
$$;

-- Nouvelle version : une copie avec partie papier attend la correction du prof
-- (note finale vide en attendant).
create or replace function public.submit_attempt(p jsonb)
returns table (attempt_id uuid, note20 numeric, auto_score numeric, auto_total numeric)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_eval public.evaluations;
  v_id uuid := (p ->> 'id')::uuid;
  v_existing public.attempts;
  v_count int;
  v_score numeric := 0;
  v_total numeric := 0;
  v_note numeric;
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;

  select * into v_existing from public.attempts where id = v_id;
  if found then
    if v_existing.student_id <> auth.uid() then
      raise exception 'Copie invalide' using errcode = '42501';
    end if;
    return query select v_existing.id, v_existing.note20, v_existing.auto_score, v_existing.auto_total;
    return;
  end if;

  select * into v_eval from public.evaluations where id = (p ->> 'evaluation_id')::uuid;
  if not found or v_eval.published_at is null then
    raise exception 'Évaluation introuvable' using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from public.class_members
    where class_id = v_eval.class_id and student_id = auth.uid()
  ) then
    raise exception 'Vous n''êtes pas inscrit dans cette classe' using errcode = '42501';
  end if;

  select count(*) into v_count from public.attempts
  where evaluation_id = v_eval.id and student_id = auth.uid();
  if v_count >= v_eval.max_attempts then
    raise exception 'Nombre de tentatives atteint' using errcode = 'P0001';
  end if;

  select coalesce(sum(case when public.is_correct(q.type, k.answer, p -> 'responses' -> (eq.question_id::text))
                           then eq.points else 0 end), 0),
         coalesce(sum(eq.points), 0)
    into v_score, v_total
  from public.evaluation_questions eq
  join public.questions q on q.id = eq.question_id
  join public.question_keys k on k.question_id = eq.question_id
  where eq.evaluation_id = v_eval.id;

  v_note := case when v_eval.paper_points > 0 then null
                 else public.compute_note20(v_score, v_total, 0, 0) end;

  insert into public.attempts (id, evaluation_id, student_id, started_at, submitted_at,
                               elapsed_seconds, responses, incidents, submit_reason, late,
                               auto_score, auto_total, note20, paper_status)
  values (
    v_id, v_eval.id, auth.uid(),
    (p ->> 'started_at')::timestamptz,
    (p ->> 'submitted_at')::timestamptz,
    coalesce((p ->> 'elapsed_seconds')::int, 0),
    coalesce(p -> 'responses', '{}'::jsonb),
    coalesce(p -> 'incidents', '[]'::jsonb),
    coalesce(p ->> 'submit_reason', 'eleve'),
    (p ->> 'started_at')::timestamptz > v_eval.closes_at,
    v_score, v_total, v_note,
    case when v_eval.paper_points > 0 then 'attendue' else 'aucune' end
  );

  return query select v_id, v_note, v_score, v_total;
end;
$$;

-- L'élève déclare le PDF de sa copie, une fois envoyé dans le stockage.
create or replace function public.register_paper_copy(
  p_attempt_id uuid, p_path text, p_pages int, p_captured_at timestamptz, p_delay_seconds int
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.attempts
     set paper_path = p_path, paper_pages = p_pages, paper_captured_at = p_captured_at,
         paper_delay_seconds = p_delay_seconds,
         paper_status = case when paper_status = 'corrigee' then 'corrigee' else 'recue' end
   where id = p_attempt_id and student_id = auth.uid()
     and p_path like auth.uid()::text || '/%';
  if not found then
    raise exception 'Copie introuvable' using errcode = 'P0002';
  end if;
end;
$$;

-- Le prof corrige la partie papier avec la grille ; la note finale est recalculée.
create or replace function public.grade_paper(
  p_attempt_id uuid, p_rubric jsonb, p_annotations jsonb, p_comment text
)
returns numeric
language plpgsql
security definer
set search_path = public
as $$
declare
  v_attempt public.attempts;
  v_eval public.evaluations;
  v_score numeric := 0;
  v_crit jsonb;
  v_given numeric;
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  select * into v_attempt from public.attempts where id = p_attempt_id;
  if not found then
    raise exception 'Copie introuvable' using errcode = 'P0002';
  end if;
  select * into v_eval from public.evaluations where id = v_attempt.evaluation_id;

  -- Chaque critère est borné entre 0 et son barème.
  for v_crit in select * from jsonb_array_elements(v_eval.rubric) loop
    v_given := coalesce((p_rubric ->> (v_crit ->> 'id'))::numeric, 0);
    v_score := v_score + greatest(0, least(v_given, (v_crit ->> 'points')::numeric));
  end loop;
  v_score := least(v_score, v_eval.paper_points);

  update public.attempts
     set paper_score = v_score,
         paper_rubric = p_rubric,
         paper_annotations = coalesce(p_annotations, '[]'::jsonb),
         paper_comment = p_comment,
         paper_status = 'corrigee',
         graded_at = now(),
         note20 = public.compute_note20(auto_score, auto_total, v_score, v_eval.paper_points)
   where id = p_attempt_id;
  return (select note20 from public.attempts where id = p_attempt_id);
end;
$$;

revoke execute on function public.register_paper_copy(uuid, text, int, timestamptz, int) from public;
revoke execute on function public.grade_paper(uuid, jsonb, jsonb, text) from public;
grant execute on function public.register_paper_copy(uuid, text, int, timestamptz, int) to authenticated;
grant execute on function public.grade_paper(uuid, jsonb, jsonb, text) to authenticated;

-- Stockage des PDF : chaque élève dépose dans son dossier, le prof lit tout.
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('copies', 'copies', false, 5242880, array['application/pdf'])
    on conflict (id) do nothing;

    execute $p$
      create policy copies_insert_own on storage.objects
        for insert to authenticated
        with check (bucket_id = 'copies' and (storage.foldername(name))[1] = auth.uid()::text)
    $p$;
    execute $p$
      create policy copies_update_own on storage.objects
        for update to authenticated
        using (bucket_id = 'copies' and (storage.foldername(name))[1] = auth.uid()::text)
    $p$;
    execute $p$
      create policy copies_read on storage.objects
        for select to authenticated
        using (bucket_id = 'copies'
               and ((storage.foldername(name))[1] = auth.uid()::text or public.is_prof()))
    $p$;
    execute $p$
      create policy copies_delete_prof on storage.objects
        for delete to authenticated
        using (bucket_id = 'copies' and public.is_prof())
    $p$;
  end if;
end;
$$;
