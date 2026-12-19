\set ON_ERROR_STOP 1
-- Comptes : un prof, deux élèves (dont un créé avec un numéro de téléphone)
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye","role":"prof"}'),
 ('00000000-0000-0000-0000-00000000000c', '221771234567@x.invalid', '{"full_name":"Moussa Fall","phone":"221771234567"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

do $$ begin
  assert (select role from public.profiles where id='00000000-0000-0000-0000-00000000000b') = 'eleve', 'métadonnée role ignorée';
  assert (select email from public.profiles where id='00000000-0000-0000-0000-00000000000c') is null, 'pas d''e-mail factice';
end $$;

-- Le prof crée une classe et y ajoute Awa
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (name) values ('TS2 A');
insert into public.class_members (class_id, student_id)
  select id, '00000000-0000-0000-0000-00000000000b' from public.classes;
select full_name, class_name from public.students_overview order by full_name;

-- Un élève ne peut ni créer de classe ni s'ajouter à une classe
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  begin insert into public.classes (name) values ('pirate'); raise exception 'ECHEC classe';
  exception when insufficient_privilege then null; end;
  assert (select count(*) from public.classes) = 0, 'Moussa voit une classe qui n''est pas la sienne';
end $$;

-- Awa voit sa classe, son profil seulement
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  assert (select count(*) from public.classes) = 1, 'Awa ne voit pas sa classe';
  assert (select count(*) from public.profiles) = 1, 'Awa voit d''autres profils';
  begin update public.profiles set role='prof' where id = auth.uid(); raise exception 'ECHEC promotion';
  exception when insufficient_privilege then null; end;
end $$;
update public.profiles set full_name = 'Awa N.' where id = auth.uid();

-- Anonyme : ne lit rien
set role anon;
reset request.jwt.claim.sub;
do $$ begin
  assert (select count(*) from public.profiles) = 0, 'anon lit des profils';
exception when insufficient_privilege then null;  -- encore plus strict : aucun droit
end $$;
\echo 'TOUS LES TESTS DU SOCLE PASSENT'
-- Mot de passe provisoire : drapeau levé par l'élève lui-même
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000d', 'fatou@ecole.sn', '{"full_name":"Fatou","must_change_password":true}');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000d';
do $$ begin assert (select must_change_password from profiles where id = auth.uid()), 'drapeau absent'; end $$;
select public.password_changed();
do $$ begin assert not (select must_change_password from profiles where id = auth.uid()), 'drapeau non levé'; end $$;
\echo 'MOT DE PASSE PROVISOIRE OK'
