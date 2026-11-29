/* eslint-disable @typescript-eslint/no-explicit-any */
import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { DogLink, Raz } from "@/components/ui";
import { EVENT_KINDS, fmtDate, GROUPS, LITTER_STATUS } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function Home() {
  const supabase = await createClient();
  const [dogsC, kennelsC, littersQ, resultsQ, birthdaysQ] = await Promise.all([
    supabase.from("dogs").select("id", { count: "exact", head: true }),
    supabase.from("kennels").select("id", { count: "exact", head: true }),
    supabase.from("litters").select("*, kennels(name, slug), sire:dogs!litters_sire_id_fkey(id,name), dam:dogs!litters_dam_id_fkey(id,name)")
      .in("status", ["available", "planned", "born"]).order("created_at", { ascending: false }).limit(4),
    supabase.from("events").select("id,name,kind,event_date,place, event_results(*, dogs(id,name,call_name,sex,color))")
      .lte("event_date", new Date().toISOString().slice(0, 10)).order("event_date", { ascending: false }).limit(12),
    supabase.from("dogs").select("id,name,sex,birth_date").is("death_date", null).eq("is_deceased", false).not("birth_date", "is", null),
  ]);
  const results = (resultsQ.data ?? [])
    .flatMap((e) => (e.event_results ?? []).map((r: any) => ({ ...r, events: { id: e.id, name: e.name, kind: e.kind, event_date: e.event_date, place: e.place } })))
    .filter((r) => r.placement === 1 || r.awards || r.events.kind !== "show")
    .slice(0, 8);
  const today = new Date();
  const md = (d: string) => d.slice(5, 10);
  const soon = (birthdaysQ.data ?? [])
    .map((d) => {
      const next = new Date(`${today.getFullYear()}-${md(d.birth_date!)}`);
      if (next < new Date(today.toDateString())) next.setFullYear(today.getFullYear() + 1);
      return { ...d, next, age: next.getFullYear() - +d.birth_date!.slice(0, 4) };
    })
    .filter((d) => d.age > 0 && d.age < 14 && +d.next - +today < 45 * 864e5)
    .sort((a, b) => +a.next - +b.next)
    .slice(0, 4);

  return (
    <div className="cols">
      <main className="main">
        <section className="panel welcome">
          <h1>Všechny dogy na jednom místě</h1>
          <p style={{ maxWidth: "60ch" }}>
            Rodokmeny, vrhy, štěňata, výstavy i výcvik německých dog. Údaje tu nespravuje jeden úřad, ale chovatelé a
            majitelé sami. Každá změna je doložená a schválená, takže se na ni dá spolehnout.
          </p>
          <div className="row">
            <Link className="btn primary" href="/psi">Najít psa</Link>
            <Link className="btn" href="/stenata">Hledám štěně</Link>
            <Link className="btn" href="/zapojit-se">Jsem chovatel a chci se zapojit</Link>
          </div>
          <div className="big">
            <div><b className="mono">{dogsC.count ?? 0}</b><span>dog v databázi</span></div>
            <div><b className="mono">{kennelsC.count ?? 0}</b><span>chovatelských stanic</span></div>
            <div><b className="mono">{littersQ.data?.filter((l) => l.status === "available").length ?? 0}</b><span>vrhů se štěňaty k mání</span></div>
            <div><b className="mono">4</b><span>barevné rázy</span></div>
          </div>
        </section>

        <section className="panel">
          <div className="row between"><h2>Nové vrhy a plánovaná spojení</h2><Link className="small" href="/stenata">Všechna štěňata</Link></div>
          {(littersQ.data ?? []).map((l) => (
            <div key={l.id} className="post">
              <div className="av litter">🐾</div>
              <div>
                <div className="small muted">{l.status === "planned" ? `plánováno na ${fmtDate(l.expected_date)}` : `narozeno ${fmtDate(l.birth_date)}`} · {LITTER_STATUS[l.status]}</div>
                <div>
                  Stanice <Link href={`/stanice/${l.kennels?.slug}`}><b>{l.kennels?.name}</b></Link>, vrh {l.letter}: <DogLink dog={l.sire} /> × <DogLink dog={l.dam} />
                </div>
                {l.status === "available" && (
                  <div className="chips" style={{ marginTop: 4 }}>
                    <span className="chip ok">volní: {l.available_males ?? 0} psi, {l.available_females ?? 0} feny</span>
                  </div>
                )}
              </div>
            </div>
          ))}
        </section>

        <section className="panel">
          <h2>Čerstvé úspěchy</h2>
          {results.map((r) => (
            <div key={r.id} className="post">
              <div className={`av ${r.events.kind === "show" ? "show" : "train"}`}>{r.events.kind === "show" ? "🏆" : "🎯"}</div>
              <div>
                <div className="small muted">{fmtDate(r.events.event_date)} · {EVENT_KINDS[r.events.kind]} · <Link href={`/akce/${r.events.id}`}>{r.events.name}</Link>{r.events.place ? `, ${r.events.place}` : ""}</div>
                <div>
                  <b><DogLink dog={r.dogs} /></b> {r.dogs?.sex === "F" ? "získala" : "získal"}{" "}
                  <b>{[r.grade, r.placement ? `${r.placement}. místo` : "", r.points ? `${r.points} bodů` : "", r.awards].filter(Boolean).join(", ")}</b>
                  {r.class ? ` (${r.class})` : ""}.
                </div>
                <div className="chips" style={{ marginTop: 4 }}><Raz color={r.dogs?.color ?? null} /></div>
              </div>
            </div>
          ))}
        </section>
      </main>
      <aside>
        <div className="panel">
          <h3>Procházet podle rázu</h3>
          {Object.entries(GROUPS).map(([g, n]) => (
            <Link key={g} className="raz" style={{ fontSize: 14, padding: "6px 12px 6px 6px" }} href={`/psi?raz=${g}`}><i className={`sw sw-${g}`} />{n}</Link>
          ))}
        </div>
        {soon.length > 0 && (
          <div className="panel">
            <h3>Brzy slaví narozeniny 🎂</h3>
            {soon.map((d) => (
              <div key={d.id} className="small"><DogLink dog={d} /> · {d.age} let ({fmtDate(d.next.toISOString())})</div>
            ))}
          </div>
        )}
        <div className="panel">
          <h3>Chybí tu tvůj pes nebo stanice?</h3>
          <p className="small muted">Chovatelům a majitelům zakládáme účty na vyžádání. Pak můžeš sám opravovat údaje, přidávat vrhy, zdraví i výsledky.</p>
          <Link className="btn primary" href="/zapojit-se">Chci účet</Link>
        </div>
        <div className="panel small muted">Beta verze běží na ukázkových datech. Jména stanic, psů i výsledky jsou vymyšlené.</div>
      </aside>
    </div>
  );
}
