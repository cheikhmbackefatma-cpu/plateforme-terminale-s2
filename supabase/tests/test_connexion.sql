\set ON_ERROR_STOP 1
-- Connexion des élèves vue par le prof
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-0000000000b1', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye","must_change_password":true}'),
 ('00000000-0000-0000-0000-0000000000c1', 'moussa@ecole.sn', '{"full_name":"Moussa Fall"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.classes (id, name) values ('00000000-0000-0000-0000-0000000000f1', 'TS2 A');
insert into public.class_members (class_id, student_id) values
 ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1'),
 ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000c1');
insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code)
values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000f1', 'Devoir 1', 30,
        now() - interval '1 day', now() + interval '1 day', 'ABCDEF12');
insert into public.attempts (id, evaluation_id, student_id, started_at, submitted_at, received_at)
values (gen_random_uuid(), '00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1',
        now() - interval '2 hours', now() - interval '90 minutes', now() - interval '1 hour');

set role authenticated;

-- Awa ouvre l'app sur Android avec 2 copies pas encore envoyées
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select public.signaler_presence('android', 2);
-- Elle ne peut pas écrire ces colonnes directement
do $$ begin
  begin update public.profiles set last_seen_at = now() - interval '1 year' where id = auth.uid();
    raise exception 'ECHEC écriture directe';
  exception when insufficient_privilege then null; end;
end $$;

-- Anonyme : pas de signal
reset role;
set role anon;
do $$ begin
  begin perform public.signaler_presence('web', 0); raise exception 'ECHEC anonyme';
  exception when insufficient_privilege then null; end;
end $$;

-- Le prof voit la connexion de chaque élève
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
do $$
declare r record;
begin
  select * into r from public.students_overview where full_name = 'Awa Ndiaye';
  assert r.last_seen_at > now() - interval '1 minute', 'dernier signal absent';
  assert r.last_platform = 'android', 'appareil absent';
  assert r.pending_copies = 2, 'copies en attente absentes';
  assert r.must_change_password, 'mot de passe provisoire non signalé';
  assert r.last_copy_at < now() - interval '50 minutes', 'dernière copie absente';

  select * into r from public.students_overview where full_name = 'Moussa Fall';
  assert r.last_seen_at is null and r.last_copy_at is null, 'Moussa ne s''est jamais connecté';
  assert r.pending_copies = 0, 'Moussa : 0 copie en attente';
end $$;

-- Un élève ne voit pas la connexion des autres
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
do $$ begin
  assert (select count(*) from public.students_overview) = 1, 'Moussa voit d''autres élèves';
end $$;
reset role;
\echo 'TOUS LES TESTS DE CONNEXION PASSENT'
