\set ON_ERROR_STOP 1
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (id, name) values ('10000000-0000-0000-0000-000000000001', 'TS2 A');
insert into public.class_members values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now());
select public.save_exercise('{"chapter_id": 3, "title": "Étude de f", "practice": false, "status": "publie",
  "questions": [
    {"type":"courte","prompt":"lim en 0","points":2,"answer":{"accepted":["+infini"]}},
    {"type":"vrai_faux","prompt":"f croissante sur [1;+inf[","points":2,"answer":{"value":true}}
  ]}'::jsonb) as ex \gset
-- Partie automatique sur 4 points, partie papier sur 6 points (grille de 3 critères)
insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code,
                                paper_points, rubric)
values ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001',
        'Étude de fonction', 60, now() - interval '1 hour', now() + interval '1 day', 'ABCDEFGH', 6,
        '[{"id":"limites","label":"Justification des limites","points":2},
          {"id":"derivee","label":"Calcul de la dérivée","points":2},
          {"id":"redaction","label":"Rédaction","points":2}]');
select public.publish_evaluation('20000000-0000-0000-0000-000000000002',
  (select jsonb_agg(jsonb_build_object('question_id', id, 'exercise_id', exercise_id, 'points', points) order by position)
     from public.questions where exercise_id = :'ex'), 'PAQUET');

reset role;
select jsonb_object_agg(id, case type when 'courte' then '"+infini"'::jsonb else 'false'::jsonb end) as responses
from public.questions where exercise_id = :'ex' \gset

-- L'élève rend sa copie : note finale en attente de la partie papier
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000002',
  'evaluation_id', '20000000-0000-0000-0000-000000000002',
  'started_at', now() - interval '50 minutes', 'submitted_at', now(),
  'responses', :'responses'::jsonb));
do $$ begin
  assert (select note20 from attempts) is null, 'note finale doit attendre la correction';
  assert (select auto_score from attempts) = 2, 'partie automatique 2/4';
  assert (select paper_status from attempts) = 'attendue', 'copie papier attendue';
  assert (select paper_points from student_evaluations) = 6, 'barème papier visible';
end $$;

-- Dépôt du PDF : seulement dans son propre dossier
do $$ begin
  begin
    perform public.register_paper_copy('30000000-0000-0000-0000-000000000002',
      'autre-eleve/copie.pdf', 3, now(), 60);
    raise exception 'ECHEC: chemin d''un autre élève accepté';
  exception when no_data_found then null; end;
end $$;
select public.register_paper_copy('30000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-00000000000b/30000000-0000-0000-0000-000000000002.pdf', 3, now(), 120);
do $$ begin assert (select paper_status from attempts) = 'recue', 'copie reçue'; end $$;

-- L'élève ne peut pas se noter
do $$ begin
  begin perform public.grade_paper('30000000-0000-0000-0000-000000000002', '{"limites":2}', '[]', '');
    raise exception 'ECHEC: élève se note';
  exception when insufficient_privilege then null; end;
end $$;

-- Le prof corrige : chaque critère est borné à son barème (derivee 5 -> 2)
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.grade_paper('30000000-0000-0000-0000-000000000002',
  '{"limites": 1.5, "derivee": 5, "redaction": -1}',
  '[{"page":1,"text":"Limite en 0 bien justifiée"}]', 'Bon travail') as note_finale;
do $$ begin
  assert (select paper_score from attempts) = 3.5, 'grille : 1,5 + 2 + 0';
  -- (2 + 3,5) / (4 + 6) * 20 = 11
  assert (select note20 from attempts) = 11, 'note finale 11/20';
  assert (select paper_status from attempts) = 'corrigee', 'statut corrigée';
end $$;
\echo 'TOUS LES TESTS DES ÉTUDES DE FONCTION PASSENT'
