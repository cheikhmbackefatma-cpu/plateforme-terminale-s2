-- Étape 3 : évaluations hors ligne, copies, notation sur le serveur
--
-- Principe :
--   * Le prof compose une évaluation et choisit sa clé d'accès. Son app chiffre les
--     énoncés (AES-GCM, clé dérivée de la clé d'accès) : c'est le « paquet ».
--   * L'élève télécharge le paquet. Il ne contient AUCUNE bonne réponse.
--   * Hors ligne, la clé d'accès déchiffre le paquet sur l'appareil.
--   * Au retour du réseau, la copie est envoyée (submit_attempt). L'identifiant de
--     copie est créé sur l'appareil : un renvoi ne crée jamais de doublon.
--   * Le serveur note la copie avec les corrigés, qui ne quittent jamais le serveur
--     avant la fermeture de l'évaluation.

create type public.network_rule as enum ('signaler', 'suspendre', 'soumettre');

create table public.evaluations (
  id                uuid primary key default gen_random_uuid(),
  class_id          uuid not null references public.classes (id) on delete cascade,
  title             text not null check (char_length(title) between 1 and 200),
  kind              text not null default 'evaluation' check (kind in ('evaluation', 'epreuve_blanche')),
  duration_minutes  int not null check (duration_minutes between 5 and 600),
  opens_at          timestamptz not null,
  closes_at         timestamptz not null,
  shuffle           boolean not null default true,
  max_attempts      int not null default 1 check (max_attempts between 1 and 10),
  network_rule      public.network_rule not null default 'soumettre',
  access_code       text not null check (char_length(access_code) between 6 and 32),
  package           text,          -- paquet chiffré (JSON base64), null tant que non publiée
  package_size      int,
  published_at      timestamptz,
  created_at        timestamptz not null default now(),
  check (closes_at > opens_at)
);

create index evaluations_class_idx on public.evaluations (class_id, opens_at);

create table public.evaluation_questions (
  evaluation_id  uuid not null references public.evaluations (id) on delete cascade,
  question_id    uuid not null references public.questions (id) on delete restrict,
  exercise_id    uuid not null references public.exercises (id) on delete restrict,
  position       int not null,
  points         numeric(5,2) not null,
  primary key (evaluation_id, question_id)
);

create table public.attempts (
  id              uuid primary key,                      -- créé sur l'appareil
  evaluation_id   uuid not null references public.evaluations (id) on delete cascade,
  student_id      uuid not null references public.profiles (id) on delete cascade,
  started_at      timestamptz not null,                  -- horloge de l'appareil
  submitted_at    timestamptz not null,
  elapsed_seconds int not null default 0,                -- temps mesuré par l'app
  received_at     timestamptz not null default now(),
  responses       jsonb not null default '{}'::jsonb,    -- {question_id: réponse}
  incidents       jsonb not null default '[]'::jsonb,    -- étape 4
  submit_reason   text not null default 'eleve',         -- eleve | temps | incident
  late            boolean not null default false,
  auto_score      numeric(6,2),
  auto_total      numeric(6,2),
  note20          numeric(5,2)
);

create index attempts_eval_idx on public.attempts (evaluation_id, student_id);

-- Un exercice utilisé dans une évaluation ne peut plus être modifié (copies à noter).
create or replace function public.protect_used_questions()
returns trigger
language plpgsql
as $$
begin
  if exists (select 1 from public.evaluation_questions where question_id = old.id) then
    raise exception 'Cet exercice est utilisé dans une évaluation : il ne peut plus être modifié.'
      using errcode = 'P0001';
  end if;
  return old;
end;
$$;

create trigger questions_protect_used
  before delete on public.questions
  for each row execute function public.protect_used_questions();

-- ---------------------------------------------------------------------------
-- Notation (mêmes règles que lib/domain/grading.dart)
-- ---------------------------------------------------------------------------
create or replace function public.parse_number(p text)
returns numeric
language plpgsql
immutable
as $$
declare
  s text := replace(replace(regexp_replace(coalesce(p, ''), '\s', '', 'g'), ',', '.'), '−', '-');
  m text[];
begin
  if s = '' then return null; end if;
  m := regexp_match(s, '^(-?\d+(?:\.\d+)?)/(-?\d+(?:\.\d+)?)$');
  if m is not null then
    if m[2]::numeric = 0 then return null; end if;
    return m[1]::numeric / m[2]::numeric;
  end if;
  if s ~ '^[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?$' then
    return s::numeric;
  end if;
  return null;
end;
$$;

create or replace function public.normalize_short_answer(p text)
returns text
language plpgsql
immutable
as $$
declare
  s text := lower(btrim(coalesce(p, '')));
  prev text;
begin
  s := replace(s, '$', '');
  s := replace(replace(s, '\left', ''), '\right', '');
  s := replace(replace(replace(s, '\times', '*'), '×', '*'), '\cdot', '*');
  loop
    prev := s;
    s := regexp_replace(s, '\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}', '(\1)/(\2)');
    exit when s = prev;
  end loop;
  s := replace(s, '\infty', '∞');
  s := regexp_replace(s, '\\([a-z]+)', '\1', 'g');
  s := regexp_replace(s, '[{}]', '', 'g');
  s := replace(replace(s, '−', '-'), ',', '.');
  s := regexp_replace(s, '\s+', '', 'g');
  s := regexp_replace(s, '(ln|log|exp|sin|cos|tan|sqrt)\(([a-z0-9.]+)\)', '\1\2', 'g');
  s := regexp_replace(s, '\(([a-z0-9.]+)\)', '\1', 'g');
  s := regexp_replace(s, '\.$', '');
  return s;
end;
$$;

create or replace function public.is_correct(p_type public.question_type, p_key jsonb, p_response jsonb)
returns boolean
language plpgsql
immutable
as $$
declare
  v numeric;
  given text;
begin
  if p_response is null or p_response = 'null'::jsonb then return false; end if;
  case p_type
    when 'qcm', 'choix_image' then
      if jsonb_typeof(p_response) <> 'array' then return false; end if;
      return (select coalesce(array_agg(x order by x), '{}') from jsonb_array_elements_text(p_response) x)
           = (select coalesce(array_agg(x order by x), '{}') from jsonb_array_elements_text(p_key -> 'choices') x)
         and jsonb_array_length(p_key -> 'choices') > 0;
    when 'vrai_faux' then
      return jsonb_typeof(p_response) = 'boolean' and p_response = p_key -> 'value';
    when 'numerique' then
      if jsonb_typeof(p_response) <> 'string' then return false; end if;
      v := public.parse_number(p_response #>> '{}');
      if v is null or p_key -> 'value' is null or p_key -> 'value' = 'null'::jsonb then return false; end if;
      return abs(v - (p_key ->> 'value')::numeric)
             <= coalesce((p_key ->> 'tolerance')::numeric, 0) + 0.000000001;
    when 'courte' then
      if jsonb_typeof(p_response) <> 'string' then return false; end if;
      given := public.normalize_short_answer(p_response #>> '{}');
      return given <> '' and exists (
        select 1 from jsonb_array_elements_text(p_key -> 'accepted') a
        where public.normalize_short_answer(a) = given
      );
  end case;
  return false;
end;
$$;

-- ---------------------------------------------------------------------------
-- Fonctions appelées par l'app
-- ---------------------------------------------------------------------------

-- Le prof publie l'évaluation : liste des questions et paquet chiffré.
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
     set package = p_package, package_size = length(p_package), published_at = now()
   where id = p_evaluation_id;
end;
$$;

-- Envoi d'une copie (idempotent). Retourne la note.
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
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;

  -- Renvoi d'une copie déjà reçue : on renvoie simplement le résultat.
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

  insert into public.attempts (id, evaluation_id, student_id, started_at, submitted_at,
                               elapsed_seconds, responses, incidents, submit_reason, late,
                               auto_score, auto_total, note20)
  values (
    v_id, v_eval.id, auth.uid(),
    (p ->> 'started_at')::timestamptz,
    (p ->> 'submitted_at')::timestamptz,
    coalesce((p ->> 'elapsed_seconds')::int, 0),
    coalesce(p -> 'responses', '{}'::jsonb),
    coalesce(p -> 'incidents', '[]'::jsonb),
    coalesce(p ->> 'submit_reason', 'eleve'),
    (p ->> 'started_at')::timestamptz > v_eval.closes_at,
    v_score, v_total,
    case when v_total > 0 then round(v_score / v_total * 80) / 4 else 0 end
  );

  return query select v_id, case when v_total > 0 then round(v_score / v_total * 80) / 4 else 0 end,
                      v_score, v_total;
end;
$$;

-- Corrigé d'une copie : seulement après la fermeture de l'évaluation (ou pour le prof).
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

revoke execute on function public.publish_evaluation(uuid, jsonb, text) from public;
revoke execute on function public.submit_attempt(jsonb) from public;
revoke execute on function public.attempt_correction(uuid) from public;
grant execute on function public.publish_evaluation(uuid, jsonb, text) to authenticated;
grant execute on function public.submit_attempt(jsonb) to authenticated;
grant execute on function public.attempt_correction(uuid) to authenticated;

-- Liste des évaluations pour l'élève, sans la clé d'accès.
create or replace view public.student_evaluations
with (security_invoker = true)
as
select e.id, e.class_id, e.title, e.kind, e.duration_minutes, e.opens_at, e.closes_at,
       e.shuffle, e.max_attempts, e.network_rule, e.package_size, e.published_at
from public.evaluations e
where e.published_at is not null;

-- ---------------------------------------------------------------------------
-- Règles d'accès
-- ---------------------------------------------------------------------------
alter table public.evaluations          enable row level security;
alter table public.evaluation_questions enable row level security;
alter table public.attempts             enable row level security;

-- Prof : tout. Élève : les évaluations publiées de ses classes (le paquet chiffré,
-- jamais la clé d'accès, grâce aux privilèges de colonnes ci-dessous).
create policy evaluations_prof on public.evaluations
  for all using (public.is_prof()) with check (public.is_prof());
create policy evaluations_student on public.evaluations
  for select using (
    published_at is not null and exists (
      select 1 from public.class_members m
      where m.class_id = evaluations.class_id and m.student_id = auth.uid()
    )
  );

revoke select on public.evaluations from authenticated, anon;
grant select (id, class_id, title, kind, duration_minutes, opens_at, closes_at, shuffle,
              max_attempts, network_rule, package, package_size, published_at, created_at)
  on public.evaluations to authenticated;

-- Le prof lit la clé d'accès par une fonction dédiée.
create or replace function public.evaluation_access_code(p_evaluation_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select access_code from public.evaluations
  where id = p_evaluation_id and public.is_prof();
$$;
revoke execute on function public.evaluation_access_code(uuid) from public;
grant execute on function public.evaluation_access_code(uuid) to authenticated;

create policy eval_questions_prof on public.evaluation_questions
  for all using (public.is_prof()) with check (public.is_prof());

-- Copies : l'élève lit les siennes (note), le prof toutes. Écriture par submit_attempt.
create policy attempts_read on public.attempts
  for select using (student_id = auth.uid() or public.is_prof());
create policy attempts_prof on public.attempts
  for delete using (public.is_prof());
