-- Exercices déposés en PDF : un exercice peut être publié SANS question
-- s'il a un énoncé en pages (images). L'élève le lit dans l'application et
-- rédige sur papier (copie photographiée ou PDF, corrigée par le prof).

create or replace function public.check_publishable()
returns trigger
language plpgsql
as $$
begin
  if new.status = 'publie' then
    if not exists (select 1 from public.questions where exercise_id = new.id)
       and coalesce(cardinality(new.images), 0) = 0 then
      raise exception 'Un exercice publié doit contenir au moins une question ou un énoncé PDF';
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

-- Archivage des exercices déjà traités : ils sortent de la banque (onglet
-- « Archivés ») et de l'entraînement libre des élèves, sans être supprimés.
-- Les évaluations et copies qui les utilisent ne changent pas.
alter table public.exercises
  add column if not exists archived boolean not null default false;

drop policy if exists exercises_read on public.exercises;
create policy exercises_read on public.exercises
  for select using (
    public.is_prof() or (status = 'publie' and practice and not archived)
  );
