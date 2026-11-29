import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { Verified } from "@/components/ui";

export const dynamic = "force-dynamic";

export default async function Kennels() {
  const supabase = await createClient();
  const { data: kennels } = await supabase.from("kennels").select("*, dogs!dogs_kennel_id_fkey(color_group), litters(status)").order("name");
  return (
    <main className="main">
      <section className="panel">
        <h1>Chovatelské stanice</h1>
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
