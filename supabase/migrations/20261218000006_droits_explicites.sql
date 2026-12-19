-- Droits d'accès explicites pour le rôle « authenticated ».
-- Supabase les donne d'habitude automatiquement aux nouvelles tables ; ce script les
-- rend explicites (projets où l'exposition automatique est désactivée). Les règles RLS
-- restent le vrai contrôle d'accès. Sans effet si les droits existent déjà.
-- Attention : evaluations (clé d'accès) et profiles (colonnes modifiables) gardent
-- leurs droits par colonne définis plus haut.

grant usage on schema public to authenticated;

grant select on public.profiles to authenticated;

grant select, insert, update, delete on
  public.classes, public.class_members,
  public.exercises, public.questions, public.question_keys,
  public.evaluation_questions
to authenticated;

grant select on public.chapters to authenticated;
grant insert, update, delete on public.evaluations to authenticated;
grant select, delete on public.attempts to authenticated;
grant select on public.students_overview, public.student_evaluations to authenticated;

-- Rôle serveur (fonctions Edge admin-users et notify-class) : il ignore les règles RLS
-- mais a quand même besoin des droits SQL.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;
