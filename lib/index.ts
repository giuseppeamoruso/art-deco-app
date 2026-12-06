// ============================================
// SUPABASE EDGE FUNCTION - ART DECÒ
// send-appointment-reminders
// ============================================
// Promemoria del giorno prima per ogni appuntamento di domani.
// Lanciata ogni giorno alle 17:00 UTC (18:00 ora italiana) dal cron
// "send-appointment-reminders-daily".
//
// Per ogni appuntamento:
//   1) push OneSignal (API v2) -> arriva anche ad app chiusa
//   2) se il push non parte (es. cliente senza subscription) ripiega su
//      notification_queue: l'app la mostra appena viene aperta.
//
// Secrets: ONESIGNAL_APP_ID, ONESIGNAL_REST_KEY (supabase secrets).
// SUPABASE_URL e SUPABASE_SERVICE_ROLE_KEY sono iniettati da Supabase.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const ONESIGNAL_APP_ID = (Deno.env.get("ONESIGNAL_APP_ID") ?? "").trim();
const ONESIGNAL_REST_KEY = (Deno.env.get("ONESIGNAL_REST_KEY") ?? "").trim();
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

interface AppointmentData {
  id: number;
  data: string;
  ora_inizio: string;
  user_id: number;
  USERS: { uid: string; nome: string; cognome: string };
  STYLIST: { descrizione: string };
  APPUNTAMENTI_SERVIZI: Array<{ SERVIZI: { descrizione: string } | null }>;
}

/**
 * Push OneSignal v2 indirizzato all'UTENTE (external_id = Firebase UID).
 * OneSignal lo consegna ai dispositivi attivi in quel momento; se non ce ne
 * sono risponde con id vuoto -> ritorniamo false e si usa la coda.
 * (Gli ID dispositivo salvati in user_tokens non si usano: contengono
 * installazioni vecchie che OneSignal accetta lo stesso senza consegnare.)
 */
async function sendPush(
  firebaseUid: string,
  title: string,
  message: string,
  data: Record<string, unknown>,
): Promise<boolean> {
  if (!ONESIGNAL_APP_ID || !ONESIGNAL_REST_KEY) {
    console.warn("⚠️ Secret OneSignal mancanti, push saltato");
    return false;
  }
  const body: Record<string, unknown> = {
    app_id: ONESIGNAL_APP_ID,
    target_channel: "push",
    include_aliases: { external_id: [firebaseUid] },
    headings: { en: title },
    contents: { en: message },
    priority: 10,
    data,
  };

  try {
    const res = await fetch("https://api.onesignal.com/notifications", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Key ${ONESIGNAL_REST_KEY}`,
      },
      body: JSON.stringify(body),
    });
    const result = await res.json().catch(() => ({}));
    // OneSignal risponde 200 anche quando non c'è nessun destinatario valido:
    // in quel caso l'id è vuoto. Lo consideriamo un push NON riuscito.
    const ok = res.ok && typeof result.id === "string" && result.id.length > 0;
    if (ok) {
      console.log(`✅ Push inviato (${result.id})`);
    } else {
      console.error(`❌ Push non inviato: ${res.status} ${JSON.stringify(result)}`);
    }
    return ok;
  } catch (err) {
    console.error("❌ Errore push:", err);
    return false;
  }
}

Deno.serve(async (_req) => {
  try {
    console.log("🚀 Invio promemoria appuntamenti Art Decò...");
    const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_KEY);

    // Domani, in ora italiana
    const tomorrowStr = new Intl.DateTimeFormat("en-CA", {
      timeZone: "Europe/Rome",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date(Date.now() + 24 * 60 * 60 * 1000));
    console.log(`📅 Appuntamenti per: ${tomorrowStr}`);

    const { data: appointments, error: queryError } = await supabase
      .from("APPUNTAMENTI")
      .select(`
        id,
        data,
        ora_inizio,
        user_id,
        USERS!inner(uid, nome, cognome),
        STYLIST!inner(descrizione),
        APPUNTAMENTI_SERVIZI(SERVIZI(descrizione))
      `)
      .eq("data", tomorrowStr)
      .is("deleted_at", null);

    if (queryError) throw queryError;

    if (!appointments || appointments.length === 0) {
      console.log("ℹ️ Nessun appuntamento per domani");
      return Response.json({ success: true, total: 0, pushed: 0, queued: 0 });
    }
    console.log(`📋 Trovati ${appointments.length} appuntamenti`);

    let pushed = 0;
    let queued = 0;
    let failed = 0;

    for (const appt of appointments as unknown as AppointmentData[]) {
      try {
        const services = (appt.APPUNTAMENTI_SERVIZI ?? [])
          .map((s) => s.SERVIZI?.descrizione)
          .filter(Boolean)
          .join(", ");
        const time = appt.ora_inizio.substring(0, 5);
        const title = "📅 Promemoria Appuntamento";
        const message =
          `Ciao ${appt.USERS.nome}! Domani hai appuntamento alle ${time} con ${appt.STYLIST.descrizione} per: ${services}`;

        const ok = await sendPush(
          appt.USERS.uid,
          title,
          message,
          { type: "appointment_reminder", appointment_id: appt.id, date: appt.data, time },
        );

        if (ok) {
          pushed++;
        } else {
          // Riserva: l'app mostrerà la notifica appena viene aperta
          const { error } = await supabase.from("notification_queue").insert({
            user_id: appt.user_id,
            title,
            body: message,
            type: "appointment_reminder",
            sent: false,
            read: false,
          });
          if (error) {
            failed++;
            console.error(`❌ Coda non scritta per #${appt.id}:`, error);
          } else {
            queued++;
          }
        }

        await new Promise((r) => setTimeout(r, 100));
      } catch (err) {
        failed++;
        console.error(`❌ Appuntamento #${appt.id}:`, err);
      }
    }

    console.log(
      `✅ Fine. Totale ${appointments.length}, push ${pushed}, in coda ${queued}, falliti ${failed}`,
    );
    return Response.json({ success: true, total: appointments.length, pushed, queued, failed });
  } catch (error) {
    console.error("💥 Errore generale:", error);
    return Response.json(
      { success: false, error: error instanceof Error ? error.message : String(error) },
      { status: 500 },
    );
  }
});
