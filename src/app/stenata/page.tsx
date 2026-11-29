import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { DogLink, Raz, Verified } from "@/components/ui";
import { fmtDate, LITTER_STATUS } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function Puppies() {
  const supabase = await createClient();
  const { data } = await supabase
    .from("litters")
    .select("*, kennels(name, slug, breeder_name, email, phone, region), sire:dogs!litters_sire_id_fkey(id,name,color), dam:dogs!litters_dam_id_fkey(id,name,color), pups:dogs!dogs_litter_fk(id,name,call_name,sex,color)")
    .in("status", ["available", "planned", "born"])
    .order("status")
    .order("birth_date", { ascending: false, nullsFirst: false });
  const ids = (data ?? []).flatMap((l) => [l.sire?.id, l.dam?.id]).filter(Boolean);
  const { data: health } = ids.length ? await supabase.from("health_records").select("dog_id, kind, result, verified").in("dog_id", ids) : { data: [] };
  const h = (id?: string) => (health ?? []).filter((x) => x.dog_id === id);
  return (
    <main className="main">
      <section className="panel">
        <h1>Štěňata a plánované vrhy</h1>
        <p className="muted" style={{ maxWidth: "65ch" }}>
          Hledáš dogu? Tady jsou vrhy přímo od chovatelů, s rodokmenem a zdravím obou rodičů. Kontaktuj chovatele napřímo, platforma si nic nebere.
        </p>
      </section>
      {(data ?? []).map((l) => (
        <section key={l.id} className="panel">
          <div className="row between">
            <h2><Link href={`/stanice/${l.kennels?.slug}`}>{l.kennels?.name}</Link> · vrh {l.letter}</h2>
            <span className={`chip ${l.status === "available" ? "ok" : ""}`}>{LITTER_STATUS[l.status]}</span>
          </div>
          <div className="small muted">{l.status === "planned" ? `Očekávaný termín ${fmtDate(l.expected_date)}` : `Narozeno ${fmtDate(l.birth_date)}`} · {l.kennels?.breeder_name} · {l.kennels?.region} {!l.verified && <span className="chip warn">neověřeno</span>}</div>
          <div className="kvs">
            {[["Otec", l.sire], ["Matka", l.dam]].map(([lab, p]) => (
              <div key={lab as string}>
                <span>{lab as string}</span>
                <b><DogLink dog={p as { id: string; name: string }} /></b>
                <span className="chips"><Raz color={(p as { color: string } | null)?.color ?? null} /></span>
                <span>{h((p as { id: string } | null)?.id).map((x) => `${x.kind}: ${x.result}${x.verified ? " ✓" : ""}`).join(" · ") || "zdraví nedoloženo"}</span>
              </div>
            ))}
            {l.status === "available" && <div><span>Volná štěňata</span><b>{l.available_males ?? 0} psi, {l.available_females ?? 0} feny</b></div>}
          </div>
          {l.note && <p>{l.note}</p>}
          {l.pups?.length > 0 && <div className="chips">{l.pups.map((p: { id: string; call_name: string; name: string; color: string }) => <Link key={p.id} className="chip" href={`/psi/${p.id}`}>{p.call_name || p.name}</Link>)}</div>}
          <div className="row">
            {l.kennels?.email && <a className="btn primary" href={`mailto:${l.kennels.email}?subject=${encodeURIComponent(`Zájem o štěně z vrhu ${l.letter}`)}`}>Napsat chovateli</a>}
            {l.kennels?.phone && <a className="btn" href={`tel:${l.kennels.phone.replace(/\s/g, "")}`}>{l.kennels.phone}</a>}
          </div>
        </section>
      ))}
    </main>
  );
}
