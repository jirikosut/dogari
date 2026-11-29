import Link from "next/link";
import { getSessionInfo } from "@/lib/supabase/server";
import { DogCard, Empty } from "@/components/ui";
import { GROUPS, type Dog } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function Dogs({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  const sp = await searchParams;
  const { supabase, user } = await getSessionInfo();
  let q = supabase.from("dogs").select("*").order("birth_date", { ascending: false, nullsFirst: false }).limit(120);
  if (sp.raz && GROUPS[sp.raz]) q = q.eq("color_group", sp.raz);
  if (sp.sex === "M" || sp.sex === "F") q = q.eq("sex", sp.sex);
  if (sp.chovni) q = q.eq("breeding_approved", true);
  if (sp.zijici) q = q.is("death_date", null).eq("is_deceased", false).gte("birth_date", new Date(Date.now() - 10 * 3.156e10).toISOString().slice(0, 10));
  if (sp.q) q = q.or(`name.ilike.%${sp.q.replace(/[%,()]/g, "")}%,call_name.ilike.%${sp.q.replace(/[%,()]/g, "")}%,reg_no.ilike.%${sp.q.replace(/[%,()]/g, "")}%`);
  const { data } = await q;
  const dogs = (data ?? []) as Dog[];
  const link = (patch: Record<string, string | undefined>) => {
    const p = new URLSearchParams(Object.entries({ ...sp, ...patch }).filter(([, v]) => v) as [string, string][]);
    return `/psi?${p}`;
  };
  return (
    <main className="main">
      <section className="panel">
        <h1>Psi</h1>
        {!user && <p className="small muted">Kompletní databázi s historickými záznamy vidí zatím jen přihlášení členové. <a href="/zapojit-se">Požádej o přístup</a>.</p>}
        <form className="row" action="/psi">
          <input name="q" defaultValue={sp.q} placeholder="Jméno, volací jméno nebo číslo zápisu" style={{ flex: "1 1 260px" }} />
          {sp.raz && <input type="hidden" name="raz" value={sp.raz} />}
          <button className="btn primary">Hledat</button>
        </form>
        <div className="chips">
          <Link className="raz" href={link({ raz: undefined })} style={!sp.raz ? { outline: "2px solid var(--ink)" } : {}}><i className="sw sw-all" />Všechny rázy</Link>
          {Object.entries(GROUPS).map(([g, n]) => (
            <Link key={g} className="raz" href={link({ raz: g })} style={sp.raz === g ? { outline: "2px solid var(--ink)" } : {}}><i className={`sw sw-${g}`} />{n}</Link>
          ))}
        </div>
        <div className="chips">
          <Link className="chip" href={link({ sex: sp.sex === "M" ? undefined : "M" })}>{sp.sex === "M" ? "✓ " : ""}psi</Link>
          <Link className="chip" href={link({ sex: sp.sex === "F" ? undefined : "F" })}>{sp.sex === "F" ? "✓ " : ""}feny</Link>
          <Link className="chip" href={link({ chovni: sp.chovni ? undefined : "1" })}>{sp.chovni ? "✓ " : ""}jen chovní</Link>
          <Link className="chip" href={link({ zijici: sp.zijici ? undefined : "1" })}>{sp.zijici ? "✓ " : ""}jen žijící</Link>
        </div>
      </section>
      {dogs.length ? <div className="grid">{dogs.map((d) => <DogCard key={d.id} d={d} />)}</div> : <div className="panel"><Empty>Nic jsme nenašli. Chybí tu pes? <Link href="/navrh?typ=dog">Navrhni ho přidat</Link>.</Empty></div>}
      <div className="row"><Link className="btn" href="/navrh?typ=dog">+ Přidat psa, který tu chybí</Link></div>
    </main>
  );
}
