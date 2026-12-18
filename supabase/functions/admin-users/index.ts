// Fonction serveur réservée au prof-administrateur.
//   - create_student : crée un compte élève (e-mail ou téléphone) et le rattache à une classe
//   - reset_password : donne un nouveau mot de passe à un élève (utile pour les comptes
//     par téléphone, car l'envoi de SMS est payant)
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
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  // Vérifie que l'appelant est bien le prof.
  const caller = createClient(url, anonKey, {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
  });
  const { data: isProf, error: roleError } = await caller.rpc("is_prof");
  if (roleError || isProf !== true) return json({ error: "Réservé au prof" }, 403);

  const admin = createClient(url, serviceKey);
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "Requête invalide" }, 400);
  }

  const password = String(body.password ?? "");
  if (password.length < 8) {
    return json({ error: "Le mot de passe doit contenir au moins 8 caractères" }, 400);
  }

  switch (body.action) {
    case "create_student": {
      const fullName = String(body.full_name ?? "").trim();
      const id = normalizeIdentifier(String(body.identifier ?? ""));
      if (fullName.length < 2) return json({ error: "Nom trop court" }, 400);
      if (!id) return json({ error: "E-mail ou numéro de téléphone invalide" }, 400);

      const { data, error } = await admin.auth.admin.createUser({
        email: id.email,
        password,
        email_confirm: true,
        user_metadata: { full_name: fullName, phone: id.phone },
      });
      if (error) return json({ error: error.message }, 400);

      const classId = body.class_id ? String(body.class_id) : null;
      if (classId) {
        const { error: joinError } = await admin
          .from("class_members")
          .insert({ class_id: classId, student_id: data.user.id });
        if (joinError) return json({ error: joinError.message }, 400);
      }
      return json({ user_id: data.user.id });
    }

    case "reset_password": {
      const userId = String(body.user_id ?? "");
      const { data: profile } = await admin
        .from("profiles")
        .select("role")
        .eq("id", userId)
        .maybeSingle();
      if (!profile) return json({ error: "Élève introuvable" }, 404);
      if (profile.role !== "eleve") return json({ error: "Seuls les comptes élèves" }, 403);

      const { error } = await admin.auth.admin.updateUserById(userId, { password });
      if (error) return json({ error: error.message }, 400);
      return json({ ok: true });
    }

    default:
      return json({ error: "Action inconnue" }, 400);
  }
});
