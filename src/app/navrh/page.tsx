import Link from "next/link";
import { getSessionInfo } from "@/lib/supabase/server";
import { ProposalForm } from "@/components/ProposalForm";
import { ENTITY_FIELDS } from "@/lib/dogs";

export const dynamic = "force-dynamic";
const TABLE: Record<string, string> = { dog: "dogs", kennel: "kennels", litter: "litters", health_record: "health_records", event_result: "event_results" };

export default async function Propose({ searchParams }: { searchParams: Promise<Record<string, string | undefined>> }) {
  const sp = await searchParams;
  const typ = sp.typ ?? "dog";
  const id = sp.id && /^[0-9a-f-]{36}$/.test(sp.id) ? sp.id : null;
  const pes = sp.pes && /^[0-9a-f-]{36}$/.test(sp.pes) ? sp.pes : null;
  if (!ENTITY_FIELDS[typ]) return <div className="panel">Neznámý typ záznamu.</div>;
  const { supabase, user, profile } = await getSessionInfo();
  const back = id && typ === "dog" ? `/psi/${id}` : pes ? `/psi/${pes}` : "/";

  if (!user)
    return (
      <section className="panel" style={{ maxWidth: 620 }}>
        <h1>Návrhy změn podávají přihlášení</h1>
        <p>Aby údaje v databázi byly spolehlivé, opravy a doplňky posílají chovatelé a majitelé s účtem. Účet založíme na vyžádání.</p>
        <div className="row"><Link className="btn primary" href="/prihlaseni">Přihlásit se</Link><Link className="btn" href="/zapojit-se">Požádat o účet</Link></div>
      </section>
    );
  if (!profile?.gdpr_consent_at)
    return (
      <section className="panel" style={{ maxWidth: 620 }}>
        <h1>Ještě jeden krok</h1>
        <p>Než pošleš první návrh, potvrď prosím v <Link href="/ucet">Mém účtu</Link> souhlas se zpracováním údajů.</p>
      </section>
    );

  let current: Record<string, unknown> = {};
  if (id) {
    const { data } = await supabase.from(TABLE[typ]).select("*").eq("id", id).maybeSingle();
    if (!data) return <div className="panel">Záznam nenalezen.</div>;
    current = data;
  }
  const dogIds = [current.sire_id, current.dam_id].filter(Boolean) as string[];
  const [kennels, parents, dog, events] = await Promise.all([
    supabase.from("kennels").select("id,name").order("name"),
    dogIds.length ? supabase.from("dogs").select("id,name").in("id", dogIds) : Promise.resolve({ data: [] }),
    pes ? supabase.from("dogs").select("id,name").eq("id", pes).maybeSingle() : Promise.resolve({ data: null }),
    typ === "event_result" ? supabase.from("events").select("id,name,event_date,kind").order("event_date", { ascending: false }).limit(150) : Promise.resolve({ data: [] }),
  ]);
  const names = Object.fromEntries((parents.data ?? []).map((d) => [d.id, d.name]));
  const what = ENTITY_FIELDS[typ].label.toLowerCase();
  const title = id ? `Úprava: ${String(current.name ?? current.letter ?? what)}` : dog.data ? `Nový záznam – ${what} · ${dog.data.name}` : `Nový záznam – ${what}`;
  const evKind = sp.druh === "exam" ? "exam" : "show";
  return (
    <main className="main" style={{ maxWidth: 900 }}>
      <ProposalForm
        entityType={typ}
        entityId={id}
        current={current}
        names={names}
        kennels={kennels.data ?? []}
        events={(events.data ?? []).filter((e) => (evKind === "show" ? e.kind === "show" : e.kind !== "show"))}
        eventKind={evKind}
        fixed={pes && !id ? { dog_id: pes } : undefined}
        title={title}
        backHref={back}
        userId={user.id}
      />
    </main>
  );
}
