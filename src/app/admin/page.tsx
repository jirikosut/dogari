import Link from "next/link";
import { redirect } from "next/navigation";
import { getSessionInfo } from "@/lib/supabase/server";
import { inviteUser, reviewRequest, setSignupStatus } from "../actions";
import { DogPicker } from "@/components/DogPicker";
import { COLORS, ENTITY_FIELDS, fmtDate } from "@/lib/dogs";

export const dynamic = "force-dynamic";
const TABLE: Record<string, string> = { dog: "dogs", kennel: "kennels", litter: "litters", health_record: "health_records", event_result: "event_results" };
const ROLE: Record<string, string> = { chovatel: "chovatel", majitel: "majitel", zajemce: "zájemce o štěně", jine: "jiné" };

export default async function Admin({ searchParams }: { searchParams: Promise<{ stav?: string }> }) {
  const { stav } = await searchParams;
  const { supabase, profile } = await getSessionInfo();
  if (!profile?.is_admin) redirect("/");
  const status = stav === "approved" || stav === "rejected" ? stav : "pending";
  const [reqs, signups, kennels] = await Promise.all([
    supabase.from("change_requests").select("*").eq("status", status).order("created_at", { ascending: status === "pending" }).limit(50),
    supabase.from("signups").select("*").order("created_at", { ascending: false }).limit(100),
    supabase.from("kennels").select("id,name").order("name"),
  ]);
  const list = reqs.data ?? [];
  // autoři, cílové záznamy a jména psů pro čitelný rozdíl
  const authorIds = [...new Set(list.map((r) => r.created_by))];
  const { data: authors } = authorIds.length ? await supabase.from("profiles").select("id, display_name, email").in("id", authorIds) : { data: [] };
  const targets: Record<string, string> = {};
  const owners = new Set<string>();
  for (const t of Object.keys(TABLE)) {
    const ids = list.filter((r) => r.entity_type === t && r.entity_id).map((r) => r.entity_id);
    if (!ids.length) continue;
    const { data } = await supabase.from(TABLE[t]).select("*").in("id", ids);
    (data ?? []).forEach((d) => (targets[d.id] = d.name ?? d.letter ?? d.kind ?? d.id));
  }
  const dogRefs = [...new Set(list.flatMap((r) => ["sire_id", "dam_id", "dog_id"].flatMap((k) => [r.payload?.[k], r.snapshot?.[k]])).filter(Boolean))];
  const { data: refDogs } = dogRefs.length ? await supabase.from("dogs").select("id,name").in("id", dogRefs) : { data: [] };
  const kname = Object.fromEntries((kennels.data ?? []).map((k) => [k.id, k.name]));
  const dname = Object.fromEntries((refDogs ?? []).map((d) => [d.id, d.name]));
  // vazby autor ↔ pes/stanice (je to pověřená osoba?)
  const { data: dOwn } = await supabase.from("dog_owners").select("dog_id,user_id").in("user_id", authorIds.length ? authorIds : ["00000000-0000-0000-0000-000000000000"]);
  const { data: kMem } = await supabase.from("kennel_members").select("kennel_id,user_id").in("user_id", authorIds.length ? authorIds : ["00000000-0000-0000-0000-000000000000"]);
  (dOwn ?? []).forEach((o) => owners.add(`${o.user_id}:${o.dog_id}`));
  (kMem ?? []).forEach((o) => owners.add(`${o.user_id}:${o.kennel_id}`));
  // podepsané odkazy na doklady (platí 1 hodinu)
  const allEvidence = list.flatMap((r) => r.evidence ?? []);
  const { data: signed } = allEvidence.length ? await supabase.storage.from("evidence").createSignedUrls(allEvidence, 3600) : { data: [] };
  const url = Object.fromEntries((signed ?? []).map((s) => [s.path, s.signedUrl]));

  const show = (k: string, v: unknown) => {
    if (v == null || v === "") return "–";
    if (k === "kennel_id") return kname[String(v)] ?? String(v);
    if (["sire_id", "dam_id", "dog_id"].includes(k)) return dname[String(v)] ?? String(v);
    if (k === "color") return COLORS[String(v)]?.label ?? String(v);
    if (typeof v === "boolean") return v ? "ano" : "ne";
    if (typeof v === "object") return JSON.stringify(v);
    return String(v);
  };
  const label = (t: string, k: string) => ENTITY_FIELDS[t]?.fields.find((f) => f.key === k)?.label ?? (k === "dog_id" ? "Pes" : k === "event_id" ? "Akce" : k === "_new_event" ? "Nová akce" : k);

  return (
    <main className="main">
      <section className="panel">
        <h1>Správa</h1>
        <div className="chips">
          <Link className="chip" href="/admin">{status === "pending" ? "✓ " : ""}čeká</Link>
          <Link className="chip" href="/admin?stav=approved">{status === "approved" ? "✓ " : ""}schválené</Link>
          <Link className="chip" href="/admin?stav=rejected">{status === "rejected" ? "✓ " : ""}zamítnuté</Link>
          <a className="chip" href="#ucty">přihlášky a účty ({(signups.data ?? []).filter((s) => s.status === "new").length} nových)</a>
        </div>
      </section>

      {list.length === 0 && <section className="panel"><p className="muted">Nic tu není. 🎉</p></section>}
      {list.map((r) => {
        const a = (authors ?? []).find((x) => x.id === r.created_by);
        const trusted = r.entity_id && owners.has(`${r.created_by}:${r.entity_id}`) || (r.payload?.dog_id && owners.has(`${r.created_by}:${r.payload.dog_id}`));
        const keys = Object.keys(r.payload).filter((k) => k !== "_i_am_owner");
        return (
          <section key={r.id} className={`panel prop ${r.status}`}>
            <div className="row between">
              <h3>
                {ENTITY_FIELDS[r.entity_type]?.label ?? r.entity_type} {r.op === "create" ? "· nový záznam" : <>· {r.entity_type === "dog" ? <Link href={`/psi/${r.entity_id}`}>{targets[r.entity_id] ?? "?"}</Link> : targets[r.entity_id] ?? "?"}</>}
              </h3>
              <span className="small muted">{fmtDate(r.created_at)} · {a?.display_name ?? a?.email ?? "?"} {trusted ? <span className="chip ok">majitel / chovatel</span> : <span className="chip">komunita</span>}</span>
            </div>
            <div className="diff">
              <b className="small">Pole</b><b className="small">{r.op === "update" ? "Teď" : ""}</b><b className="small">Návrh</b>
              {keys.map((k) => (
                <div key={k} style={{ display: "contents" }}>
                  <span>{label(r.entity_type, k)}</span>
                  <span className="old">{r.op === "update" ? show(k, r.snapshot?.[k]) : ""}</span>
                  <span className="new">{show(k, r.payload[k])}</span>
                </div>
              ))}
            </div>
            {r.payload._i_am_owner && <div className="small">Autor uvádí, že je majitel → po schválení dostane správu psa.</div>}
            {r.note && <div className="small"><b>Poznámka:</b> {r.note}</div>}
            <div className="chips">
              {(r.evidence ?? []).length ? r.evidence.map((p: string) => <a key={p} className="chip ok" href={url[p]} target="_blank" rel="noopener">📎 {p.split("/").pop()?.replace(/^\d+-/, "")}</a>) : <span className="chip warn">bez dokladu</span>}
            </div>
            {r.status === "pending" ? (
              <form action={reviewRequest} className="row">
                <input type="hidden" name="id" value={r.id} />
                <input name="note" placeholder="Poznámka pro autora (nepovinné)" style={{ flex: "1 1 240px" }} />
                <label className="check"><input type="checkbox" name="verified" defaultChecked={(r.evidence ?? []).length > 0} /> označit jako ověřené</label>
                <button className="btn primary" name="decision" value="approve">Schválit</button>
                <button className="btn danger" name="decision" value="reject">Zamítnout</button>
              </form>
            ) : <div className="small muted">Vyřízeno {fmtDate(r.reviewed_at)}{r.review_note ? ` · ${r.review_note}` : ""}</div>}
          </section>
        );
      })}

      <section className="panel" id="ucty">
        <h2>Pozvat uživatele</h2>
        <p className="small muted">Pošle e-mail s přihlašovacím odkazem a rovnou propojí účet se stanicí nebo psem.</p>
        <form action={inviteUser} className="fgrid">
          <label className="f">E-mail<input name="email" type="email" required /></label>
          <label className="f">Jméno<input name="display_name" /></label>
          <label className="f">Chovatel stanice<select name="kennel_id" defaultValue=""><option value="">–</option>{(kennels.data ?? []).map((k) => <option key={k.id} value={k.id}>{k.name}</option>)}</select></label>
          <label className="f">Majitel psa<DogPicker name="dog_id" value={null} /></label>
          <div style={{ alignSelf: "end" }}><button className="btn primary">Pozvat</button></div>
        </form>
      </section>

      <section className="panel">
        <h2>Přihlášky z výzvy</h2>
        <div className="tw"><table><thead><tr><th>Kdy</th><th>Kdo</th><th>Co jim chybí</th><th>Účet</th><th></th></tr></thead><tbody>
          {(signups.data ?? []).map((s) => (
            <tr key={s.id} style={s.status !== "new" ? { opacity: 0.6 } : {}}>
              <td className="mono">{fmtDate(s.created_at)}</td>
              <td><b>{s.name}</b> · {ROLE[s.role]}<div className="small">{s.email}{s.phone ? ` · ${s.phone}` : ""}</div><div className="small muted">{[s.kennel_name, s.dog_names].filter(Boolean).join(" · ")}</div></td>
              <td className="small">{s.missing}{s.would_use && <div className="muted">Používal by: {s.would_use}</div>}</td>
              <td>{s.wants_account ? <span className="chip ok">chce účet</span> : ""}<div className="small muted">{s.status}</div></td>
              <td>
                {s.wants_account && s.status === "new" && (
                  <form action={inviteUser} className="row">
                    <input type="hidden" name="email" value={s.email} /><input type="hidden" name="display_name" value={s.name} /><input type="hidden" name="signup_id" value={s.id} />
                    <select name="kennel_id" defaultValue="" style={{ width: 160 }}><option value="">bez stanice</option>{(kennels.data ?? []).map((k) => <option key={k.id} value={k.id}>{k.name}</option>)}</select>
                    <button className="btn small primary">Pozvat</button>
                  </form>
                )}
                {s.status === "new" && <form action={setSignupStatus}><input type="hidden" name="id" value={s.id} /><button className="btn small" name="status" value="done">vyřízeno</button></form>}
              </td>
            </tr>
          ))}
        </tbody></table></div>
      </section>
    </main>
  );
}
