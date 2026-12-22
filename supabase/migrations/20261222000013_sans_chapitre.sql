-- Chapitre facultatif : un devoir complet couvre souvent plusieurs chapitres.
-- On ajoute une rubrique « Sans chapitre précis » plutôt que d'autoriser un
-- chapitre vide : les applications déjà installées chez les élèves lisent
-- chapter_id comme un nombre obligatoire et continuent de fonctionner.
-- Le numéro 99 est repris dans l'application (Chapter.noneId).
-- Peut être exécuté plusieurs fois sans risque.
insert into public.chapters (id, position, title)
values (99, 99, 'Sans chapitre précis')
on conflict (id) do nothing;
