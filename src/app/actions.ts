"use server";
import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { headers } from "next/headers";
import { createAdminClient, createClient, getSessionInfo } from "@/lib/supabase/server";

async function siteUrl() {
  if (process.env.NEXT_PUBLIC_SITE_URL) return process.env.NEXT_PUBLIC_SITE_URL;
  const h = await headers();
  return `${h.get("x-forwarded-proto") ?? "http"}://${h.get("host")}`;
}

// --- přihlášení magic linkem (jen pozvaní uživatelé, nové účty nezakládá)
export async function sendMagicLink(_: unknown, form: FormData) {
  const email = String(form.get("email") ?? "").trim().toLowerCase();
  if (!email.includes("@")) return { error: "Zadej platný e-mail." };
  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithOtp({
    email,
    options: { shouldCreateUser: false, emailRedirectTo: `${await siteUrl()}/auth/callback?next=/ucet` },
  });
  if (error) {
    if (/signups not allowed|not found|Signups/i.test(error.message))
      return { error: "Tenhle e-mail zatím nemá účet. Účty zakládáme na vyžádání, požádej o něj přes formulář Zapojit se." };
    if (/rate limit/i.test(error.message))
      return { error: "Odeslali jsme teď moc přihlašovacích e-mailů. Zkus to prosím za hodinu, nebo použij odkaz z dřívějšího e-mailu." };
    return { error: error.message };
  }
  return { ok: true };
}

export async function signOut() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/");
}

// --- souhlas se zpracováním údajů
export async function giveConsent(form: FormData) {
  const { supabase, user } = await getSessionInfo();
  if (!user) redirect("/prihlaseni");
  await supabase.from("profiles").update({
    gdpr_consent_at: new Date().toISOString(),
    display_name: String(form.get("display_name") ?? "").trim() || null,
    phone: String(form.get("phone") ?? "").trim() || null,
  }).eq("id", user.id);
  revalidatePath("/ucet");
}

// --- formulář z výzvy (veřejný)
export async function submitSignup(_: unknown, form: FormData) {
  const g = (k: string) => String(form.get(k) ?? "").trim() || null;
  if (!g("name") || !g("email")?.includes("@")) return { error: "Vyplň jméno a e-mail." };
  if (form.get("consent") !== "on") return { error: "Bez souhlasu se zpracováním údajů tě nemůžeme kontaktovat." };
  if (g("website")) return { ok: true }; // past na roboty
  const supabase = await createClient();
  const { error } = await supabase.from("signups").insert({
    name: g("name"), email: g("email")!.toLowerCase(), phone: g("phone"), role: g("role") ?? "jine",
    kennel_name: g("kennel_name"), dog_names: g("dog_names"), colors: form.getAll("colors").map(String),
    missing: g("missing"), would_use: g("would_use"), wants_account: form.get("wants_account") === "on", consent: true,
  });
  if (error) return { error: "Uložení se nepovedlo, zkus to prosím znovu." };
  return { ok: true };
}

// --- admin
async function requireAdmin() {
  const s = await getSessionInfo();
  if (!s.profile?.is_admin) throw new Error("Jen pro správce");
  return s;
}

export async function reviewRequest(form: FormData) {
  const { supabase } = await requireAdmin();
  const { error } = await supabase.rpc("review_change_request", {
    p_id: String(form.get("id")),
    p_approve: form.get("decision") === "approve",
    p_note: String(form.get("note") ?? "") || null,
    p_mark_verified: form.get("verified") === "on",
  });
  if (error) throw new Error(error.message);
  revalidatePath("/admin");
}

export async function inviteUser(form: FormData) {
  const { supabase } = await requireAdmin();
  const email = String(form.get("email") ?? "").trim().toLowerCase();
  const kennelId = String(form.get("kennel_id") ?? "") || null;
  const dogId = String(form.get("dog_id") ?? "") || null;
  const name = String(form.get("display_name") ?? "").trim() || undefined;
  const admin = createAdminClient();
  // pozvánka pošle e-mail s odkazem; pokud účet už existuje, jen ho najdeme
  let userId: string | undefined;
  const inv = await admin.auth.admin.inviteUserByEmail(email, {
    data: { display_name: name },
    redirectTo: `${await siteUrl()}/auth/callback?next=/ucet`,
  });
  if (inv.data?.user) userId = inv.data.user.id;
  else {
    const { data } = await supabase.from("profiles").select("id").eq("email", email).maybeSingle();
    userId = data?.id;
  }
  if (!userId) throw new Error(inv.error?.message ?? "Uživatele se nepodařilo založit");
  if (kennelId) await supabase.from("kennel_members").upsert({ kennel_id: kennelId, user_id: userId });
  if (dogId) await supabase.from("dog_owners").upsert({ dog_id: dogId, user_id: userId });
  const signupId = String(form.get("signup_id") ?? "");
  if (signupId) await supabase.from("signups").update({ status: "invited" }).eq("id", signupId);
  revalidatePath("/admin");
}

export async function setSignupStatus(form: FormData) {
  const { supabase } = await requireAdmin();
  await supabase.from("signups").update({ status: String(form.get("status")) }).eq("id", String(form.get("id")));
  revalidatePath("/admin");
}

// --- chovatel: nový vrh se štěňaty (rovnou, jako neověřený)
export async function createLitter(form: FormData) {
  const { supabase, user } = await getSessionInfo();
  if (!user) redirect("/prihlaseni");
  const g = (k: string) => String(form.get(k) ?? "").trim() || null;
  const n = (k: string) => (g(k) ? Number(g(k)) : null);
  const kennel_id = g("kennel_id")!;
  const { data: litter, error } = await supabase.from("litters").insert({
    kennel_id, letter: g("letter"), sire_id: g("sire_id"), dam_id: g("dam_id"), status: g("status") ?? "born",
    birth_date: g("birth_date"), expected_date: g("expected_date"), males: n("males"), females: n("females"),
    available_males: n("available_males"), available_females: n("available_females"), note: g("note"), created_by: user.id,
  }).select("id").single();
  if (error) throw new Error(error.message);
  // štěňata: řádky "Jméno;M/F;ráz"
  const pups = String(form.get("pups") ?? "").split("\n").map((l) => l.trim()).filter(Boolean);
  if (pups.length) {
    const { data: kennel } = await supabase.from("kennels").select("name").eq("id", kennel_id).single();
    const rows = pups.map((line) => {
      const [name, sex, color] = line.split(/[;,]/).map((x) => x?.trim());
      return {
        name: name.toLowerCase().includes((kennel?.name ?? "").toLowerCase()) ? name : `${name} ${kennel?.name ?? ""}`.trim(),
        call_name: name, sex: /^f|fena/i.test(sex ?? "") ? "F" : "M", color: color || null, kennel_id, litter_id: litter.id,
        sire_id: g("sire_id"), dam_id: g("dam_id"), birth_date: g("birth_date"), created_by: user.id,
      };
    });
    const { error: e2 } = await supabase.from("dogs").insert(rows);
    if (e2) throw new Error("Vrh je uložený, ale štěňata ne: " + e2.message);
  }
  const { data: k } = await supabase.from("kennels").select("slug").eq("id", kennel_id).single();
  redirect(`/stanice/${k?.slug}`);
}
