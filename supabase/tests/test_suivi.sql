\set ON_ERROR_STOP 1
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}'),
 ('00000000-0000-0000-0000-00000000000c', 'moussa@ecole.sn', '{"full_name":"Moussa Fall"}'),
 ('00000000-0000-0000-0000-00000000000d', 'autre@ecole.sn', '{"full_name":"Hors classe"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (id, name) values ('10000000-0000-0000-0000-000000000001', 'TS2 A');
insert into public.class_members values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now()),
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000c', now());
select public.save_exercise('{"chapter_id": 4, "title": "Logarithme", "practice": false, "status": "publie",
  "questions": [
    {"type":"vrai_faux","prompt":"ln 1 = 0","points":2,"answer":{"value":true}},
    {"type":"vrai_faux","prompt":"ln(ab) = ln a × ln b","points":2,"answer":{"value":false}}
  ]}'::jsonb) as ex \gset
insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code)
values ('20000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000001',
        'Devoir ln', 30, now() - interval '2 hours', now() + interval '1 hour', 'ABCDEFGH');
select public.publish_evaluation('20000000-0000-0000-0000-000000000005',
  (select jsonb_agg(jsonb_build_object('question_id', id, 'exercise_id', exercise_id, 'points', points) order by position)
     from public.questions where exercise_id = :'ex'), 'PAQUET');
reset role;
select (select id from public.questions where exercise_id = :'ex' and position = 1) as q1,
       (select id from public.questions where exercise_id = :'ex' and position = 2) as q2 \gset

-- Awa : 2 bonnes réponses ; Moussa : 1 bonne, 1 fausse
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select note20 from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-00000000000b', 'evaluation_id', '20000000-0000-0000-0000-000000000005',
  'started_at', now() - interval '20 minutes', 'submitted_at', now(),
  'responses', jsonb_build_object(:'q1', true, :'q2', false)));
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select note20 from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-00000000000c', 'evaluation_id', '20000000-0000-0000-0000-000000000005',
  'started_at', now() - interval '20 minutes', 'submitted_at', now(),
  'responses', jsonb_build_object(:'q1', true, :'q2', true)));

-- L'élève : chapitres visibles, moyenne cachée tant que l'évaluation est ouverte
do $$ begin
  if (select count(*) from public.evaluation_chapters()) <> 1 then
    raise exception 'chapitres attendus pour l''élève';
  end if;
  if (select count(*) from public.evaluation_averages()) <> 0 then
    raise exception 'moyenne visible avant la fermeture';
  end if;
end $$;
do $$ begin
  perform public.question_stats('20000000-0000-0000-0000-000000000005');
  raise exception 'un élève lit les statistiques';
exception when insufficient_privilege then null;
end $$;

-- Un élève hors de la classe ne voit rien
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000d';
do $$ begin
  if (select count(*) from public.evaluation_chapters()) <> 0 then
    raise exception 'fuite des chapitres hors classe';
  end if;
end $$;

-- Le prof : moyenne 15/20, réussite question 1 = 2/2, question 2 = 1/2
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
do $$
declare r record;
begin
  select * into r from public.evaluation_averages();
  if r.average <> 15 or r.graded <> 2 then raise exception 'moyenne % (%)', r.average, r.graded; end if;
  select * into r from public.question_stats('20000000-0000-0000-0000-000000000005') where q_position = 1;
  if r.correct <> 2 or r.answered <> 2 or r.attempts <> 2 then raise exception 'q1 %', r; end if;
  select * into r from public.question_stats('20000000-0000-0000-0000-000000000005') where q_position = 2;
  if r.correct <> 1 then raise exception 'q2 %', r; end if;
end $$;

-- Après la fermeture, l'élève voit la moyenne de la classe
reset role;
update public.evaluations set closes_at = now() - interval '1 minute';
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  if (select average from public.evaluation_averages()) <> 15 then
    raise exception 'moyenne attendue après fermeture';
  end if;
end $$;
reset role;
select 'TOUS LES TESTS DU SUIVI PASSENT' as resultat;
