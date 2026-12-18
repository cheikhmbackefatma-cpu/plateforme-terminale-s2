\set ON_ERROR_STOP 1
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-00000000000b', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-00000000000a';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

-- Exercice d'entraînement publié + exercice réservé aux évaluations
select public.save_exercise('{
  "chapter_id": 4, "title": "Logarithme", "statement": "Soit $f(x)=\\ln x$.",
  "difficulty": 1, "source": "ia", "status": "publie",
  "questions": [
    {"type":"qcm","prompt":"$\\ln 1$ vaut","choices":[{"id":"a","text":"0"},{"id":"b","text":"1"}],
     "points":2,"answer":{"choices":["a"]},"explanation":"$\\ln 1 = 0$"},
    {"type":"numerique","prompt":"$\\ln e^2$","points":1,"answer":{"value":2,"tolerance":0}}
  ]}'::jsonb) as ex1 \gset
select public.save_exercise('{"chapter_id": 4, "title": "Éval", "practice": false, "status": "publie",
  "questions": [{"type":"vrai_faux","prompt":"ln est croissante","answer":{"value":true}}]}'::jsonb) as ex2 \gset

-- Publication refusée sans bonne réponse
do $$ begin
  begin
    perform public.save_exercise('{"chapter_id":1,"title":"x","status":"publie",
      "questions":[{"type":"courte","prompt":"?"}]}'::jsonb);
    raise exception 'ECHEC: publié sans corrigé';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
end $$;

-- Modification : repasse en brouillon, questions remplacées
select public.save_exercise(jsonb_build_object('id', :'ex1', 'chapter_id', 4, 'title', 'Logarithme v2',
  'questions', '[{"type":"vrai_faux","prompt":"ok","answer":{"value":false}}]'::jsonb)) is not null as maj;
do $$ begin
  assert (select status from exercises where title='Logarithme v2') = 'brouillon', 'doit repasser en brouillon';
  assert (select count(*) from questions q join exercises e on e.id=q.exercise_id where e.title='Logarithme v2') = 1, 'questions remplacées';
end $$;
select public.save_exercise(jsonb_build_object('id', :'ex1', 'chapter_id', 4, 'title', 'Logarithme v2', 'status', 'publie',
  'questions', '[{"type":"vrai_faux","prompt":"ok","answer":{"value":false}}]'::jsonb)) is not null as republie;

-- Élève : voit l'entraînement publié et ses corrigés, pas l'exercice d'évaluation
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
do $$ begin
  assert (select count(*) from exercises) = 1, 'élève voit un exercice non autorisé';
  assert (select count(*) from questions) = 1, 'élève voit des questions d''évaluation';
  assert (select count(*) from question_keys) = 1, 'élève voit des corrigés d''évaluation';
  assert (select count(*) from chapters) = 12, 'chapitres';
end $$;
do $$ begin
  begin perform public.save_exercise('{"chapter_id":1,"title":"x"}'::jsonb); raise exception 'ECHEC élève écrit';
  exception when insufficient_privilege then null; end;
end $$;
\echo 'TOUS LES TESTS DE LA BANQUE PASSENT'
