-- Étape 1 : socle (profils, rôles, classes, codes d'invitation)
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
  insert into public.profiles (id, role, full_name, phone, email)
  values (
    new.id,
    'eleve',
    coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), 'Élève'),
    v_phone,
    case when v_phone is null then new.email else null end
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Classes et rattachement par code d'invitation
-- ---------------------------------------------------------------------------

-- Code de 6 caractères sans caractères ambigus (pas de 0/O, 1/I/L).
create or replace function public.generate_invite_code()
returns text
language plpgsql
volatile
as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  code text;
  i int;
begin
  loop
    code := '';
    for i in 1..6 loop
      code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.classes where invite_code = code);
  end loop;
  return code;
end;
$$;

create table public.classes (
  id           uuid primary key default gen_random_uuid(),
  name         text not null check (char_length(name) between 1 and 80),
  school_year  text not null default (
    case when extract(month from now()) >= 9
      then extract(year from now())::int || '-' || (extract(year from now())::int + 1)
      else (extract(year from now())::int - 1) || '-' || extract(year from now())::int
    end
  ),
  invite_code  text not null unique,
  invite_open  boolean not null default true,
  created_at   timestamptz not null default now()
);

alter table public.classes
  alter column invite_code set default public.generate_invite_code();

create table public.class_members (
  class_id    uuid not null references public.classes (id) on delete cascade,
  student_id  uuid not null references public.profiles (id) on delete cascade,
  joined_at   timestamptz not null default now(),
  primary key (class_id, student_id)
);

create index class_members_student_idx on public.class_members (student_id);

-- Vérifie un code avant l'inscription (appelable sans être connecté).
create or replace function public.check_invite_code(p_code text)
returns table (class_id uuid, class_name text)
language sql
stable
security definer
set search_path = public
as $$
  select id, name
  from public.classes
  where invite_code = upper(trim(p_code)) and invite_open;
$$;

-- Rattache l'élève connecté à la classe du code.
create or replace function public.join_class(p_code text)
returns table (class_id uuid, class_name text)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_class public.classes;
begin
  if auth.uid() is null then
    raise exception 'Connexion requise' using errcode = '28000';
  end if;

  select * into v_class
  from public.classes
  where invite_code = upper(trim(p_code)) and invite_open;

  if not found then
    raise exception 'Code d''invitation invalide ou fermé' using errcode = 'P0002';
  end if;

  insert into public.class_members (class_id, student_id)
  values (v_class.id, auth.uid())
  on conflict do nothing;

  return query select v_class.id, v_class.name;
end;
$$;

-- Change le code d'invitation d'une classe (prof seulement).
create or replace function public.regenerate_invite_code(p_class_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_code text;
begin
  if not public.is_prof() then
    raise exception 'Réservé au prof' using errcode = '42501';
  end if;
  v_code := public.generate_invite_code();
  update public.classes set invite_code = v_code where id = p_class_id;
  return v_code;
end;
$$;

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

-- Droits d'exécution des fonctions
revoke execute on function public.check_invite_code(text) from public;
revoke execute on function public.join_class(text) from public;
revoke execute on function public.regenerate_invite_code(uuid) from public;
grant execute on function public.check_invite_code(text) to anon, authenticated;
grant execute on function public.join_class(text) to authenticated;
grant execute on function public.regenerate_invite_code(uuid) to authenticated;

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
