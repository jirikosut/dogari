import Link from "next/link";
import { notFound } from "next/navigation";
import { getSessionInfo } from "@/lib/supabase/server";
import { DogCard, DogLink, Raz, Verified } from "@/components/ui";
import { fmtDate, LITTER_STATUS, type Dog } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function Kennel({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const { supabase, user } = await getSessionInfo();
  const { data: k } = await supabase.from("kennels").select("*, kennel_organizations(organizations(name, short_name, web))").eq("slug", slug).maybeSingle();
  if (!k) notFound();
  const [dogsQ, littersQ, member] = await Promise.all([
    supabase.from("dogs").select("*").eq("kennel_id", k.id).order("birth_date", { ascending: false }),
    supabase.from("litters").select("*, sire:dogs!litters_sire_id_fkey(id,name), dam:dogs!litters_dam_id_fkey(id,name)").eq("kennel_id", k.id).order("birth_date", { ascending: false, nullsFirst: true }),
    user ? supabase.rpc("is_kennel_member", { k: k.id }) : Promise.resolve({ data: false }),
  ]);
  const dogs = (dogsQ.data ?? []) as Dog[];
  const colors = [...new Set(dogs.map((d) => d.color).filter(Boolean))] as string[];
  const alive = dogs.filter((d) => !d.death_date && !d.is_deceased && d.birth_date && Date.now() - Date.parse(d.birth_date) < 10 * 3.156e10);
  const initials = k.name.split(/\s+/).filter((w: string) => w.length > 2).slice(0, 2).map((w: string) => w[0].toUpperCase()).join("");
  const mainGroup = dogs.map((d) => d.color_group).filter(Boolean).sort((a, b) => dogs.filter((d) => d.color_group === b).length - dogs.filter((d) => d.color_group === a).length)[0];
  const byLitter = (lid: string) => dogs.filter((d) => d.litter_id === lid);

  return (
    <div className="cols">
      <main className="main">
        <section className="hero">
          <div className={`band g-${mainGroup ?? ""}`} />
          <div className="in">
            <div className="logo">{initials || "CHS"}</div>
            <div className="row between">
              <div>
                <h1>{k.name}</h1>
                <div className="muted">Chovatelská stanice německých dog{k.founded_year ? ` · od roku ${k.founded_year}` : ""}</div>
              </div>
              <div className="row">
                {member.data && <Link className="btn primary" href={`/ucet/vrh?stanice=${k.id}`}>+ Nový vrh</Link>}
                <Link className="btn" href={`/navrh?typ=kennel&id=${k.id}`}>Navrhnout úpravu</Link>
              </div>
            </div>
            <div className="chips">{colors.map((c) => <Raz key={c} color={c} />)}<Verified ok={k.verified} /></div>
            {k.about && <p style={{ maxWidth: "65ch" }}>{k.about}</p>}
          </div>
        </section>

        <section className="panel">
          <div className="big">
            <div><b className="mono">{dogs.length}</b><span>psů ze stanice</span></div>
            <div><b className="mono">{alive.length}</b><span>z nich žije</span></div>
            <div><b className="mono">{littersQ.data?.filter((l) => l.status !== "planned").length ?? 0}</b><span>vrhů</span></div>
            <div><b className="mono">{dogs.filter((d) => d.breeding_approved).length}</b><span>chovných jedinců</span></div>
          </div>
        </section>

        <section className="panel">
          <h2>Vrhy</h2>
          <div className="tl">
            {(littersQ.data ?? []).map((l) => (
              <div key={l.id} className="tli">
                <div className="l">{l.letter}</div>
                <div>
                  <b>Vrh {l.letter}</b> · {l.status === "planned" ? `plánováno na ${fmtDate(l.expected_date)}` : fmtDate(l.birth_date)} · <span className={`chip ${l.status === "available" ? "ok" : ""}`}>{LITTER_STATUS[l.status]}</span> {!l.verified && <span className="chip warn">neověřeno</span>}
                  <div className="small muted"><DogLink dog={l.sire} /> × <DogLink dog={l.dam} />{l.males != null ? ` · ${l.males} psů a ${l.females} fen` : ""}</div>
                  {l.note && <div className="small">{l.note}</div>}
                  <div className="chips" style={{ marginTop: 4 }}>{byLitter(l.id).map((p) => <Link key={p.id} className="chip" href={`/psi/${p.id}`}>{p.call_name || p.name}</Link>)}</div>
                </div>
              </div>
            ))}
          </div>
        </section>

        <section className="panel"><h2>Odchovanci</h2><div className="grid">{dogs.map((d) => <DogCard key={d.id} d={d} />)}</div></section>
      </main>
      <aside>
        <div className="panel">
          <h3>Kontakt</h3>
          {k.breeder_name && <div><b>{k.breeder_name}</b></div>}
          <div className="small muted">{[k.city, k.region].filter(Boolean).join(", ")}</div>
          {k.email && <div className="small"><a href={`mailto:${k.email}`}>{k.email}</a></div>}
          {k.phone && <div className="small"><a href={`tel:${k.phone.replace(/\s/g, "")}`}>{k.phone}</a></div>}
          {k.web && <div className="small"><a href={k.web} target="_blank" rel="noopener">{k.web.replace(/^https?:\/\//, "")}</a></div>}
          {k.email && <a className="btn primary" href={`mailto:${k.email}?subject=${encodeURIComponent("Zájem o štěně – " + k.name)}`}>Mám zájem o štěně</a>}
        </div>
        {(k.kennel_organizations ?? []).length > 0 && (
          <div className="panel">
            <h3>Členství</h3>
            {k.kennel_organizations.map((o: { organizations: { name: string; short_name: string } }, i: number) => <div key={i} className="small">{o.organizations.name} ({o.organizations.short_name})</div>)}
          </div>
        )}
        {member.data && <div className="panel okbox small">Tuhle stanici spravuješ. Nový vrh a štěňata přidáš hned, úpravy ostatních údajů jdou přes návrh.</div>}
      </aside>
    </div>
  );
}
