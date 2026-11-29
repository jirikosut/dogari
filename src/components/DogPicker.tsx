"use client";
import { useEffect, useState } from "react";
import { createClient } from "@/lib/supabase/client";

/** Výběr psa hledáním podle jména (funguje i při desetitisících psů). */
export function DogPicker({ name, value, label, sex, onChange }: {
  name: string; value: { id: string; name: string } | null; label?: string; sex?: "M" | "F"; onChange?: (v: { id: string; name: string } | null) => void;
}) {
  const [sel, setSel] = useState(value);
  const [q, setQ] = useState("");
  const [opts, setOpts] = useState<{ id: string; name: string; birth_date: string | null }[]>([]);
  useEffect(() => {
    if (q.length < 2) { setOpts([]); return; }
    const t = setTimeout(async () => {
      const s = createClient();
      let r = s.from("dogs").select("id,name,birth_date").ilike("name", `%${q.replace(/[%_]/g, "")}%`).limit(12);
      if (sex) r = r.eq("sex", sex);
      const { data } = await r;
      setOpts(data ?? []);
    }, 250);
    return () => clearTimeout(t);
  }, [q, sex]);
  const pick = (v: { id: string; name: string } | null) => { setSel(v); setQ(""); setOpts([]); onChange?.(v); };
  return (
    <div style={{ display: "grid", gap: 4, position: "relative" }}>
      <input type="hidden" name={name} value={sel?.id ?? ""} />
      {sel ? (
        <div className="row"><span className="chip">{sel.name}</span><button type="button" className="btn small" onClick={() => pick(null)}>změnit</button></div>
      ) : (
        <input value={q} onChange={(e) => setQ(e.target.value)} placeholder={label ?? "Začni psát jméno…"} />
      )}
      {opts.length > 0 && (
        <div className="panel" style={{ position: "absolute", top: "100%", left: 0, right: 0, zIndex: 3, gap: 2, padding: 6 }}>
          {opts.map((o) => (
            <button key={o.id} type="button" className="btn small" style={{ justifyContent: "flex-start", border: 0 }} onClick={() => pick(o)}>
              {o.name} <span className="muted">{o.birth_date?.slice(0, 4)}</span>
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
