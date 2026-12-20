-- Connexion des élèves, vue par le prof : en ligne maintenant ou dernière connexion,
-- mot de passe provisoire changé ou non, appareil utilisé, copies encore sur
-- l'appareil et dernière copie reçue par le serveur.
-- Léger : l'app de l'élève envoie un petit signal au plus toutes les 5 minutes,
-- seulement quand elle est ouverte et qu'il y a du réseau.

alter table public.profiles
  add column if not exists last_seen_at   timestamptz,   -- dernier signal de l'app
  add column if not exists last_platform  text,          -- android, iphone, windows, web…
  add column if not exists pending_copies int not null default 0;  -- copies pas encore envoyées

-- Appelée par l'app de l'élève (ou du prof) : met à jour sa propre ligne seulement.
create or replace function public.signaler_presence(
  p_platform text default null,
  p_pending  int  default null
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.profiles
     set last_seen_at   = now(),
         last_platform  = coalesce(left(nullif(trim(p_platform), ''), 20), last_platform),
         pending_copies = coalesce(least(greatest(p_pending, 0), 1000), pending_copies)
   where id = auth.uid();
$$;

revoke execute on function public.signaler_presence(text, int) from public, anon;
grant execute on function public.signaler_presence(text, int) to authenticated, service_role;

-- Les élèves déjà connectés avant cette mise à jour : on reprend leur dernière
-- connexion connue de Supabase.
update public.profiles p
   set last_seen_at = u.last_sign_in_at
  from auth.users u
 where u.id = p.id
   and p.last_seen_at is null
   and u.last_sign_in_at is not null;

create index if not exists attempts_student_received_idx
  on public.attempts (student_id, received_at desc);

-- Vue du prof : les nouvelles colonnes sont ajoutées à la fin.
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
  c.name as class_name,
  p.must_change_password,
  p.last_seen_at,
  p.last_platform,
  p.pending_copies,
  (select max(a.received_at) from public.attempts a where a.student_id = p.id)
    as last_copy_at
from public.profiles p
left join public.class_members m on m.student_id = p.id
left join public.classes c on c.id = m.class_id
where p.role = 'eleve';

grant select on public.students_overview to authenticated;
