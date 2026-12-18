\set ON_ERROR_STOP 1
-- Comptes : un prof, deux élèves (dont un inscrit par téléphone)
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye","role":"prof"}'),
 ('00000000-0000-0000-0000-00000000000c', '221771234567@x.invalid', '{"full_name":"Moussa Fall","phone":"221771234567"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

do $$ begin
  assert (select role from public.profiles where id='00000000-0000-0000-0000-00000000000b') = 'eleve', 'métadonnée role ignorée';
  assert (select email from public.profiles where id='00000000-0000-0000-0000-00000000000c') is null, 'pas d''e-mail factice';
end $$;

-- Le prof crée une classe
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (name) values ('TS2 A');
select name, school_year, length(invite_code) as len from public.classes;

-- Un élève ne peut pas créer de classe
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  begin
    insert into public.classes (name) values ('pirate');
    raise exception 'ECHEC: élève a créé une classe';
  exception when insufficient_privilege then null; end;
end $$;
-- Il ne voit aucune classe avant de rejoindre
do $$ begin assert (select count(*) from public.classes) = 0, 'élève voit une classe'; end $$;

-- Code faux puis bon code
reset role;
select invite_code as code from public.classes \gset
set role authenticated;
do $$ begin
  begin perform public.join_class('ZZZZZZ'); raise exception 'ECHEC code faux accepté';
  exception when no_data_found then null; end;
end $$;
select * from public.join_class(lower(:'code'));
select * from public.join_class(:'code');  -- deuxième fois : pas de doublon
do $$ begin
  assert (select count(*) from public.classes) = 1, 'élève ne voit pas sa classe';
  assert (select count(*) from public.class_members) = 1, 'doublon ou invisibilité';
  assert (select count(*) from public.profiles) = 1, 'élève voit d''autres profils';
end $$;

-- L'élève ne peut pas se promouvoir prof
do $$ begin
  begin update public.profiles set role='prof' where id = auth.uid(); raise exception 'ECHEC promotion';
  exception when insufficient_privilege then null; end;
end $$;
update public.profiles set full_name = 'Awa N.' where id = auth.uid();

-- Anonyme : vérifie le code, ne lit rien d'autre
set role anon;
reset request.jwt.claim.sub;
select * from public.check_invite_code(:'code');
do $$ begin assert (select count(*) from public.profiles) = 0, 'anon lit des profils'; end $$;

-- Le prof voit tout
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select full_name, class_name from public.students_overview order by full_name;
select length(public.regenerate_invite_code((select id from public.classes limit 1))) as nouveau_code;
\echo 'TOUS LES TESTS DU SOCLE PASSENT'
