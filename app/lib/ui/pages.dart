/// Toutes les pages des espaces élève et prof, et ce qu'elles seules utilisent
/// (formules, PDF, images). Sur le site, ce fichier se charge après le premier
/// écran (voir lib/router.dart) : n'importer ces pages nulle part ailleurs
/// depuis ce qui s'ouvre en premier, sinon elles y retournent.
library;

export 'bacsen/bac_editor_page.dart';
export 'devsen/dev_editor_page.dart';
export 'eleve/eleve_home_page.dart';
export 'eleve/entrainement/practice_pages.dart';
export 'eleve/evaluations/correction_page.dart';
export 'eleve/evaluations/exam_page.dart';
export 'eleve/evaluations/pre_exam_page.dart';
export 'eleve/profil_page.dart';
export 'eleve/suivi_page.dart';
export 'epreuves/paper_list_page.dart';
export 'epreuves/paper_page.dart';
export 'prof/class_detail_page.dart';
export 'prof/connectivity_page.dart';
export 'prof/evaluations/attempts_page.dart';
export 'prof/evaluations/evaluation_editor_page.dart';
export 'prof/evaluations/evaluations_page.dart';
export 'prof/evaluations/paper_grading_page.dart';
export 'prof/exercices/ai_import_page.dart';
export 'prof/exercices/exercise_bank_page.dart';
export 'prof/exercices/exercise_editor_page.dart';
export 'prof/exercices/pdf_exercise_page.dart';
export 'prof/prof_home_page.dart';
export 'prof/students_page.dart';
export 'prof/suivi/tracking_page.dart';
