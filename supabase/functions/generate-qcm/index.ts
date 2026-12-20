// Génère un QCM corrigé à partir d'un exercice, avec l'IA gratuite Gemini de Google.
// Réservé au prof. L'app envoie la consigne (même texte que le mode copier-coller)
// et, au besoin, la photo ou le PDF de l'énoncé. La réponse JSON de l'IA est lue
// par l'app, qui ouvre le QCM en brouillon : le prof le relit avant de publier.
//
// Secret à créer dans Supabase > Edge Functions > Secrets :
//   GEMINI_API_KEY = clé gratuite créée sur https://aistudio.google.com/apikey
// Facultatif : GEMINI_MODEL (par défaut gemini-flash-latest).
//
// La clé reste sur le serveur : elle n'est jamais dans l'application.
import { createClient } from "npm:@supabase/supabase-js@2";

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

const ALLOWED_MIME = new Set([
  "application/pdf",
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/heic",
  "image/heif",
]);
const MAX_FILES = 4;
// Taille totale des fichiers en base64 (environ 12 Mo de fichiers).
const MAX_BASE64 = 16_000_000;
const MAX_PROMPT = 30_000;
// Modèle de secours si le premier est saturé ou épuisé pour la journée.
const FALLBACK_MODEL = "gemini-flash-lite-latest";

type FilePart = { mime_type: string; data: string };

async function callGemini(
  model: string,
  key: string,
  prompt: string,
  files: FilePart[],
): Promise<Response> {
  return await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": key },
      body: JSON.stringify({
        contents: [{
          role: "user",
          parts: [
            ...files.map((f) => ({ inline_data: { mime_type: f.mime_type, data: f.data } })),
            { text: prompt },
          ],
        }],
        generationConfig: {
          responseMimeType: "application/json",
          temperature: 0.4,
        },
      }),
    },
  );
}

function geminiError(status: number, body: string): { message: string; status: number } {
  if (status === 429) {
    return {
      message: "L'IA gratuite a atteint sa limite pour le moment. Réessayez dans une minute, " +
        "ou demain si la limite du jour est atteinte. Vous pouvez aussi utiliser le copier-coller.",
      status: 429,
    };
  }
  if (status === 400 && /API key/i.test(body)) {
    return { message: "Clé de l'IA refusée : vérifiez le secret GEMINI_API_KEY dans Supabase.", status: 502 };
  }
  if (status === 403) {
    return { message: "Clé de l'IA refusée ou désactivée : créez-en une nouvelle sur Google AI Studio.", status: 502 };
  }
  if (status === 400 && /location|region|country/i.test(body)) {
    return { message: "L'IA gratuite n'est pas disponible depuis la région du serveur.", status: 502 };
  }
  return { message: `L'IA a répondu par une erreur (${status}). Réessayez.`, status: 502 };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Méthode non autorisée" }, 405);

  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) {
    return json({
      error: "L'IA n'est pas encore installée sur le serveur. Utilisez le copier-coller ci-dessous.",
      code: "not_configured",
    }, 501);
  }

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  // Réservé au prof.
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: who, error: whoError } = await admin.auth.getUser(token);
  if (whoError || !who?.user) return json({ error: "Session expirée, reconnectez-vous" }, 401);
  const { data: me, error: meError } = await admin
    .from("profiles").select("role").eq("id", who.user.id).maybeSingle();
  if (meError) return json({ error: `Lecture du profil impossible : ${meError.message}` }, 500);
  if (me?.role !== "prof") return json({ error: "Réservé au prof" }, 403);

  let prompt = "";
  let files: FilePart[] = [];
  try {
    const body = await req.json();
    prompt = String(body.prompt ?? "");
    files = Array.isArray(body.files) ? body.files : [];
  } catch {
    return json({ error: "Requête invalide" }, 400);
  }
  if (!prompt.trim() || prompt.length > MAX_PROMPT) {
    return json({ error: "Consigne vide ou trop longue" }, 400);
  }
  if (files.length > MAX_FILES) {
    return json({ error: `Joignez au plus ${MAX_FILES} fichiers` }, 400);
  }
  let total = 0;
  for (const f of files) {
    if (!f || typeof f.data !== "string" || !ALLOWED_MIME.has(String(f.mime_type))) {
      return json({ error: "Fichier non pris en charge : utilisez une photo ou un PDF" }, 400);
    }
    total += f.data.length;
  }
  if (total > MAX_BASE64) {
    return json({ error: "Fichiers trop lourds (12 Mo au plus). Réduisez le PDF ou la photo." }, 413);
  }

  const primary = Deno.env.get("GEMINI_MODEL") || "gemini-flash-latest";
  try {
    let res = await callGemini(primary, key, prompt, files);
    if ((res.status === 429 || res.status === 503 || res.status === 404) && primary !== FALLBACK_MODEL) {
      await res.body?.cancel();
      res = await callGemini(FALLBACK_MODEL, key, prompt, files);
    }
    const raw = await res.text();
    if (!res.ok) {
      console.error("Gemini", res.status, raw.slice(0, 500));
      const e = geminiError(res.status, raw);
      return json({ error: e.message }, e.status);
    }
    const data = JSON.parse(raw);
    const candidate = data?.candidates?.[0];
    const text = (candidate?.content?.parts ?? [])
      .map((p: { text?: string; thought?: boolean }) => (p.thought ? "" : p.text ?? ""))
      .join("")
      .trim();
    if (!text) {
      const reason = candidate?.finishReason ?? data?.promptFeedback?.blockReason ?? "inconnue";
      return json({ error: `L'IA n'a rien renvoyé (raison : ${reason}). Réessayez.` }, 502);
    }
    return json({ text });
  } catch (e) {
    return json({ error: `Appel à l'IA impossible : ${String(e)}` }, 500);
  }
});
