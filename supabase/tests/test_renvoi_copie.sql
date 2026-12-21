\set ON_ERROR_STOP 1
-- Copie rendue par erreur : le prof la renvoie, l'élève reprend et la rend à nouveau.
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (id, name) values ('10000000-0000-0000-0000-000000000001', 'TS2 A');
insert into public.class_members values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now());
select public.save_exercise('{"chapter_id": 4, "title": "Éval", "practice": false, "status": "publie",
  "questions": [
    {"type":"vrai_faux","prompt":"ln croissante","points":2,"answer":{"value":true}},
    {"type":"numerique","prompt":"ln e^2","points":2,"answer":{"value":2,"tolerance":0}}
  ]}'::jsonb) as ex \gset
-- Évaluation déjà fermée : le renvoi doit marcher quand même, sans montrer le corrigé.
insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code)
values ('20000000-0000-0000-0000-000000000009', '10000000-0000-0000-0000-000000000001',
        'Devoir', 30, now() - interval '2 hours', now() - interval '1 minute', 'K7M3PX9A');
select public.publish_evaluation('20000000-0000-0000-0000-000000000009',
  (select jsonb_agg(jsonb_build_object('question_id', id, 'exercise_id', exercise_id, 'points', points) order by position)
     from public.questions where exercise_id = :'ex'), 'PAQUET');

reset role;
select (select id from public.questions where exercise_id = :'ex' and type = 'vrai_faux') as q1,
       (select id from public.questions where exercise_id = :'ex' and type = 'numerique') as q2 \gset

-- 1) Rendue par erreur au bout de 5 minutes avec une seule réponse : 10/20
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000009',
  'evaluation_id', '20000000-0000-0000-0000-000000000009',
  'started_at', now() - interval '90 minutes', 'submitted_at', now() - interval '85 minutes',
  'elapsed_seconds', 300, 'responses', jsonb_build_object(:'q1', true)));
do $$ begin assert (select note20 from attempts) = 10, 'première note 10/20'; end $$;

-- L'élève ne peut pas se renvoyer sa copie
do $$ begin
  begin perform public.reopen_attempt('30000000-0000-0000-0000-000000000009', 25);
    raise exception 'ECHEC: élève renvoie sa copie';
  exception when insufficient_privilege then null; end;
end $$;

-- 2) Le prof renvoie la copie avec 25 minutes
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.reopen_attempt('30000000-0000-0000-0000-000000000009', 25);
do $$ begin
  assert (select reopen_open and reopen_count = 1 and reopen_minutes = 25 and note20 is null from attempts),
    'copie renvoyée, note retirée';
  begin perform public.reopen_attempt('30000000-0000-0000-0000-000000000009', 25);
    raise exception 'ECHEC: double renvoi';
  exception when no_data_found then null; end;
end $$;

-- Annulation puis nouveau renvoi
select public.cancel_reopen('30000000-0000-0000-0000-000000000009');
do $$ begin assert (select not reopen_open and note20 = 10 from attempts), 'note rétablie'; end $$;
select public.reopen_attempt('30000000-0000-0000-0000-000000000009', 25);
do $$ begin assert (select reopen_count from attempts) = 2, 'deuxième renvoi'; end $$;

-- 3) Côté élève : corrigé caché, ancien envoi en retard ignoré
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  begin perform * from public.attempt_correction('30000000-0000-0000-0000-000000000009');
    raise exception 'ECHEC: corrigé visible pendant la reprise';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000009',
  'evaluation_id', '20000000-0000-0000-0000-000000000009',
  'started_at', now() - interval '90 minutes', 'submitted_at', now(),
  'reopen_round', 1, 'responses', jsonb_build_object(:'q1', true, :'q2', '2')));
do $$ begin assert (select reopen_open and note20 is null from attempts), 'ancien envoi ignoré'; end $$;

-- 4) Nouvel envoi de la reprise : renotée sur le serveur, 20/20
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000009',
  'evaluation_id', '20000000-0000-0000-0000-000000000009',
  'started_at', now() - interval '90 minutes', 'submitted_at', now(),
  'elapsed_seconds', 1200, 'reopen_round', 2,
  'responses', jsonb_build_object(:'q1', true, :'q2', '2')));
do $$ begin
  assert (select note20 from attempts) = 20, 'nouvelle note 20/20';
  assert (select not reopen_open and elapsed_seconds = 1200 from attempts), 'reprise close';
  assert (select count(*) from attempts) = 1, 'aucun doublon';
end $$;
-- Renvoi du même envoi : idempotent
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000009', 'reopen_round', 2,
  'responses', '{}'::jsonb));
do $$ begin assert (select note20 from attempts) = 20, 'renvoi idempotent'; end $$;
select count(*) as lignes_corrige from public.attempt_correction('30000000-0000-0000-0000-000000000009');
\echo 'TOUS LES TESTS DU RENVOI DE COPIE PASSENT'
