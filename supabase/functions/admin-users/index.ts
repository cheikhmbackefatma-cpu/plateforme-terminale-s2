// Fonction serveur réservée au prof-administrateur.
//   - create_student  : crée un compte élève (e-mail ou téléphone) et le rattache à une classe
//   - create_students : idem pour une liste d'élèves (ajout en masse)
//   - reset_password  : donne un nouveau mot de passe provisoire à un élève
// Les élèves ne créent pas leur compte eux-mêmes. Le mot de passe donné par le prof est
// provisoire : l'app oblige l'élève à le changer à sa première connexion. Le prof envoie
// les identifiants à l'élève depuis l'app, par WhatsApp, SMS ou e-mail (gratuit).
//
// Déploiement : supabase functions deploy admin-users
// La clé service_role reste côté serveur (variable SUPABASE_SERVICE_ROLE_KEY fournie par Supabase).

import { createClient } from "npm:@supabase/supabase-js@2";

const PHONE_EMAIL_DOMAIN = Deno.env.get("PHONE_EMAIL_DOMAIN") ?? "tel.plateforme-s2.invalid";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** Même règle que l'app (lib/core/identifiant.dart). */
function normalizeIdentifier(raw: string): { email: string; phone: string | null } | null {
  const value = raw.trim();
  if (value.includes("@")) {
    return /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(value)
      ? { email: value.toLowerCase(), phone: null }
      : null;
  }
  let digits = value.replace(/[\s.\-()]/g, "");
  if (digits.startsWith("+")) digits = digits.slice(1);
  if (digits.startsWith("00")) digits = digits.slice(2);
  if (/^7\d{8}$/.test(digits)) digits = "221" + digits;
  if (!/^2217\d{8}$/.test(digits)) return null;
  return { email: `${digits}@${PHONE_EMAIL_DOMAIN}`, phone: digits };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Vérifie que l'appelant est bien le prof : jeton de session -> utilisateur -> rôle.
  // (Ne dépend que de la clé serveur, quelle que soit la génération des clés d'API.)
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who, error: whoError } = await admin.auth.getUser(token);
  if (whoError || !who?.user) return json({ error: "Session expirée, reconnectez-vous" }, 401);
  const { data: me, error: meError } = await admin
    .from("profiles").select("role").eq("id", who.user.id).maybeSingle();
  if (meError) return json({ error: `Lecture du profil impossible : ${meError.message}` }, 500);
  if (me?.role !== "prof") return json({ error: "Réservé au prof" }, 403);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Requête invalide" }, 400);
  }

  async function createStudent(
    fullNameRaw: unknown,
    identifierRaw: unknown,
    passwordRaw: unknown,
    classId: string | null,
  ): Promise<{ user_id: string } | { error: string }> {
    const fullName = String(fullNameRaw ?? "").trim();
    const password = String(passwordRaw ?? "");
    const id = normalizeIdentifier(String(identifierRaw ?? ""));
    if (fullName.length < 2) return { error: "Nom trop court" };
    if (!id) return { error: "E-mail ou numéro de téléphone invalide" };
    if (password.length < 8) return { error: "Mot de passe trop court (8 caractères minimum)" };

    const { data, error } = await admin.auth.admin.createUser({
      email: id.email,
      password,
      email_confirm: true,
      user_metadata: { full_name: fullName, phone: id.phone, must_change_password: true },
    });
    if (error) {
      return {
        error: error.message.includes("already")
          ? "Un compte existe déjà avec cet identifiant"
          : error.message,
      };
    }
    if (classId) {
      const { error: joinError } = await admin
        .from("class_members")
        .insert({ class_id: classId, student_id: data.user.id });
      if (joinError) return { error: joinError.message };
    }
    return { user_id: data.user.id };
  }

  switch (body.action) {
    case "create_student": {
      const result = await createStudent(
        body.full_name, body.identifier, body.password,
        body.class_id ? String(body.class_id) : null,
      );
      return "error" in result ? json(result, 400) : json(result);
    }

    case "create_students": {
      const students = Array.isArray(body.students) ? body.students : [];
      if (students.length === 0 || students.length > 200) {
        return json({ error: "Liste vide ou trop longue (200 élèves maximum)" }, 400);
      }
      const classId = body.class_id ? String(body.class_id) : null;
      const results = [];
      for (const s of students as Record<string, unknown>[]) {
        results.push({
          identifier: s.identifier,
          ...(await createStudent(s.full_name, s.identifier, s.password, classId)),
        });
      }
      return json({ results });
    }

    case "reset_password": {
      const userId = String(body.user_id ?? "");
      const password = String(body.password ?? "");
      if (password.length < 8) {
        return json({ error: "Mot de passe trop court (8 caractères minimum)" }, 400);
      }
      const { data: profile } = await admin
        .from("profiles")
        .select("role")
        .eq("id", userId)
        .maybeSingle();
      if (!profile) return json({ error: "Élève introuvable" }, 404);
      if (profile.role !== "eleve") return json({ error: "Seuls les comptes élèves" }, 403);

      const { error } = await admin.auth.admin.updateUserById(userId, { password });
      if (error) return json({ error: error.message }, 400);
      await admin.from("profiles").update({ must_change_password: true }).eq("id", userId);
      return json({ ok: true });
    }

    default:
      return json({ error: "Action inconnue" }, 400);
  }
});
