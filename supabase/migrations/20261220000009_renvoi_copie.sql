-- Copie rendue par erreur : le prof la renvoie à l'élève, qui reprend son devoir.
--
-- * reopen_attempt : le prof rouvre la copie et choisit le temps accordé.
--   La note est retirée jusqu'au nouvel envoi ; le corrigé est caché à l'élève.
-- * L'app de l'élève voit la copie renvoyée (en ligne), puis l'élève reprend
--   hors ligne avec la clé d'accès, ses réponses déjà données et le temps accordé.
-- * submit_attempt accepte le nouvel envoi de la même copie (même identifiant)
--   et la renote sur le serveur. Un ancien envoi en retard est ignoré grâce au
--   numéro de renvoi (reopen_round).
-- * cancel_reopen : le prof annule un renvoi fait par erreur (note rétablie).

alter table public.attempts
  add column if not exists reopen_count int not null default 0,
  add column if not exists reopen_open boolean not null default false,
  add column if not exists reopened_at timestamptz,
  add column if not exists reopen_minutes int;

-- Note finale d'une copie avec un score automatique donné.
create or replace function public.attempt_final_note(p_attempt public.attempts, p_auto numeric, p_total numeric)
returns numeric
language sql
stable
set search_path = public
as $$
  select case
    when e.paper_points > 0 and p_attempt.paper_status <> 'corrigee' then null
    when e.paper_points > 0 then public.compute_note20(p_auto, p_total, p_attempt.paper_score, e.paper_points)
    else public.compute_note20(p_auto, p_total, 0, 0)
  end
  from public.evaluations e where e.id = p_attempt.evaluation_id;
$$;

create or replace function public.reopen_attempt(p_attempt_id uuid, p_minutes int)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  if p_minutes is null or p_minutes < 1 or p_minutes > 600 then
    raise exception 'Temps accordé invalide (entre 1 et 600 minutes)' using errcode = '22023';
  end if;
  update public.attempts
     set reopen_open = true,
         reopen_count = reopen_count + 1,
         reopened_at = now(),
         reopen_minutes = p_minutes,
         note20 = null
   where id = p_attempt_id and not reopen_open;
  if not found then
    raise exception 'Copie introuvable ou déjà renvoyée' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.cancel_reopen(p_attempt_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v public.attempts;
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  select * into v from public.attempts where id = p_attempt_id and reopen_open;
  if not found then
    raise exception 'Cette copie n''est pas renvoyée' using errcode = 'P0002';
  end if;
  update public.attempts
     set reopen_open = false,
         note20 = public.attempt_final_note(v, v.auto_score, v.auto_total)
   where id = p_attempt_id;
end;
$$;

-- Envoi d'une copie (idempotent), avec le nouvel envoi d'une copie renvoyée.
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
    -- Copie renvoyée par le prof, et cet envoi est bien celui de la reprise.
    if v_existing.reopen_open
       and coalesce((p ->> 'reopen_round')::int, 0) = v_existing.reopen_count then
      select coalesce(sum(case when public.is_correct(q.type, k.answer, p -> 'responses' -> (eq.question_id::text))
                               then eq.points else 0 end), 0),
             coalesce(sum(eq.points), 0)
        into v_score, v_total
      from public.evaluation_questions eq
      join public.questions q on q.id = eq.question_id
      join public.question_keys k on k.question_id = eq.question_id
      where eq.evaluation_id = v_existing.evaluation_id;

      v_note := public.attempt_final_note(v_existing, v_score, v_total);

      update public.attempts a
         set responses = coalesce(p -> 'responses', '{}'::jsonb),
             incidents = coalesce(p -> 'incidents', a.incidents),
             submitted_at = coalesce((p ->> 'submitted_at')::timestamptz, now()),
             elapsed_seconds = coalesce((p ->> 'elapsed_seconds')::int, a.elapsed_seconds),
             submit_reason = coalesce(p ->> 'submit_reason', 'eleve'),
             received_at = now(),
             auto_score = v_score,
             auto_total = v_total,
             note20 = v_note,
             reopen_open = false
       where a.id = v_id;
      return query select v_id, v_note, v_score, v_total;
      return;
    end if;
    -- Renvoi d'une copie déjà reçue : on renvoie simplement le résultat.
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

-- Corrigé : caché à l'élève tant que sa copie renvoyée n'est pas rendue à nouveau.
create or replace function public.attempt_correction(p_attempt_id uuid)
returns table (question_id uuid, exercise_id uuid, q_position int, points numeric,
               type public.question_type, prompt text, choices jsonb,
               answer jsonb, explanation text, response jsonb, correct boolean)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_attempt public.attempts;
  v_eval public.evaluations;
begin
  select * into v_attempt from public.attempts where id = p_attempt_id;
  if not found or (v_attempt.student_id <> auth.uid() and not public.is_prof()) then
    raise exception 'Copie introuvable' using errcode = 'P0002';
  end if;
  if v_attempt.reopen_open and not public.is_prof() then
    raise exception 'Votre copie vous a été renvoyée : le corrigé sera disponible après le nouvel envoi'
      using errcode = 'P0001';
  end if;
  select * into v_eval from public.evaluations where id = v_attempt.evaluation_id;
  if now() < v_eval.closes_at and not public.is_prof() then
    raise exception 'Le corrigé sera disponible après la fermeture de l''évaluation'
      using errcode = 'P0001';
  end if;
  return query
  select eq.question_id, eq.exercise_id, eq.position, eq.points, q.type, q.prompt, q.choices,
         k.answer, k.explanation, v_attempt.responses -> (eq.question_id::text),
         public.is_correct(q.type, k.answer, v_attempt.responses -> (eq.question_id::text))
  from public.evaluation_questions eq
  join public.questions q on q.id = eq.question_id
  join public.question_keys k on k.question_id = eq.question_id
  where eq.evaluation_id = v_eval.id
  order by eq.position;
end;
$$;

revoke execute on function public.attempt_final_note(public.attempts, numeric, numeric) from public;
revoke execute on function public.reopen_attempt(uuid, int) from public;
revoke execute on function public.cancel_reopen(uuid) from public;
grant execute on function public.reopen_attempt(uuid, int) to authenticated, service_role;
grant execute on function public.cancel_reopen(uuid) to authenticated, service_role;
grant execute on function public.submit_attempt(jsonb) to authenticated, service_role;
grant execute on function public.attempt_correction(uuid) to authenticated, service_role;
