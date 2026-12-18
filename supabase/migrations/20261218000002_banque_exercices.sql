-- Étape 2 : banque d'exercices (chapitres, exercices, questions, corrigés)
--
-- Sécurité : les bonnes réponses et les corrigés sont dans une table à part
-- (question_keys). Un élève ne les lit que pour les exercices d'entraînement publiés.
-- Pour les évaluations notées, ils restent sur le serveur (notation à l'étape 3).

-- ---------------------------------------------------------------------------
-- Chapitres du programme de maths de Terminale S2 (Sénégal)
-- ---------------------------------------------------------------------------
create table public.chapters (
  id        smallint primary key,
  position  smallint not null unique,
  title     text not null unique
);

insert into public.chapters (id, position, title) values
  (1,  1,  'Limites et continuité'),
  (2,  2,  'Dérivabilité'),
  (3,  3,  'Étude de fonctions'),
  (4,  4,  'Fonctions logarithmes'),
  (5,  5,  'Fonctions exponentielles'),
  (6,  6,  'Suites numériques'),
  (7,  7,  'Primitives'),
  (8,  8,  'Calcul intégral'),
  (9,  9,  'Équations différentielles'),
  (10, 10, 'Nombres complexes'),
  (11, 11, 'Statistiques à deux variables'),
  (12, 12, 'Dénombrement et probabilités');

-- ---------------------------------------------------------------------------
-- Exercices et questions
-- ---------------------------------------------------------------------------
create type public.exercise_status as enum ('brouillon', 'publie');
create type public.exercise_source as enum ('manuel', 'ia');
create type public.question_type as enum
  ('qcm', 'vrai_faux', 'numerique', 'courte', 'choix_image');

create table public.exercises (
  id          uuid primary key default gen_random_uuid(),
  chapter_id  smallint not null references public.chapters (id),
  title       text not null check (char_length(title) between 1 and 200),
  statement   text not null default '',          -- texte avec formules $...$ / $$...$$
  images      text[] not null default '{}',      -- chemins dans le bucket exercise-images
  difficulty  smallint not null default 2 check (difficulty between 1 and 3),
  status      public.exercise_status not null default 'brouillon',
  source      public.exercise_source not null default 'manuel',
  practice    boolean not null default true,     -- visible en entraînement libre
  published_at timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index exercises_chapter_idx on public.exercises (chapter_id, status);

create table public.questions (
  id           uuid primary key default gen_random_uuid(),
  exercise_id  uuid not null references public.exercises (id) on delete cascade,
  position     smallint not null,
  type         public.question_type not null,
  prompt       text not null,
  -- QCM / choix d'image : [{"id":"a","text":"...","image":"chemin"}]
  choices      jsonb not null default '[]'::jsonb,
  unit         text,                               -- unité attendue (numérique)
  points       numeric(5,2) not null default 1 check (points > 0),
  unique (exercise_id, position)
);

-- Corrigé et bonne réponse, séparés des énoncés.
--   qcm / choix_image : {"choices": ["a","c"]}
--   vrai_faux         : {"value": true}
--   numerique         : {"value": 2.5, "tolerance": 0.01}
--   courte            : {"accepted": ["ln 2", "ln(2)"]}
create table public.question_keys (
  question_id  uuid primary key references public.questions (id) on delete cascade,
  answer       jsonb not null,
  explanation  text not null default ''
);

-- Une question publiée doit avoir sa bonne réponse.
create or replace function public.check_publishable()
returns trigger
language plpgsql
as $$
begin
  if new.status = 'publie' then
    if not exists (select 1 from public.questions where exercise_id = new.id) then
      raise exception 'Un exercice publié doit contenir au moins une question';
    end if;
    if exists (
      select 1 from public.questions q
      left join public.question_keys k on k.question_id = q.id
      where q.exercise_id = new.id and k.question_id is null
    ) then
      raise exception 'Chaque question doit avoir sa bonne réponse avant publication';
    end if;
    if old.status is distinct from 'publie' then
      new.published_at := now();
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

create trigger exercises_publish_check
  before insert or update on public.exercises
  for each row execute function public.check_publishable();

-- Enregistre un exercice complet (énoncé + questions + corrigés) en une transaction.
-- p_exercise : {"id"?, "chapter_id", "title", "statement", "images", "difficulty",
--               "source", "practice", "status",
--               "questions": [{"type","prompt","choices","unit","points","answer","explanation"}]}
create or replace function public.save_exercise(p_exercise jsonb)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid := nullif(p_exercise ->> 'id', '')::uuid;
  v_status public.exercise_status := coalesce(p_exercise ->> 'status', 'brouillon')::public.exercise_status;
  v_q jsonb;
  v_qid uuid;
  v_pos int := 0;
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;

  if v_id is null then
    insert into public.exercises (chapter_id, title, statement, images, difficulty, source, practice)
    values (
      (p_exercise ->> 'chapter_id')::smallint,
      p_exercise ->> 'title',
      coalesce(p_exercise ->> 'statement', ''),
      coalesce(array(select jsonb_array_elements_text(p_exercise -> 'images')), '{}'),
      coalesce((p_exercise ->> 'difficulty')::smallint, 2),
      coalesce(p_exercise ->> 'source', 'manuel')::public.exercise_source,
      coalesce((p_exercise ->> 'practice')::boolean, true)
    )
    returning id into v_id;
  else
    update public.exercises set
      chapter_id = (p_exercise ->> 'chapter_id')::smallint,
      title      = p_exercise ->> 'title',
      statement  = coalesce(p_exercise ->> 'statement', ''),
      images     = coalesce(array(select jsonb_array_elements_text(p_exercise -> 'images')), '{}'),
      difficulty = coalesce((p_exercise ->> 'difficulty')::smallint, 2),
      practice   = coalesce((p_exercise ->> 'practice')::boolean, true),
      status     = 'brouillon'
    where id = v_id;
    if not found then
      raise exception 'Exercice introuvable' using errcode = 'P0002';
    end if;
    delete from public.questions where exercise_id = v_id;
  end if;

  for v_q in select * from jsonb_array_elements(coalesce(p_exercise -> 'questions', '[]'::jsonb))
  loop
    v_pos := v_pos + 1;
    insert into public.questions (exercise_id, position, type, prompt, choices, unit, points)
    values (
      v_id, v_pos,
      (v_q ->> 'type')::public.question_type,
      v_q ->> 'prompt',
      coalesce(v_q -> 'choices', '[]'::jsonb),
      nullif(v_q ->> 'unit', ''),
      coalesce((v_q ->> 'points')::numeric, 1)
    )
    returning id into v_qid;

    if v_q -> 'answer' is not null and v_q -> 'answer' <> 'null'::jsonb then
      insert into public.question_keys (question_id, answer, explanation)
      values (v_qid, v_q -> 'answer', coalesce(v_q ->> 'explanation', ''));
    end if;
  end loop;

  -- Publication en dernier : le déclencheur vérifie questions et corrigés.
  if v_status = 'publie' then
    update public.exercises set status = 'publie' where id = v_id;
  end if;

  return v_id;
end;
$$;

revoke execute on function public.save_exercise(jsonb) from public;
grant execute on function public.save_exercise(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- Règles d'accès
-- ---------------------------------------------------------------------------
alter table public.chapters      enable row level security;
alter table public.exercises     enable row level security;
alter table public.questions     enable row level security;
alter table public.question_keys enable row level security;

create policy chapters_read on public.chapters
  for select using (auth.uid() is not null);

-- Élève : exercices d'entraînement publiés seulement. Prof : tout.
create policy exercises_read on public.exercises
  for select using (public.is_prof() or (status = 'publie' and practice));
create policy exercises_write on public.exercises
  for all using (public.is_prof()) with check (public.is_prof());

create policy questions_read on public.questions
  for select using (
    public.is_prof() or exists (
      select 1 from public.exercises e
      where e.id = questions.exercise_id and e.status = 'publie' and e.practice
    )
  );
create policy questions_write on public.questions
  for all using (public.is_prof()) with check (public.is_prof());

-- Corrigés : élève seulement pour l'entraînement libre (correction immédiate).
create policy keys_read on public.question_keys
  for select using (
    public.is_prof() or exists (
      select 1 from public.questions q
      join public.exercises e on e.id = q.exercise_id
      where q.id = question_keys.question_id and e.status = 'publie' and e.practice
    )
  );
create policy keys_write on public.question_keys
  for all using (public.is_prof()) with check (public.is_prof());

-- ---------------------------------------------------------------------------
-- Images des énoncés (figures, courbes, tableaux de variations)
-- ---------------------------------------------------------------------------
-- Le bloc suivant ne s'exécute que sur Supabase (schéma storage présent).
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('exercise-images', 'exercise-images', false, 1048576,
            array['image/png', 'image/jpeg', 'image/webp'])
    on conflict (id) do nothing;

    execute $p$
      create policy exercise_images_read on storage.objects
        for select to authenticated using (bucket_id = 'exercise-images')
    $p$;
    execute $p$
      create policy exercise_images_write on storage.objects
        for all to authenticated
        using (bucket_id = 'exercise-images' and public.is_prof())
        with check (bucket_id = 'exercise-images' and public.is_prof())
    $p$;
  end if;
end;
$$;
