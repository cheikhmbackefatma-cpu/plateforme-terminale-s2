// Prévient les élèves d'une classe qu'une évaluation vient d'être publiée
// (notification Firebase Cloud Messaging envoyée au sujet « classe_<id> »),
// ou toutes les classes qu'une épreuve ou une correction BacSen est en ligne.
// Corps : { evaluation_id } ou { bac_paper_id, correction: true|false }.
//
// Secret à créer dans Supabase > Edge Functions > Secrets :
//   FIREBASE_SERVICE_ACCOUNT = contenu complet du fichier JSON du compte de service
//   (Firebase > Paramètres du projet > Comptes de service > Générer une clé privée).
import { createClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@5";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

type ServiceAccount = { client_email: string; private_key: string; project_id: string };

/** Jeton d'accès Google (OAuth 2) à partir du compte de service. */
async function googleAccessToken(sa: ServiceAccount): Promise<string> {
  const key = await importPKCS8(sa.private_key, "RS256");
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email)
    .setSubject(sa.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`OAuth Google : ${res.status} ${await res.text()}`);
  return (await res.json()).access_token as string;
}

function formatDate(iso: string): string {
  return new Date(iso).toLocaleString("fr-FR", {
    timeZone: "Africa/Dakar",
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);

  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) return json({ error: "Notifications non configurées" }, 501);

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who, error: whoError } = await admin.auth.getUser(token);
  if (whoError || !who?.user) return json({ error: "Session expirée, reconnectez-vous" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Requête invalide" }, 400);
  }

  // Notification d'essai, pour n'importe quel compte connecté : envoyée à son
  // propre sujet « essai_<id> », après 8 secondes (le temps de quitter l'app).
  if (body.test === true) {
    try {
      const sa = JSON.parse(raw) as ServiceAccount;
      const access = await googleAccessToken(sa);
      await new Promise((r) => setTimeout(r, 8000));
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            message: {
              topic: `essai_${who.user.id}`,
              notification: {
                title: "Essai BacEnPoche",
                body: "Les notifications fonctionnent sur ce téléphone.",
              },
              data: { essai: "1" },
              android: { priority: "HIGH" },
            },
          }),
        },
      );
      if (!res.ok) return json({ error: `FCM : ${res.status} ${await res.text()}` }, 502);
      console.log(`Essai envoyé via Firebase ${sa.project_id} à ${who.user.id}`);
      return json({ sent: true, project_id: sa.project_id, test: true });
    } catch (e) {
      return json({ error: String(e) }, 500);
    }
  }

  // Le reste est réservé au prof.
  const { data: me, error: meError } = await admin
    .from("profiles").select("role").eq("id", who.user.id).maybeSingle();
  if (meError) return json({ error: `Lecture du profil impossible : ${meError.message}` }, 500);
  if (me?.role !== "prof") return json({ error: "Réservé au prof" }, 403);

  // Une notification identique, envoyée à une ou plusieurs classes.
  let classIds: string[];
  let notification: { title: string; body: string };
  let data: Record<string, string>;
  if (body.bac_paper_id) {
    const { data: paper } = await admin
      .from("bac_papers")
      .select("id, year, session, subject")
      .eq("id", String(body.bac_paper_id))
      .maybeSingle();
    if (!paper) return json({ error: "Épreuve introuvable" }, 404);
    const { data: classes, error } = await admin.from("classes").select("id");
    if (error) return json({ error: `Lecture des classes impossible : ${error.message}` }, 500);
    classIds = (classes ?? []).map((c) => c.id as string);
    const session = paper.session === "remplacement" ? "session de remplacement" : "session normale";
    notification = {
      title: body.correction === true
        ? `BacSen : correction du bac ${paper.year}`
        : `BacSen : épreuve du bac ${paper.year}`,
      body: `${paper.subject}, ${session}. À consulter dans l'application.`,
    };
    data = { bac_paper_id: paper.id };
  } else {
    const { data: ev } = await admin
      .from("evaluations")
      .select("id, class_id, title, opens_at, published_at")
      .eq("id", String(body.evaluation_id ?? ""))
      .maybeSingle();
    if (!ev || !ev.published_at) return json({ error: "Évaluation introuvable ou non publiée" }, 404);
    classIds = [ev.class_id];
    notification = {
      title: "Nouveau devoir de maths",
      body: `${ev.title} : ouverture le ${formatDate(ev.opens_at)}. ` +
        "Téléchargez le sujet avec internet avant l'épreuve.",
    };
    data = { evaluation_id: ev.id };
  }

  try {
    const sa = JSON.parse(raw) as ServiceAccount;
    const access = await googleAccessToken(sa);
    for (const classId of classIds) {
      const res = await fetch(
        `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`,
        {
          method: "POST",
          headers: { Authorization: `Bearer ${access}`, "Content-Type": "application/json" },
          body: JSON.stringify({
            message: {
              topic: `classe_${classId}`,
              notification,
              data,
              android: { priority: "HIGH" },
            },
          }),
        },
      );
      if (!res.ok) return json({ error: `FCM : ${res.status} ${await res.text()}` }, 502);
    }
    // project_id renvoyé pour que l'app vérifie que la clé vient du même projet
    // Firebase qu'elle (sinon Firebase accepte l'envoi mais aucun téléphone ne
    // le reçoit). Visible aussi dans les journaux de la fonction.
    console.log(`Envoyé via Firebase ${sa.project_id} à ${classIds.length} classe(s)`);
    return json({ sent: true, project_id: sa.project_id, classes: classIds.length });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
