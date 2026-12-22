\set ON_ERROR_STOP 1
-- BacSen : le prof publie, les élèves lisent
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1', 'prof@ecole.sn', '{"full_name":"M. Diop"}'),
 ('00000000-0000-0000-0000-0000000000b1', 'awa@ecole.sn', '{"full_name":"Awa Ndiaye"}');
update public.profiles set role = 'prof' where id = '00000000-0000-0000-0000-0000000000a1';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
insert into public.bac_papers (year, pages) values (2025, array['p1.jpg', 'p2.jpg']);
insert into public.bac_papers (year, session, pages) values (2025, 'remplacement', array['r1.jpg']);
update public.bac_papers set correction_pages = array['c1.jpg'] where session = 'normale';
do $$ begin
  begin insert into public.bac_papers (year, pages) values (2025, array['x.jpg']);
    raise exception 'ECHEC doublon accepté';
  exception when unique_violation then null; end;
  begin insert into public.bac_papers (year, pages) values (2024, '{}');
    raise exception 'ECHEC épreuve sans page acceptée';
  exception when check_violation then null; end;
end $$;

-- Une élève lit tout mais n'écrit rien
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
do $$ declare n int; begin
  assert (select count(*) from public.bac_papers) = 2, 'épreuves invisibles pour l''élève';
  begin insert into public.bac_papers (year, pages) values (2023, array['x.jpg']);
    raise exception 'ECHEC publication par une élève';
  exception when insufficient_privilege then null; end;
  update public.bac_papers set year = 2000;
  get diagnostics n = row_count;
  assert n = 0, 'modification par une élève';
  delete from public.bac_papers;
  get diagnostics n = row_count;
  assert n = 0, 'suppression par une élève';
end $$;

-- Sans connexion : rien
reset role;
set role anon;
do $$ begin
  begin perform 1 from public.bac_papers; raise exception 'ECHEC anonyme';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
\echo 'TOUS LES TESTS BacSen PASSENT'
