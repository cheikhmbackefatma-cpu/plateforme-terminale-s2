\set ON_ERROR_STOP 1
-- Le prof retire une évaluation publiée : Awa l'a faite, Moussa l'a commencée hors
-- ligne, Fatou ne l'a pas faite.
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}'),
 ('00000000-0000-0000-0000-00000000000c', 'moussa@ecole.sn', '{"full_name":"Moussa Fall"}'),
 ('00000000-0000-0000-0000-00000000000d', 'fatou@ecole.sn', '{"full_name":"Fatou Sarr"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
insert into public.classes (id, name) values ('10000000-0000-0000-0000-000000000001', 'TS2 A');
insert into public.class_members values
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', now()),
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000c', now()),
  ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000d', now());
select public.save_exercise('{"chapter_id": 4, "title": "Éval", "practice": false, "status": "publie",
  "questions": [{"type":"vrai_faux","prompt":"ln croissante","points":2,"answer":{"value":true}}]}'::jsonb) as ex \gset
insert into public.evaluations (id, class_id, title, duration_minutes, opens_at, closes_at, access_code)
values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001',
        'Devoir', 30, now() - interval '2 hours', now() + interval '1 hour', 'K7M3PX9A');

-- Un brouillon ne se retire pas
do $$ begin
  begin perform public.withdraw_evaluation('20000000-0000-0000-0000-000000000001');
    raise exception 'ECHEC: brouillon retiré';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;

select jsonb_agg(jsonb_build_object('question_id', id, 'exercise_id', exercise_id, 'points', points)) as qs
  from public.questions where exercise_id = :'ex' \gset
select public.publish_evaluation('20000000-0000-0000-0000-000000000001', :'qs', 'PAQUET');

-- Sans aucune copie : retirée, puis publiée à nouveau avec un sujet refait
select public.withdraw_evaluation('20000000-0000-0000-0000-000000000001');
do $$ begin assert (select withdrawn_at is not null and published_at is not null from evaluations), 'retirée'; end $$;
select public.publish_evaluation('20000000-0000-0000-0000-000000000001', :'qs', 'PAQUET2');
do $$ begin assert (select withdrawn_at is null from evaluations), 'publier met fin au retrait'; end $$;

-- Awa rend sa copie
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000001',
  'evaluation_id', '20000000-0000-0000-0000-000000000001',
  'started_at', now() - interval '20 minutes', 'submitted_at', now(),
  'responses', '{}'::jsonb));

-- Une élève ne peut ni retirer ni remettre
do $$ begin
  begin perform public.withdraw_evaluation('20000000-0000-0000-0000-000000000001');
    raise exception 'ECHEC: élève retire';
  exception when insufficient_privilege then null; end;
  begin perform public.restore_evaluation('20000000-0000-0000-0000-000000000001');
    raise exception 'ECHEC: élève remet';
  exception when insufficient_privilege then null; end;
end $$;

-- Le prof retire
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.withdraw_evaluation('20000000-0000-0000-0000-000000000001');
select public.withdraw_evaluation('20000000-0000-0000-0000-000000000001');
do $$ begin
  assert (select count(*) from evaluations) = 1, 'le prof la voit toujours';
  assert (select count(*) from attempts where note20 is not null) = 1, 'copie et note gardées';
  assert (select count(*) from evaluation_averages()) = 1, 'moyenne gardée';
end $$;

-- Awa la voit encore, Fatou non (ni la liste, ni le sujet à télécharger)
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin assert (select count(*) from student_evaluations) = 1, 'Awa garde son devoir'; end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000d';
do $$ begin
  assert (select count(*) from student_evaluations) = 0, 'Fatou ne la voit plus';
  assert (select count(package) from evaluations) = 0, 'Fatou ne peut plus télécharger';
end $$;

-- Moussa composait hors ligne : sa copie est reçue, notée, et il la revoit
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
do $$ begin assert (select count(*) from student_evaluations) = 0, 'pas encore de copie reçue'; end $$;
select * from public.submit_attempt(jsonb_build_object(
  'id', '30000000-0000-0000-0000-000000000002',
  'evaluation_id', '20000000-0000-0000-0000-000000000001',
  'started_at', now() - interval '25 minutes', 'submitted_at', now(),
  'responses', '{}'::jsonb));
do $$ begin
  assert (select count(*) from attempts where note20 is not null) = 1, 'copie de Moussa reçue';
  assert (select count(*) from student_evaluations) = 1, 'Moussa revoit son devoir';
end $$;

-- Le prof la remet en publication, malgré les copies reçues
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';
select public.restore_evaluation('20000000-0000-0000-0000-000000000001');
do $$ begin assert (select count(*) from attempts) = 2, 'copies intactes'; end $$;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000d';
do $$ begin assert (select count(*) from student_evaluations) = 1, 'Fatou la revoit'; end $$;
\echo 'TOUS LES TESTS DU RETRAIT PASSENT'
