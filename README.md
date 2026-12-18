# Plateforme d'évaluation – Maths Terminale S2 (bac sénégalais)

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
| 2 | Banque d'exercices, LaTeX, import des QCM générés par IA, relecture | à venir |
| 3 | Évaluations hors ligne : clé d'accès, paquet chiffré, chrono, synchronisation, notation serveur | à venir |
| 4 | Protections : mode avion, verrouillage d'écran, incidents | à venir |
| 5 | Études de fonction : photos de copie vers PDF, correction par grille | à venir |
| 6 | Grille de suivi, courbe de l'élève, tableau de bord | à venir |

## Mise en route (une seule fois)

### 1. Créer le projet Supabase (gratuit)
1. Créer un compte sur https://supabase.com puis un projet (région la plus proche : Europe).
2. **Authentication → Sign In / Providers** : désactiver *Allow new users to sign up*
   (seul le prof crée les comptes) et, dans *Email*, désactiver *Confirm email*.
3. **SQL Editor** : coller et exécuter `supabase/migrations/20261218000001_socle.sql`.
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

## Tests
```bash
cd app && flutter analyze && flutter test      # app
supabase/tests/run.sh                         # schéma SQL et règles d'accès (Postgres local)
```
