import Link from "next/link";
import { createClient } from "@/lib/supabase/server";
import { EVENT_KINDS, fmtDate } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function Events({ searchParams }: { searchParams: Promise<{ druh?: string }> }) {
  const { druh } = await searchParams;
  const supabase = await createClient();
  let q = supabase.from("events").select("*, organizations(short_name), event_results(count)").order("event_date", { ascending: false }).limit(200);
  if (druh === "show") q = q.eq("kind", "show");
  if (druh === "vycvik") q = q.in("kind", ["exam", "competition"]);
  const { data } = await q;
  return (
    <main className="main">
      <section className="panel">
        <h1>Výstavy a výcvik</h1>
        <p className="muted">Výstavy, bonitace, zkoušky i soutěže na jednom místě. Výsledky se propisují na kartu psa i stanice.</p>
        <div className="chips">
          <Link className="chip" href="/akce">{!druh ? "✓ " : ""}vše</Link>
          <Link className="chip" href="/akce?druh=show">{druh === "show" ? "✓ " : ""}výstavy</Link>
          <Link className="chip" href="/akce?druh=vycvik">{druh === "vycvik" ? "✓ " : ""}výcvik a soutěže</Link>
        </div>
      </section>
      <section className="panel">
        <div className="tw"><table><thead><tr><th>Datum</th><th>Akce</th><th>Druh</th><th>Pořadatel</th><th style={{ textAlign: "right" }}>Dog</th></tr></thead><tbody>
          {(data ?? []).map((e) => (
            <tr key={e.id}>
              <td className="mono" style={{ whiteSpace: "nowrap" }}>{fmtDate(e.event_date)}</td>
              <td><Link href={`/akce/${e.id}`}>{e.name}</Link><div className="small muted">{e.place}</div></td>
              <td>{EVENT_KINDS[e.kind]}{e.subtype ? <div className="small muted">{e.subtype}</div> : null}</td>
              <td className="small">{e.organizations?.short_name ?? ""}</td>
              <td className="mono" style={{ textAlign: "right" }}>{e.event_results?.[0]?.count ?? 0}</td>
            </tr>
          ))}
        </tbody></table></div>
      </section>
    </main>
  );
}
