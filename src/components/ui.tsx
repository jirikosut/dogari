import Link from "next/link";
import { COLORS, year, type Dog } from "@/lib/dogs";

export function Raz({ color }: { color: string | null }) {
  const c = color ? COLORS[color] : null;
  return (
    <span className="raz">
      <i className={`sw sw-${c?.sw ?? ""}`} />
      {c?.label ?? "barva neuvedena"}
    </span>
  );
}

export function Verified({ ok }: { ok: boolean }) {
  return ok ? (
    <span className="chip ok" title="Údaje doložené dokumentem a schválené">✓ ověřeno</span>
  ) : (
    <span className="chip warn" title="Zadal chovatel nebo majitel, zatím nedoloženo">neověřeno</span>
  );
}

export function DogLink({ dog }: { dog?: Pick<Dog, "id" | "name"> | null }) {
  return dog ? <Link href={`/psi/${dog.id}`}>{dog.name}</Link> : <span className="muted">neznámý</span>;
}

export function DogCard({ d }: { d: Dog }) {
  return (
    <Link className={`dogc g-${d.color_group ?? ""}`} href={`/psi/${d.id}`}>
      {d.photo_url ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img className="ph" src={d.photo_url} alt={d.name} />
      ) : (
        <div className="ph">{d.sex === "F" ? "fena" : "pes"} · bez fotky</div>
      )}
      <b className={`sex-${d.sex}`}>{d.call_name || d.name}</b>
      <span className="small muted">
        {year(d.birth_date)}
        {d.death_date ? ` – ${year(d.death_date)}` : d.is_deceased ? " · †" : ""}
      </span>
      <span>
        <Raz color={d.color} />
      </span>
      <span className="chips">
        {d.breeding_approved && <span className="rib-s">★ chovn{d.sex === "F" ? "á" : "ý"}</span>}
        {!d.verified && <span className="chip warn">neověřeno</span>}
      </span>
    </Link>
  );
}

export function Empty({ children }: { children: React.ReactNode }) {
  return <p className="small muted" style={{ margin: 0 }}>{children}</p>;
}
