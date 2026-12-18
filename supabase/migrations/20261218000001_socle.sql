-- Étape 1 : socle (profils, rôles, classes)
-- Les élèves ne créent pas leur compte : le prof les ajoute (fonction admin-users).
-- Dans Supabase, désactiver « Allow new users to sign up ».
-- À exécuter dans Supabase (SQL Editor) ou avec `supabase db push`.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Profils et rôles
-- ---------------------------------------------------------------------------
create type public.user_role as enum ('eleve', 'prof');

create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  role        public.user_role not null default 'eleve',
  full_name   text not null check (char_length(full_name) between 2 and 120),
  phone       text unique,          -- format 221XXXXXXXXX, null si inscription par e-mail
  email       text,                 -- e-mail réel, null si inscription par téléphone
  must_change_password boolean not null default false,  -- mot de passe provisoire donné par le prof
  created_at  timestamptz not null default now()
);

comment on table public.profiles is
  'Un profil par compte. Le rôle prof ne peut être attribué que par SQL (voir README).';

-- Vrai si l'utilisateur connecté est le prof-administrateur.
create or replace function public.is_prof()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role = 'prof'
  );
$$;

-- Création automatique du profil à l'inscription. Le rôle est toujours « eleve » :
-- un élève ne peut pas se déclarer prof en trafiquant les métadonnées.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text := nullif(new.raw_user_meta_data ->> 'phone', '');
begin
  insert into public.profiles (id, role, full_name, phone, email, must_change_password)
  values (
    new.id,
    'eleve',
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'Élève'),
    v_phone,
    case when v_phone is null then new.email else null end,
    coalesce((new.raw_user_meta_data ->> 'must_change_password')::boolean, false)
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Appelée par l'app quand l'élève a remplacé son mot de passe provisoire.
create or replace function public.password_changed()
returns void
language sql
security definer
set search_path = public
as $$
  update public.profiles set must_change_password = false where id = auth.uid();
$$;

revoke execute on function public.password_changed() from public;
grant execute on function public.password_changed() to authenticated;

-- ---------------------------------------------------------------------------
-- Classes et rattachement des élèves
-- ---------------------------------------------------------------------------

create table public.classes (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(name) between 1 and 80),
  school_year  text not null default (
    case when extract(month from now()) >= 9
      then extract(year from now())::int || '-' || (extract(year from now())::int + 1)
      else (extract(year from now())::int - 1) || '-' || extract(year from now())::int
    end
  ),
  created_at   timestamptz not null default now()
);

create table public.class_members (
  class_id    uuid not null references public.classes (id) on delete cascade,
  student_id  uuid not null references public.profiles (id) on delete cascade,
  joined_at   timestamptz not null default now(),
  primary key (class_id, student_id)
);

create index class_members_student_idx on public.class_members (student_id);

-- ---------------------------------------------------------------------------
-- Sécurité : règles d'accès par ligne (RLS)
-- ---------------------------------------------------------------------------
alter table public.profiles      enable row level security;
alter table public.classes       enable row level security;
alter table public.class_members enable row level security;

-- Profils : chacun voit le sien, le prof voit tout.
create policy profiles_select on public.profiles
  for select using (id = auth.uid() or public.is_prof());

-- Un élève ne peut modifier que son nom (privilèges de colonnes ci-dessous).
create policy profiles_update_self on public.profiles
  for update using (id = auth.uid()) with check (id = auth.uid());

create policy profiles_update_prof on public.profiles
  for update using (public.is_prof()) with check (true);

revoke update on public.profiles from authenticated, anon;
grant update (full_name) on public.profiles to authenticated;

-- Classes : l'élève voit ses classes, le prof gère tout.
create policy classes_select on public.classes
  for select using (
    public.is_prof()
    or exists (
      select 1 from public.class_members m
      where m.class_id = classes.id and m.student_id = auth.uid()
    )
  );

create policy classes_write_prof on public.classes
  for all using (public.is_prof()) with check (public.is_prof());

-- Membres : l'élève voit ses rattachements, le prof gère tout.
create policy members_select on public.class_members
  for select using (student_id = auth.uid() or public.is_prof());

create policy members_write_prof on public.class_members
  for all using (public.is_prof()) with check (public.is_prof());

-- Vue pratique pour le prof : élèves avec leurs classes.
create or replace view public.students_overview
with (security_invoker = true)
as
select
  p.id,
  p.full_name,
  p.phone,
  p.email,
  p.created_at,
  m.class_id,
  c.name as class_name
from public.profiles p
left join public.class_members m on m.student_id = p.id
left join public.classes c on c.id = m.class_id
where p.role = 'eleve';
