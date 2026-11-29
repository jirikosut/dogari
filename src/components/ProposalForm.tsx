"use client";
import Link from "next/link";
import { useState } from "react";
import { createClient } from "@/lib/supabase/client";
import { DogPicker } from "./DogPicker";
import { ENTITY_FIELDS, EVENT_KINDS, type Field } from "@/lib/dogs";

type Props = {
  entityType: string;
  entityId: string | null;                     // null = nový záznam
  current: Record<string, unknown>;            // aktuální hodnoty (u nového záznamu předvyplnění)
  names: Record<string, string>;               // id → jméno pro psy/stanice v current
  kennels: { id: string; name: string }[];
  events?: { id: string; name: string; event_date: string; kind: string }[];
  eventKind?: string;
  fixed?: Record<string, unknown>;             // pevné hodnoty (např. dog_id u vyšetření)
  title: string;
  backHref: string;
  userId: string;
};

export function ProposalForm(p: Props) {
  const def = ENTITY_FIELDS[p.entityType];
  const [files, setFiles] = useState<File[]>([]);
  const [busy, setBusy] = useState(false);
  const [done, setDone] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [eventMode, setEventMode] = useState<"existing" | "new">(p.events?.length ? "existing" : "new");

  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setErr(null);
    const fd = new FormData(e.currentTarget);
    const payload: Record<string, unknown> = {};
    for (const f of def.fields) {
      let v: unknown = fd.get(f.key);
      if (f.type === "bool") v = fd.get(f.key) === "on";
      else if (f.type === "number") v = v === "" || v == null ? null : Number(v);
      else v = v === "" || v == null ? null : String(v).trim();
      const cur = p.current[f.key] ?? (f.type === "bool" ? false : null);
      if (p.entityId ? v !== cur : v !== null && v !== false) payload[f.key] = v;
    }
    Object.assign(payload, p.fixed ?? {});
    if (p.entityType === "event_result") {
      if (eventMode === "existing") {
        const ev = fd.get("event_id");
        if (!ev) return setErr("Vyber akci, nebo zvol „akce tu ještě není“.");
        payload.event_id = ev;
      } else {
        const name = String(fd.get("ev_name") ?? "").trim(), date = String(fd.get("ev_date") ?? "");
        if (!name || !date) return setErr("Vyplň název a datum akce.");
        payload._new_event = { kind: fd.get("ev_kind"), name, event_date: date, place: String(fd.get("ev_place") ?? "").trim() || null, breed_id: "nemecka-doga" };
      }
    }
    if (p.entityType === "dog" && !p.entityId) {
      if (!payload.name || !payload.sex) return setErr("U nového psa vyplň aspoň celé jméno a pohlaví.");
      payload._i_am_owner = fd.get("i_am_owner") === "on";
    }
    const changed = Object.keys(payload).filter((k) => !k.startsWith("_") && !(p.fixed && k in p.fixed));
    if (p.entityId && changed.length === 0) return setErr("Nic jsi nezměnil.");
    setBusy(true);
    const supabase = createClient();
    const evidence: string[] = [];
    for (const f of files) {
      const path = `${p.userId}/${Date.now()}-${f.name.replace(/[^\w.-]+/g, "_")}`;
      const { error } = await supabase.storage.from("evidence").upload(path, f);
      if (error) { setBusy(false); return setErr(`Soubor ${f.name} se nepodařilo nahrát: ${error.message}`); }
      evidence.push(path);
    }
    const snapshot = p.entityId ? Object.fromEntries(changed.map((k) => [k, p.current[k] ?? null])) : null;
    const { error } = await supabase.from("change_requests").insert({
      entity_type: p.entityType, entity_id: p.entityId, op: p.entityId ? "update" : "create",
      payload, snapshot, evidence, note: String(fd.get("note") ?? "").trim() || null,
    });
    setBusy(false);
    if (error) return setErr(error.message);
    setDone(true);
  }

  if (done)
    return (
      <section className="panel">
        <h2>Díky, návrh je odeslaný</h2>
        <p>Správce ho zkontroluje a po schválení se změna objeví v databázi. Stav návrhu uvidíš v <Link href="/ucet">Mém účtu</Link>.</p>
        <div className="row"><Link className="btn primary" href={p.backHref}>Zpět</Link></div>
      </section>
    );

  return (
    <form className="panel stack" onSubmit={submit}>
      <h1>{p.title}</h1>
      <p className="muted small">
        {p.entityId ? "Změň jen to, co nesedí. Pole, na která nesáhneš, zůstanou beze změny." : "Vyplň, co víš. Zbytek můžeš doplnit později."} Návrh schvaluje správce. Když přiložíš doklad (průkaz původu, posudek, diplom), označí údaj jako ověřený.
      </p>

      {p.entityType === "event_result" && (
        <div className="panel" style={{ background: "var(--bg)" }}>
          <div className="row">
            <label className="check"><input type="radio" checked={eventMode === "existing"} onChange={() => setEventMode("existing")} disabled={!p.events?.length} /> akce už je v databázi</label>
            <label className="check"><input type="radio" checked={eventMode === "new"} onChange={() => setEventMode("new")} /> akce tu ještě není</label>
          </div>
          {eventMode === "existing" ? (
            <label className="f">Akce
              <select name="event_id" defaultValue="">
                <option value="">vyber…</option>
                {p.events?.map((e) => <option key={e.id} value={e.id}>{e.event_date} · {e.name}</option>)}
              </select>
            </label>
          ) : (
            <div className="fgrid">
              <label className="f">Druh<select name="ev_kind" defaultValue={p.eventKind ?? "show"}>{Object.entries(EVENT_KINDS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></label>
              <label className="f">Název akce<input name="ev_name" placeholder="např. Klubová výstava 2026" /></label>
              <label className="f">Datum<input name="ev_date" type="date" /></label>
              <label className="f">Místo<input name="ev_place" /></label>
            </div>
          )}
        </div>
      )}

      <div className="fgrid">
        {def.fields.map((f) => <FieldInput key={f.key} f={f} value={p.current[f.key]} names={p.names} kennels={p.kennels} />)}
      </div>

      {p.entityType === "dog" && !p.entityId && (
        <label className="check"><input type="checkbox" name="i_am_owner" /> Jsem majitel/ka tohoto psa (po schválení ho budeš spravovat)</label>
      )}

      <label className="f">Doklad (foto průkazu původu, posudku, diplomu; JPG, PNG nebo PDF do 10 MB)
        <input type="file" multiple accept="image/*,application/pdf" onChange={(e) => setFiles(Array.from(e.target.files ?? []))} />
      </label>
      <label className="f">Poznámka pro správce<textarea name="note" placeholder="Odkud údaj máš, co se změnilo…" /></label>
      {err && <div className="notice">{err}</div>}
      <div className="row">
        <button className="btn primary" disabled={busy}>{busy ? "Odesílám…" : "Odeslat ke schválení"}</button>
        <Link className="btn" href={p.backHref}>Zrušit</Link>
      </div>
    </form>
  );
}

function FieldInput({ f, value, names, kennels }: { f: Field; value: unknown; names: Record<string, string>; kennels: { id: string; name: string }[] }) {
  const v = value == null ? "" : String(value);
  if (f.type === "dog")
    return <label className="f">{f.label}<DogPicker name={f.key} sex={f.sex} value={v ? { id: v, name: names[v] ?? v } : null} /></label>;
  if (f.type === "kennel")
    return <label className="f">{f.label}<select name={f.key} defaultValue={v}><option value="">–</option>{kennels.map((k) => <option key={k.id} value={k.id}>{k.name}</option>)}</select></label>;
  if (f.type === "select")
    return <label className="f">{f.label}<select name={f.key} defaultValue={v}><option value="">–</option>{f.options!.map(([k, l]) => <option key={k} value={k}>{l}</option>)}</select></label>;
  if (f.type === "bool")
    return <label className="check" style={{ alignSelf: "end" }}><input type="checkbox" name={f.key} defaultChecked={value === true} /> {f.label}</label>;
  if (f.type === "textarea")
    return <label className="f" style={{ gridColumn: "1 / -1" }}>{f.label}<textarea name={f.key} defaultValue={v} /></label>;
  return <label className="f">{f.label}<input name={f.key} type={f.type} defaultValue={v} /></label>;
}
