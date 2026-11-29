import Link from "next/link";
import { notFound } from "next/navigation";
import { getSessionInfo } from "@/lib/supabase/server";
import { DogCard, DogLink, Empty, Raz, Verified } from "@/components/ui";
import { COLORS, EVENT_KINDS, fmtDate, GROUPS, ageYears, type Dog } from "@/lib/dogs";

export const dynamic = "force-dynamic";

type Mini = Pick<Dog, "id" | "name" | "sex" | "birth_date" | "color" | "sire_id" | "dam_id">;

export default async function DogPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/.test(id)) notFound();
  const { supabase, user } = await getSessionInfo();
  const { data: dog } = await supabase.from("dogs").select("*, kennels(name, slug, breeder_name, email, phone, web)").eq("id", id).maybeSingle();
  if (!dog) notFound();

  // rodokmen: 3 generace po vrstvách
  const anc = new Map<string, Mini>();
  let layer = [dog.sire_id, dog.dam_id].filter(Boolean) as string[];
  for (let g = 0; g < 3 && layer.length; g++) {
    const { data } = await supabase.from("dogs").select("id,name,sex,birth_date,color,sire_id,dam_id").in("id", layer);
    (data ?? []).forEach((d) => anc.set(d.id, d));
    layer = (data ?? []).flatMap((d) => [d.sire_id, d.dam_id]).filter(Boolean) as string[];
  }
  const get = (i?: string | null) => (i ? anc.get(i) : undefined);
  const gen1 = [get(dog.sire_id), get(dog.dam_id)];
  const gen2 = gen1.flatMap((p) => [get(p?.sire_id), get(p?.dam_id)]);
  const gen3 = gen2.flatMap((p) => [get(p?.sire_id), get(p?.dam_id)]);

  const [health, results, kids, siblings, mine, pend, history] = await Promise.all([
    supabase.from("health_records").select("*").eq("dog_id", id).order("exam_date", { ascending: false }),
    supabase.from("event_results").select("*, events(id,name,kind,subtype,event_date,place)").eq("dog_id", id),
    supabase.from("dogs").select("*").or(`sire_id.eq.${id},dam_id.eq.${id}`).order("birth_date", { ascending: false }),
    dog.litter_id ? supabase.from("dogs").select("*").eq("litter_id", dog.litter_id).neq("id", id) : Promise.resolve({ data: [] }),
    user ? supabase.rpc("can_manage_dog", { d: id }) : Promise.resolve({ data: false }),
    supabase.from("pending_counts").select("pending").eq("entity_type", "dog").eq("entity_id", id).maybeSingle(),
    supabase.from("audit_log").select("at, op").eq("entity_type", "dog").eq("entity_id", id).order("at", { ascending: false }).limit(1),
  ]);
  const res = (results.data ?? []).sort((a, b) => b.events.event_date.localeCompare(a.events.event_date));
  const shows = res.filter((r) => r.events.kind === "show");
  const training = res.filter((r) => r.events.kind !== "show");
  const wins = shows.filter((r) => r.awards).length;
  const litters = new Set((kids.data ?? []).map((k) => k.birth_date)).size;
  const age = ageYears(dog.birth_date);
  const she = dog.sex === "F";
  const k = dog.kennels;

  const Node = ({ d, cls = "" }: { d?: Mini; cls?: string }) =>
    d ? (
      <Link className={`pn ${d.sex} ${cls}`} href={`/psi/${d.id}`} style={{ textDecoration: "none" }}>
        <b>{d.name}</b>
        <span className="small muted">{d.birth_date?.slice(0, 4) ?? "?"} · {d.color ? COLORS[d.color]?.label : "barva ?"}</span>
      </Link>
    ) : (
      <span className="pn none">neznámý</span>
    );

  return (
    <div className="cols">
      <main className="main">
        <section className="hero">
          <div className={`band g-${dog.color_group ?? ""}`} />
          <div className="in">
            <div className="logo" style={{ background: she ? "var(--chili)" : "#2c5a85" }}>{she ? "♀" : "♂"}</div>
            <div className="row between">
              <div>
                <h1>{dog.call_name || dog.name}</h1>
                <div className="muted">{dog.name}</div>
              </div>
              <div className="row">
                <Link className="btn primary" href={`/navrh?typ=dog&id=${id}`}>Navrhnout úpravu</Link>
              </div>
            </div>
            <div className="chips">
              <Raz color={dog.color} />
              {dog.color_group && <span className="chip">skupina {GROUPS[dog.color_group]}</span>}
              <Verified ok={dog.verified} />
              {pend.data?.pending ? <span className="chip warn">{pend.data.pending} návrh(y) změn čeká na schválení</span> : null}
            </div>
            {dog.breeding_approved && <div><span className="ribbon"><span className="rb">★</span>{she ? "Chovná fena" : "Chovný pes"}</span></div>}
            {dog.about && <p style={{ maxWidth: "65ch" }}>{dog.about}</p>}
            {!dog.about && mine.data && <p className="small muted">Napiš pár vět o povaze a příběhu {she ? "své feny" : "svého psa"}. Zájemci o štěňata to čtou nejdřív.</p>}
          </div>
        </section>

        <section className="panel">
          <div className="big">
            <div><b className="mono">{dog.death_date || dog.is_deceased ? "†" : age ?? "?"}</b><span>{dog.death_date || dog.is_deceased ? dog.is_deceased && !dog.death_date ? `nar. ${fmtDate(dog.birth_date)}` : `${fmtDate(dog.birth_date)} – ${fmtDate(dog.death_date)}` : `let · nar. ${fmtDate(dog.birth_date)}`}</span></div>
            <div><b className="mono">{shows.length}</b><span>výstavních startů</span></div>
            <div><b className="mono">{training.length}</b><span>zkoušek a soutěží</span></div>
            <div><b className="mono">{kids.data?.length ?? 0}</b><span>potomků ve {litters} vrzích</span></div>
          </div>
          <div className="kvs">
            <div><span>Číslo zápisu</span><b>{dog.reg_no || "–"}</b></div>
            <div><span>Chovatelská stanice</span><b>{k ? <Link href={`/stanice/${k.slug}`}>{k.name}</Link> : "–"}</b></div>
            {k?.breeder_name && <div><span>Chovatel</span><b>{k.breeder_name}</b></div>}
            {dog.owner_public_name && <div><span>Majitel</span><b>{dog.owner_public_name}</b></div>}
            {dog.titles && <div><span>Tituly</span><b>{dog.titles}</b></div>}
            {wins > 0 && <div><span>Ocenění z výstav</span><b>{wins}×</b></div>}
          </div>
        </section>

        <section className="panel">
          <h2>Rodokmen</h2>
          <div className="ped">
            <div className="col">{gen1.map((d, i) => <Node key={i} d={d} />)}</div>
            <div className="col">{gen2.map((d, i) => <Node key={i} d={d} />)}</div>
            <div className="col">{gen3.map((d, i) => <Node key={i} d={d} />)}</div>
          </div>
          {(!dog.sire_id || !dog.dam_id) && <p className="small muted">Chybí rodič? <Link href={`/navrh?typ=dog&id=${id}`}>Doplň ho návrhem</Link> a přilož fotku průkazu původu.</p>}
        </section>

        <section className="panel">
          <div className="row between"><h2>Zdraví</h2><Link className="btn small" href={`/navrh?typ=health_record&pes=${id}`}>+ Přidat vyšetření</Link></div>
          {health.data?.length ? (
            <div className="tw"><table><thead><tr><th>Vyšetření</th><th>Výsledek</th><th>Datum</th><th></th></tr></thead><tbody>
              {health.data.map((h) => (
                <tr key={h.id}><td>{h.kind}</td><td><b>{h.result}</b></td><td className="mono">{fmtDate(h.exam_date)}</td><td><Verified ok={h.verified} /></td></tr>
              ))}
            </tbody></table></div>
          ) : <Empty>Zatím bez záznamu. Výsledky vyšetření s doloženým posudkem jsou pro zájemce o štěňata to nejdůležitější.</Empty>}
        </section>

        <section className="panel">
          <div className="row between"><h2>Výstavy</h2><Link className="btn small" href={`/navrh?typ=event_result&pes=${id}&druh=show`}>+ Přidat výsledek</Link></div>
          {shows.length ? <ResultTable rows={shows} /> : <Empty>Zatím bez výstavních výsledků.</Empty>}
        </section>

        <section className="panel">
          <div className="row between"><h2>Výcvik, zkoušky a soutěže</h2><Link className="btn small" href={`/navrh?typ=event_result&pes=${id}&druh=exam`}>+ Přidat zkoušku</Link></div>
          {training.length ? <ResultTable rows={training} /> : <Empty>Zatím bez zkoušek. Dogy umí i poslušnost, coursing nebo canisterapii.</Empty>}
        </section>

        {(kids.data?.length ?? 0) > 0 && (
          <section className="panel"><h2>Potomci</h2><div className="grid">{(kids.data as Dog[]).map((d) => <DogCard key={d.id} d={d} />)}</div></section>
        )}
        {(siblings.data?.length ?? 0) > 0 && (
          <section className="panel"><h2>Sourozenci z vrhu</h2><div className="grid">{(siblings.data as Dog[]).map((d) => <DogCard key={d.id} d={d} />)}</div></section>
        )}
      </main>
      <aside>
        <div className="panel">
          <h3>Rodiče</h3>
          <div className="small">Otec: <DogLink dog={gen1[0]} /></div>
          <div className="small">Matka: <DogLink dog={gen1[1]} /></div>
        </div>
        {k && (
          <div className="panel">
            <h3>Kontakt na chovatele</h3>
            <div className="small"><Link href={`/stanice/${k.slug}`}><b>{k.name}</b></Link>{k.breeder_name ? ` · ${k.breeder_name}` : ""}</div>
            {k.email && <div className="small"><a href={`mailto:${k.email}`}>{k.email}</a></div>}
            {k.phone && <div className="small"><a href={`tel:${k.phone.replace(/\s/g, "")}`}>{k.phone}</a></div>}
          </div>
        )}
        <div className="panel">
          <h3>Je to tvůj pes?</h3>
          {mine.data ? (
            <p className="small">Spravuješ tohoto psa. Každá úprava jde přes návrh, ověřené údaje doložíš fotkou dokladu.</p>
          ) : (
            <p className="small muted">Majitelé a chovatelé mohou údaje sami doplňovat. <Link href="/zapojit-se">Požádej o účet</Link>, ověříme tě podle průkazu původu.</p>
          )}
          <Link className="btn" href={`/navrh?typ=dog&id=${id}`}>Navrhnout opravu</Link>
        </div>
        <div className="panel small muted">
          {history.data?.[0] ? `Naposledy změněno ${fmtDate(history.data[0].at)}.` : ""} Každá změna se zapisuje do historie i se jménem toho, kdo ji schválil.
        </div>
      </aside>
    </div>
  );
}

function ResultTable({ rows }: { rows: { id: string; class: string | null; grade: string | null; placement: number | null; points: number | null; awards: string | null; judge: string | null; verified: boolean; events: { id: string; name: string; kind: string; event_date: string; place: string | null } }[] }) {
  return (
    <div className="tw"><table><thead><tr><th>Datum</th><th>Akce</th><th>Třída</th><th>Výsledek</th><th>Rozhodčí</th></tr></thead><tbody>
      {rows.map((r) => (
        <tr key={r.id}>
          <td className="mono" style={{ whiteSpace: "nowrap" }}>{fmtDate(r.events.event_date)}</td>
          <td><Link href={`/akce/${r.events.id}`}>{r.events.name}</Link><div className="small muted">{EVENT_KINDS[r.events.kind]}{r.events.place ? ` · ${r.events.place}` : ""}</div></td>
          <td>{r.class ?? ""}</td>
          <td><b>{[r.grade, r.placement ? `${r.placement}.` : "", r.points ? `${r.points} b.` : ""].filter(Boolean).join(" ")}</b>{r.awards && <div className="small" style={{ color: "#8a6514" }}>{r.awards}</div>}</td>
          <td className="small">{r.judge ?? ""}</td>
        </tr>
      ))}
    </tbody></table></div>
  );
}
