import Link from "next/link";
import { redirect } from "next/navigation";
import { getSessionInfo } from "@/lib/supabase/server";
import { giveConsent, signOut } from "../actions";
import { DogCard } from "@/components/ui";
import { ENTITY_FIELDS, fmtDate, type Dog } from "@/lib/dogs";

export const dynamic = "force-dynamic";
const ST: Record<string, [string, string]> = { pending: ["čeká na schválení", "warn"], approved: ["schváleno", "ok"], rejected: ["zamítnuto", "bad"] };

export default async function Account() {
  const { supabase, user, profile } = await getSessionInfo();
  if (!user) redirect("/prihlaseni");
  const [kennels, owned, requests] = await Promise.all([
    supabase.from("kennel_members").select("kennels(id, name, slug)").eq("user_id", user.id),
    supabase.from("dog_owners").select("dogs(*)").eq("user_id", user.id),
    supabase.from("change_requests").select("*").eq("created_by", user.id).order("created_at", { ascending: false }).limit(50),
  ]);
  const myKennels = (kennels.data ?? []).map((r) => r.kennels as unknown as { id: string; name: string; slug: string }).filter(Boolean);
  const myDogs = (owned.data ?? []).map((r) => r.dogs as unknown as Dog).filter(Boolean);

  return (
    <div className="cols">
      <main className="main">
        <section className="panel">
          <div className="row between"><h1>Můj účet</h1><form action={signOut}><button className="btn">Odhlásit</button></form></div>
          <div className="muted">{profile?.display_name} · {user.email}{profile?.is_admin ? " · správce" : ""}</div>
        </section>

        {!profile?.gdpr_consent_at && (
          <form action={giveConsent} className="panel stack">
            <h2>Vítej mezi Dogaři</h2>
            <p>Než začneš upravovat údaje, potvrď prosím, jak s tvými údaji naložíme.</p>
            <div className="fgrid">
              <label className="f">Jméno, které uvidí správce<input name="display_name" defaultValue={profile?.display_name ?? ""} /></label>
              <label className="f">Telefon (nepovinné, jen pro správce)<input name="phone" defaultValue={profile?.phone ?? ""} /></label>
            </div>
            <label className="check"><input type="checkbox" required /> Souhlasím se <Link href="/zasady" target="_blank">zpracováním osobních údajů</Link>. Jméno a kontakt chovatelské stanice budou veřejné, údaje majitele psa jen se souhlasem.</label>
            <button className="btn primary">Potvrdit a pokračovat</button>
          </form>
        )}

        {myKennels.map((k) => (
          <section key={k.id} className="panel">
            <div className="row between"><h2>Moje stanice: {k.name}</h2>
              <div className="row"><Link className="btn primary" href={`/ucet/vrh?stanice=${k.id}`}>+ Nový vrh</Link><Link className="btn" href={`/stanice/${k.slug}`}>Otevřít profil</Link><Link className="btn" href={`/navrh?typ=kennel&id=${k.id}`}>Upravit údaje</Link></div>
            </div>
          </section>
        ))}

        {myDogs.length > 0 && (
          <section className="panel"><h2>Moji psi</h2><div className="grid">{myDogs.map((d) => <DogCard key={d.id} d={d} />)}</div></section>
        )}

        {!myKennels.length && !myDogs.length && profile?.gdpr_consent_at && (
          <section className="panel">
            <h2>Zatím ti nic nepatří</h2>
            <p className="muted">Správce tě propojí s tvou stanicí nebo psem. Mezitím můžeš posílat opravy k jakémukoli psovi, nebo <Link href="/navrh?typ=dog">přidat psa, který tu chybí</Link>.</p>
          </section>
        )}

        <section className="panel">
          <h2>Moje návrhy</h2>
          {requests.data?.length ? (
            <div className="tw"><table><thead><tr><th>Podáno</th><th>Co</th><th>Změny</th><th>Stav</th></tr></thead><tbody>
              {requests.data.map((r) => (
                <tr key={r.id}>
                  <td className="mono">{fmtDate(r.created_at)}</td>
                  <td>{ENTITY_FIELDS[r.entity_type]?.label ?? r.entity_type}{r.op === "create" ? " (nový)" : ""}{r.entity_type === "dog" && (r.applied_entity_id || r.entity_id) ? <> · <Link href={`/psi/${r.applied_entity_id ?? r.entity_id}`}>otevřít</Link></> : null}</td>
                  <td className="small">{Object.keys(r.payload).filter((k) => !k.startsWith("_") && k !== "dog_id").join(", ")}</td>
                  <td><span className={`chip ${ST[r.status][1]}`}>{ST[r.status][0]}</span>{r.review_note && <div className="small muted">{r.review_note}</div>}</td>
                </tr>
              ))}
            </tbody></table></div>
          ) : <p className="small muted">Zatím žádné.</p>}
        </section>
      </main>
      <aside>
        <div className="panel small">
          <h3>Jak to funguje</h3>
          <p>1. Na kartě psa nebo stanice klikneš na „Navrhnout úpravu“.</p>
          <p>2. Přiložíš doklad (fotku průkazu původu, posudku, diplomu).</p>
          <p>3. Správce návrh zkontroluje a schválí. Doložené údaje dostanou štítek „ověřeno“.</p>
          <p className="muted">Nový vrh a štěňata své stanice přidáš rovnou, bez čekání.</p>
        </div>
      </aside>
    </div>
  );
}
