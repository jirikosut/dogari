import Link from "next/link";
import { redirect } from "next/navigation";
import { getSessionInfo } from "@/lib/supabase/server";
import { createLitter } from "../../actions";
import { DogPicker } from "@/components/DogPicker";
import { COLORS, LITTER_STATUS } from "@/lib/dogs";

export const dynamic = "force-dynamic";

export default async function NewLitter({ searchParams }: { searchParams: Promise<{ stanice?: string }> }) {
  const { stanice } = await searchParams;
  const { supabase, user, profile } = await getSessionInfo();
  if (!user) redirect("/prihlaseni");
  const { data: mine } = await supabase.from("kennel_members").select("kennels(id, name)").eq("user_id", user.id);
  const kennels = (mine ?? []).map((r) => r.kennels as unknown as { id: string; name: string }).filter(Boolean);
  if (!kennels.length) return <section className="panel">Nový vrh může přidat jen chovatel propojený se stanicí. <Link href="/ucet">Zpět</Link></section>;
  if (!profile?.gdpr_consent_at) redirect("/ucet");
  return (
    <main className="main" style={{ maxWidth: 900 }}>
      <form action={createLitter} className="panel stack">
        <h1>Nový vrh</h1>
        <p className="muted small">Vrh se zobrazí hned (se štítkem „neověřeno“). Po doložení krycího listu ho správce ověří.</p>
        <div className="fgrid">
          <label className="f">Stanice<select name="kennel_id" defaultValue={stanice}>{kennels.map((k) => <option key={k.id} value={k.id}>{k.name}</option>)}</select></label>
          <label className="f">Písmeno vrhu<input name="letter" maxLength={3} required /></label>
          <label className="f">Stav<select name="status" defaultValue="born">{Object.entries(LITTER_STATUS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></label>
          <label className="f">Otec<DogPicker name="sire_id" sex="M" value={null} /></label>
          <label className="f">Matka<DogPicker name="dam_id" sex="F" value={null} /></label>
          <label className="f">Datum narození<input type="date" name="birth_date" /></label>
          <label className="f">Očekávaný termín (u plánovaného)<input type="date" name="expected_date" /></label>
          <label className="f">Počet psů<input type="number" name="males" min={0} /></label>
          <label className="f">Počet fen<input type="number" name="females" min={0} /></label>
          <label className="f">Volní psi<input type="number" name="available_males" min={0} /></label>
          <label className="f">Volné feny<input type="number" name="available_females" min={0} /></label>
        </div>
        <label className="f">Poznámka pro zájemce<textarea name="note" placeholder="Kdy budou štěňata k odběru, zdraví rodičů, jak vás kontaktovat…" /></label>
        <label className="f">Štěňata (nepovinné, jedno na řádek ve tvaru Jméno;M/F;ráz)
          <textarea name="pups" placeholder={"Arnošt;M;zihana\nAmálka;F;zluta"} />
          <span className="small">Rázy: {Object.keys(COLORS).join(", ")}</span>
        </label>
        <div className="row"><button className="btn primary">Uložit vrh</button><Link className="btn" href="/ucet">Zrušit</Link></div>
      </form>
    </main>
  );
}
