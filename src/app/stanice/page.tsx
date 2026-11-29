import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Verified } from "@/components/ui";

export const dynamic = "force-dynamic";

export default async function Kennels({ searchParams }: { searchParams: Promise<{ q?: string }> }) {
  const { q } = await searchParams;
  const supabase = await createClient();
  // u tisíců stanic ukazujeme jen ty se záznamy z posledních let, zbytek přes hledání
  let query = supabase.from("kennels").select("*, dogs!dogs_kennel_id_fkey(color_group), litters(status)").order("name").limit(60);
  if (q) query = query.ilike("name", `%${q.replace(/[%_,()]/g, "")}%`);
  else {
    const { data: recent } = await supabase.from("dogs").select("kennel_id").gte("birth_date", new Date(Date.now() - 4 * 3.156e10).toISOString().slice(0, 10)).not("kennel_id", "is", null).limit(2000);
    const ids = [...new Set((recent ?? []).map((r) => r.kennel_id))];
    query = query.in("id", ids.length ? ids.slice(0, 300) : ["00000000-0000-0000-0000-000000000000"]);
  }
  const { data: kennels } = await query;
  return (
    <main className="main">
      <section className="panel">
        <h1>Chovatelské stanice</h1>
        <form className="row" action="/stanice"><input name="q" defaultValue={q} placeholder="Hledat stanici podle názvu" style={{ flex: "1 1 260px" }} /><button className="btn primary">Hledat</button></form>
        {!q && <p className="small muted">Zobrazujeme stanice s odchovem za poslední 4 roky. Starší najdeš hledáním.</p>}
        <p className="muted">Profil stanice si chovatel spravuje sám: příběh, kontakty, vrhy a plánovaná spojení. Nemusí udržovat vlastní web.</p>
      </section>
      <div className="grid" style={{ gridTemplateColumns: "repeat(auto-fill, minmax(260px, 1fr))" }}>
        {(kennels ?? []).map((k) => {
          const groups = [...new Set((k.dogs ?? []).map((d: { color_group: string | null }) => d.color_group).filter(Boolean))] as string[];
          const avail = (k.litters ?? []).filter((l: { status: string }) => l.status === "available").length;
          return (
            <Link key={k.id} href={`/stanice/${k.slug}`} className="panel" style={{ textDecoration: "none" }}>
              <div className="row between"><h3>{k.name}</h3><span className="row">{groups.map((g) => <i key={g} className={`sw sw-${g}`} />)}</span></div>
              <div className="small muted">{[k.breeder_name, k.city, k.region].filter(Boolean).join(" · ")}</div>
              <div className="chips">
                {k.founded_year && <span className="chip">od roku {k.founded_year}</span>}
                <span className="chip">{k.dogs?.length ?? 0} psů</span>
                {avail > 0 && <span className="chip ok">štěňata k mání</span>}
                <Verified ok={k.verified} />
              </div>
            </Link>
          );
        })}
      </div>
      <div className="row"><Link className="btn" href="/zapojit-se">Chybí tu tvoje stanice? Napiš nám</Link></div>
    </main>
  );
}
