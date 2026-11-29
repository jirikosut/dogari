import Link from "next/link";
import { notFound } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { DogLink, Raz, Verified } from "@/components/ui";
import { EVENT_KINDS, fmtDate, GROUPS } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function EventPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/.test(id)) notFound();
  const supabase = await createClient();
  const { data: e } = await supabase.from("events").select("*, organizations(name, short_name)").eq("id", id).maybeSingle();
  if (!e) notFound();
  const { data: rows } = await supabase.from("event_results").select("*, dogs(id,name,sex,color,color_group)").eq("event_id", id);
  const groups: Record<string, typeof rows> = {};
  (rows ?? []).forEach((r) => ((groups[r.dogs?.color_group ?? "?"] ||= []) as NonNullable<typeof rows>).push(r));
  return (
    <main className="main">
      <section className="panel">
        <div className="small muted">{EVENT_KINDS[e.kind]}{e.subtype ? ` · ${e.subtype}` : ""}</div>
        <h1>{e.name}</h1>
        <div className="muted">{fmtDate(e.event_date)} · {e.place}{e.organizations ? ` · pořádá ${e.organizations.name}` : ""}</div>
        <div className="chips"><Verified ok={e.verified} /></div>
      </section>
      {Object.entries(groups).map(([g, list]) => (
        <section key={g} className="panel">
          <h2><i className={`sw sw-${g}`} /> {GROUPS[g] ?? "Ráz neuveden"}</h2>
          <div className="tw"><table><thead><tr><th>Pes</th><th>Třída</th><th>Výsledek</th><th>Ocenění</th><th>Rozhodčí</th></tr></thead><tbody>
            {(list ?? []).sort((a, b) => (a.placement ?? 99) - (b.placement ?? 99)).map((r) => (
              <tr key={r.id}>
                <td><DogLink dog={r.dogs} /><div><Raz color={r.dogs?.color ?? null} /></div></td>
                <td>{r.class}</td>
                <td><b>{[r.grade, r.placement ? `${r.placement}.` : "", r.points ? `${r.points} b.` : ""].filter(Boolean).join(" ")}</b></td>
                <td>{r.awards}</td>
                <td className="small">{r.judge}</td>
              </tr>
            ))}
          </tbody></table></div>
        </section>
      ))}
      <p className="small muted">Chybí tu tvůj pes? Výsledek přidáš na kartě psa přes „Přidat výsledek“ a přiložíš posudek nebo diplom. <Link href="/akce">Zpět na akce</Link></p>
    </main>
  );
}
