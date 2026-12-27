# BacEnPoche – Maths Terminale S2 (bac sénégalais)

Une seule base de code **Flutter** pour les apps élèves (Android, iPhone, Windows)
et le site web du prof, avec **Supabase** (palier gratuit) comme backend.
Architecture : https://claude.ai/artifact/BBFobjWdgcMBVqKBpyPy9a

```
app/        Application Flutter (élèves et prof)
supabase/   Schéma SQL (migrations), règles d'accès, fonctions serveur, tests SQL
```

## Avancement de la V1

| Étape | Contenu | État |
|---|---|---|
| 1 | Socle : connexion (e-mail ou téléphone), rôles, classes, comptes élèves créés par le prof | ✅ fait |
| 2 | Banque d'exercices, LaTeX, figures, QCM générés par IA avec relecture, entraînement libre | ✅ fait |
| 3 | Évaluations hors ligne : clé d'accès, paquet chiffré, chrono, synchronisation, notation serveur | ✅ fait |
| 4 | Protections : mode avion, verrouillage d'écran, incidents | ✅ fait (à essayer sur de vrais appareils) |
| 5 | Études de fonction : photos de copie vers PDF, correction par grille | ✅ |
| 6 | Grille de suivi, courbe de l'élève, tableau de bord | ✅ |
| + | Version élève iPhone dans Safari (site installable, mode avion) | ✅ (à essayer sur un vrai iPhone) |
| + | Connexion des élèves vue par le prof : en ligne, dernière connexion, mot de passe provisoire, copies pas envoyées (migration 10) | ✅ |
| + | BacSen : épreuves du bac et corrections par année (migration 11), tableaux de bord, menu du bas, profil de l'élève | ✅ |
| + | DevSen : devoirs de lycées et corrections, avec une description libre (migration 14) | ✅ |

## Mise en route (une seule fois)

### 1. Créer le projet Supabase (gratuit)
1. Créer un compte sur https://supabase.com puis un projet (région la plus proche : Europe).
2. **Authentication → Sign In / Providers** : désactiver *Allow new users to sign up*
   (seul le prof crée les comptes) et, dans *Email*, désactiver *Confirm email*.
3. **SQL Editor** : exécuter dans l'ordre les fichiers de `supabase/migrations/`.
4. **Project Settings → API Keys** : noter l'URL du projet et la clé *publishable*.

### 2. Devenir prof-administrateur
Créer son compte dans *Authentication → Users → Add user* (e-mail + mot de passe,
cocher *Auto Confirm User*), puis dans le SQL Editor :
```sql
update public.profiles set role = 'prof'
where id = (select id from auth.users where email = 'votre-email@exemple.com');
```
Le rôle prof ne peut être donné que par SQL : un élève ne peut pas se l'attribuer.

### 3. Déployer la fonction serveur du prof
Elle sert à créer les comptes élèves (un par un ou en liste) et à donner un nouveau
mot de passe provisoire.
```bash
npx supabase login
npx supabase link --project-ref VOTRE-REF
npx supabase functions deploy admin-users
```

### 4. Lancer l'application
```bash
cd app
cp config.example.json config.json   # puis remplir l'URL et la clé publishable
flutter pub get
flutter run -d chrome --dart-define-from-file=config.json      # site du prof
flutter run -d android --dart-define-from-file=config.json     # téléphone Android
flutter build apk --dart-define-from-file=config.json          # APK à distribuer
flutter build windows --dart-define-from-file=config.json      # app Windows
flutter build web --no-web-resources-cdn --dart-define-from-file=config.json
```
La clé *publishable* est publique par conception : la sécurité repose sur les règles RLS.

## Version élève pour iPhone (Safari, gratuite)
Sans compte Apple payant, les élèves iPhone passent les évaluations sur le **site web**,
installé sur l'écran d'accueil. Le même site sert d'espace au prof.

- Adresse : `https://cheikhmbackefatma-cpu.github.io/plateforme-terminale-s2/`
  (GitHub Pages, mis à jour automatiquement à chaque envoi sur `main`).
- Dès qu'il y a internet, le site ouvre la dernière version : ses fichiers sont rangés dans un
  dossier au nom de la version (`app/tool/preparer_site.py`). Le numéro de version est affiché
  en bas du menu du prof (en bas de l'accueil sur téléphone).
- L'élève l'ouvre dans **Safari**, touche **Partager → Sur l'écran d'accueil → Ajouter**,
  puis ouvre l'icône « BacEnPoche ». Une épreuve ne peut commencer que depuis cette icône.
- Protections gardées : **mode avion exigé** (le site s'ouvre sans internet grâce à
  `web/sw.js`), clé d'accès, chrono, notation sur le serveur, **chaque sortie de la page
  signalée** au prof, réouverture de l'épreuve signalée, photos de la copie par l'appareil
  photo. Accès guidé conseillé (triple clic sur le bouton latéral).
- Limites : le site ne peut ni verrouiller l'écran ni vérifier l'Accès guidé. Chaque copie
  passée ainsi est marquée « Passée dans Safari (version web, protections réduites) » dans
  la liste des copies du prof.
- Réservée aux iPhone/iPad : sur Android et ordinateur, l'élève est renvoyé vers l'application.
- Copies, paquets et photos sont gardés dans le navigateur (IndexedDB) jusqu'à l'envoi.

## Comptes élèves
- **L'élève ne crée pas son compte : le prof l'ajoute** dans la page de sa classe, un par
  un ou en collant une liste (`Nom ; numéro ou Gmail`, une ligne par élève).
- L'app génère un **mot de passe provisoire** et propose de l'envoyer à l'élève par
  **WhatsApp**, **SMS** ou **e-mail (Gmail)**, depuis le téléphone ou la messagerie du prof.
  C'est gratuit pour la plateforme (aucun service SMS ou e-mail payant).
- À sa première connexion, l'élève doit choisir son propre mot de passe.
- Mot de passe oublié : le prof donne un nouveau mot de passe provisoire (même envoi).
  Les comptes par e-mail peuvent aussi recevoir un lien de réinitialisation.
- Un numéro (77 123 45 67, +221…) est converti en adresse technique
  `221771234567@tel.plateforme-s2.invalid` : Supabase n'envoie aucun SMS.

## Créer un QCM avec une IA (gratuit, sans clé d'API)
1. *Exercices → Créer un QCM avec une IA* : coller l'énoncé (ou prévoir sa photo) et
   taper le nombre de questions voulu, sans maximum imposé (vide : l'IA décide).
2. *Copier la consigne*, la coller dans ChatGPT, Gemini ou Claude (avec la photo si besoin).
3. Coller la réponse de l'IA puis *Analyser et relire* : le QCM s'ouvre en brouillon.
   Si l'IA s'arrête avant la fin (longue liste), l'app garde les questions reçues et
   propose de *Demander la suite*.
4. Corriger si besoin, cocher « J'ai vérifié la bonne réponse » pour chaque question,
   puis *Valider et publier*. Sans ces cases cochées, la publication est refusée.

Un exercice « disponible en entraînement libre » est visible des élèves avec ses corrigés.
Sinon il est réservé aux évaluations notées et ses corrigés restent sur le serveur.

## BacSen (épreuves du bac)
- Le prof publie une épreuve en PDF (année, session, matière) ; la correction peut être
  ajoutée plus tard. Les pages sont converties en images (20 au plus par PDF).
- Les élèves les lisent dans l'onglet BacSen, classées par année ; le bouton de
  téléchargement garde une épreuve et sa correction pour les lire sans internet.
- À installer : migration `20261221000011_bacsen.sql`, puis redéployer `notify-class`
  pour la notification (sans elle, la publication marche quand même).

## DevSen (devoirs de lycées)
- Le prof publie un devoir en PDF avec une description libre (lycée, numéro, année…) et sa
  correction ; les élèves le lisent comme une épreuve de BacSen, le plus récent d'abord.
- Téléphone : onglet BacSen, puis « DevSen » en haut. Ordinateur : menu de gauche.
- À installer : migration `20261222000014_devsen.sql`.

## Évaluations hors ligne
1. Le prof compose l'évaluation (classe, dates, durée, exercices, clé d'accès) et la
   publie. Son app chiffre les sujets avec la clé d'accès (AES-256-GCM) : le paquet ne
   contient **aucune bonne réponse**.
2. L'élève télécharge l'évaluation quand il a du réseau (quelques Ko).
3. Le jour J, hors ligne, il tape la clé donnée en classe : elle déchiffre le sujet sur
   le téléphone. Chrono visible, réponses enregistrées à chaque clic, copie rendue
   automatiquement à la fin du temps. Le chrono continue si l'app est fermée.
4. Au retour du réseau, la copie part toute seule. Le serveur la note avec les corrigés
   (qui ne quittent jamais le serveur) et renvoie la note sur 20. Un renvoi ne crée
   jamais de doublon.
5. Le corrigé détaillé devient visible pour l'élève après la date de fermeture.

Stockage sur l'appareil : un fichier JSON par paquet et par copie, écrit de façon
atomique (plus simple que SQLite pour ce volume, et aussi sûr contre les coupures).

## Protections pendant une évaluation notée
| | Android | iPhone | Windows |
|---|---|---|---|
| Démarrage seulement sans internet | ✅ | ✅ | ✅ |
| Écran verrouillé | Épinglage d'écran (l'élève accepte) | Accès guidé (triple clic), ou automatique avec le mode évaluation d'Apple | Plein écran au premier plan, fermeture bloquée |
| Captures d'écran du sujet | Bloquées | — | — |
| Internet réactivé | Détecté | Détecté | Détecté |
| Sortie de l'application | Détectée | Détectée | Détectée (perte du focus) |

Règle choisie par le prof pour chaque évaluation : **rendre la copie**, **suspendre**
l'épreuve tant qu'internet est actif, ou **signaler** seulement. Chaque incident (type,
heure, durée) est enregistré dans la copie et affiché au prof dans la liste des copies.
Le sujet reste masqué tant que l'écran n'est pas verrouillé (Android, iPhone).

Aucune application ne peut couper elle-même le réseau : l'app vérifie et signale.
Le code natif (`android/.../MainActivity.kt`, `ios/Runner/AppDelegate.swift`) doit être
essayé sur de vrais téléphones avant le pilote.

## Études de fonction (partie rédigée sur papier)
1. Dans l'évaluation, le prof active **Partie rédigée sur papier** et ajuste la grille
   (par défaut : limites, dérivée, signe, tableau de variations, rédaction, 2 points chacun).
2. L'élève répond aux questions automatiques dans l'app, rédige le raisonnement sur
   papier, puis, juste après avoir rendu sa copie, **photographie ses pages** : recadrage
   automatique par le scanner du téléphone, niveaux de gris et contraste renforcé, puis
   un seul PDF A4 léger (≈ 150 Ko par page). Les photos se prennent hors ligne ; le PDF
   part avec la synchronisation.
3. Le prof ouvre **Copies reçues** : chaque copie indique « copie papier à corriger »,
   « non reçue » ou « corrigée », et le délai entre la remise et les photos (signalé
   au-delà de 30 min).
4. Page de correction : PDF à gauche, grille à droite (curseurs au quart de point),
   remarques par page, commentaire général. La note sur 20 combine la partie automatique
   et la partie papier (calculée par le serveur).
5. Après la fermeture, l'élève voit dans son corrigé le détail de la grille, les remarques
   et le commentaire.

Les copies sont dans le stockage `copies`, chaque élève ne peut déposer que dans son
propre dossier, et seul le prof peut les lire toutes. pdf.js (lecture des PDF sur le web)
est livré avec l'app dans `app/web/pdfjs/` (licence Apache 2.0), sans CDN.

## Chapitre facultatif
Un exercice ou un devoir PDF peut être déposé sans choisir de chapitre : il est rangé dans
la rubrique « Sans chapitre précis » (migration 13), visible dans la banque, l'éditeur
d'évaluation, l'entraînement et la grille de suivi. Tant que la migration n'est pas
exécutée, l'application demande de choisir un chapitre.

## Suivi des élèves
- **Prof → Suivi → Grille de suivi** : une ligne par élève, une colonne par évaluation
  (ordre chronologique), case rouge sous 10, orange de 10 à 14, verte au-dessus, vide si
  l'élève n'a pas composé, « à corriger » si la copie papier attend la correction.
  Moyenne de chaque élève à droite, moyenne de la classe en bas. Filtres par chapitre et
  par période. **Copier pour un tableur** : la grille se colle dans Excel, LibreOffice ou
  Google Sheets.
- Clic sur un élève : sa courbe (avec la moyenne de la classe en pointillés) et le détail
  de chaque évaluation.
- **Tableau de bord** : moyenne de la classe, élèves sous 10, évolution de la moyenne,
  et taux de réussite de chaque question d'une évaluation (pour savoir quoi reprendre
  en classe).
- **Élève → Mon suivi** : ses notes et sa courbe ; la moyenne de la classe n'apparaît
  qu'après la fermeture de l'évaluation.
- Si un élève a plusieurs copies pour une évaluation, la dernière rendue compte.

## Notifications « Nouveau devoir » (Firebase, gratuit)
À la première publication d'une évaluation, l'app du prof appelle la fonction
`notify-class`, qui envoie une notification à tous les élèves de la classe (Android ;
iPhone plus tard, avec un compte Apple Developer). Chaque élève est abonné au sujet
`classe_<id>` de ses classes dès qu'il se connecte.

Mise en place : créer un projet Firebase, y ajouter l'app Android
`sn.terminales2.plateforme_s2`, recopier ses valeurs publiques (apiKey, appId,
messagingSenderId, projectId) dans `FIREBASE_*` du workflow, déployer la fonction
`notify-class` et créer le secret Supabase `FIREBASE_SERVICE_ACCOUNT` (JSON du compte
de service). Sans cette configuration, l'app marche normalement, sans notifications.
Projet Firebase utilisé : `plateforme-s2` (valeurs déjà dans le workflow). Windows et la
version Safari ne reçoivent pas de notifications.

## Signature de l'APK (clé fixe)
L'APK est signé avec `app/android/app/signature-plateforme-s2.p12`, protégé par un long
mot de passe gardé dans le secret GitHub `ANDROID_KEYSTORE_PASSWORD`. La clé est la même
à chaque fabrication : les mises à jour s'installent par-dessus l'ancienne version, sans
désinstaller (les copies hors ligne des élèves sont conservées). Sans ce secret, l'APK est
signé avec une clé debug changeante (désinstallation obligatoire à chaque mise à jour).
Ne jamais perdre ce mot de passe ni changer ce fichier.

## IA intégrée pour créer les QCM (Gemini, gratuit)
Dans **Exercices → Créer un QCM avec une IA**, le prof tape l'énoncé ou joint une photo
ou un PDF, puis clique sur **Générer le QCM avec l'IA**. La fonction `generate-qcm`
envoie l'exercice à Gemini (Google) et renvoie un QCM corrigé, ouvert en brouillon :
le prof le relit avant de publier. Le copier-coller avec une IA externe reste
disponible en secours.

Mise en place : créer une clé gratuite sur https://aistudio.google.com/apikey,
la mettre dans le secret Supabase `GEMINI_API_KEY`, puis déployer la fonction
`generate-qcm`. La clé ne quitte jamais le serveur. Facultatif : `GEMINI_MODEL`
(par défaut `gemini-flash-latest`, secours `gemini-3.5-flash-lite`).

## Tests
```bash
cd app && flutter analyze && flutter test      # app
supabase/tests/run.sh                         # schéma SQL et règles d'accès (Postgres local)
```
