\set ON_ERROR_STOP 1
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}'),
 ('00000000-0000-0000-0000-00000000000c', 'moussa@ecole.sn', '{"full_name":"Moussa Fall"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

-- Mêmes règles de normalisation que l'app (voir test/grading_test.dart)
do $$ begin
  assert public.normalize_short_answer('\frac{1}{x}') = public.normalize_short_answer('1/x'), 'frac';
  assert public.normalize_short_answer('$\sqrt{3}$') = public.normalize_short_answer('sqrt(3)'), 'sqrt';
  assert public.normalize_short_answer('(x+1)^2') <> public.normalize_short_answer('x+1^2'), 'parenthèses';
  assert public.normalize_short_answer('LN 2') = public.normalize_short_answer('$\ln 2$'), 'ln';
  assert public.normalize_short_answer('ln(2).') = 'ln2', 'point final';
  assert public.parse_number('5/2') = 2.5 and public.parse_number('2,5') = 2.5, 'nombres';
  assert public.parse_number('deux') is null and public.parse_number('5/0') is null, 'nombres invalides';
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (id, name) values ('10000000-0000-0000-0000-000000000001', 'TS2 A');
insert into public.class_members values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now());

select public.save_exercise('{"chapter_id": 4, "title": "Éval log", "practice": false, "status": "publie",
  "questions": [
    {"type":"qcm","prompt":"ln 1","choices":[{"id":"a","text":"0"},{"id":"b","text":"1"}],"points":2,"answer":{"choices":["a"]}},
    {"type":"vrai_faux","prompt":"ln croissante","points":1,"answer":{"value":true}},
    {"type":"numerique","prompt":"ln e^2","points":1,"answer":{"value":2,"tolerance":0}},
    {"type":"courte","prompt":"dérivée","points":1,"answer":{"accepted":["1/x"]}}
  ]}'::jsonb) as ex \gset

insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code)
values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
        'Devoir 1', 30, now() - interval '1 hour', now() + interval '1 day', 'K7M3PX9A');

select public.publish_evaluation('20000000-0000-0000-0000-000000000001',
  (select jsonb_agg(jsonb_build_object('question_id', id, 'exercise_id', exercise_id, 'points', points) order by position)
     from public.questions where exercise_id = :'ex'),
  'PAQUET-CHIFFRE');

-- Le prof lit la clé par la fonction dédiée, pas par la table
select public.evaluation_access_code('20000000-0000-0000-0000-000000000001') = 'K7M3PX9A' as cle_ok;
do $$ begin
  begin perform access_code from public.evaluations; raise exception 'ECHEC: colonne clé lisible';
  exception when insufficient_privilege then null; end;
end $$;

-- Élève de la classe : voit le paquet, jamais la clé ni les corrigés
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  assert (select count(*) from public.student_evaluations) = 1, 'évaluation invisible';
  assert (select package from public.evaluations) = 'PAQUET-CHIFFRE', 'paquet';
  assert public.evaluation_access_code('20000000-0000-0000-0000-000000000001') is null, 'clé lisible par élève';
  assert (select count(*) from public.question_keys) = 0, 'corrigés visibles';
  assert (select count(*) from public.questions) = 0, 'questions d''évaluation visibles en clair';
end $$;

-- Copie : 3 bonnes réponses sur 4 (qcm 2 + vf 1 + num 1 = 4 / 5 points)
select (select id from public.questions where false) is null; -- (l'élève ne voit pas les questions)
reset role;
select jsonb_object_agg(id, case type
  when 'qcm' then '["a"]'::jsonb when 'vrai_faux' then 'true'::jsonb
  when 'numerique' then '"2,0"'::jsonb else '"x"'::jsonb end) as responses
from public.questions where exercise_id = :'ex' \gset
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000001',
  'evaluation_id', '20000000-0000-0000-0000-000000000001',
  'started_at', now() - interval '20 minutes', 'submitted_at', now(),
  'elapsed_seconds', 1200, 'responses', :'responses'::jsonb));
-- Renvoi (réseau coupé pendant la réponse) : même résultat, pas de doublon
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000001',
  'evaluation_id', '20000000-0000-0000-0000-000000000001',
  'started_at', now(), 'submitted_at', now(), 'responses', '{}'::jsonb));
do $$ begin
  assert (select count(*) from public.attempts) = 1, 'doublon';
  assert (select note20 from public.attempts) = 16, 'note attendue 16/20';
end $$;
-- Deuxième copie refusée (une seule tentative)
do $$ begin
  begin
    perform public.submit_attempt(jsonb_build_object('id', gen_random_uuid(),
      'evaluation_id', '20000000-0000-0000-0000-000000000001',
      'started_at', now(), 'submitted_at', now(), 'responses', '{}'::jsonb));
    raise exception 'ECHEC: deuxième tentative acceptée';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;
-- Corrigé refusé avant la fermeture
do $$ begin
  begin perform * from public.attempt_correction('30000000-0000-0000-0000-000000000001');
    raise exception 'ECHEC: corrigé avant fermeture';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;

-- Élève d'une autre classe : rien
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin
  assert (select count(*) from public.student_evaluations) = 0, 'Moussa voit l''évaluation';
  assert (select count(*) from public.attempts) = 0, 'Moussa voit une copie';
  begin
    perform public.submit_attempt(jsonb_build_object('id', gen_random_uuid(),
      'evaluation_id', '20000000-0000-0000-0000-000000000001',
      'started_at', now(), 'submitted_at', now(), 'responses', '{}'::jsonb));
    raise exception 'ECHEC: copie hors classe';
  exception when insufficient_privilege then null; end;
end $$;

-- Prof : corrigé disponible, exercice verrouillé, republication refusée
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select q_position, type, correct from public.attempt_correction('30000000-0000-0000-0000-000000000001');
do $$ begin
  begin
    perform public.save_exercise(jsonb_build_object('id', (select id from exercises limit 1), 'chapter_id', 4, 'title', 'modif'));
    raise exception 'ECHEC: exercice utilisé modifié';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;
\echo 'TOUS LES TESTS DES ÉVALUATIONS PASSENT'
