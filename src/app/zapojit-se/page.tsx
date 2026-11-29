"use client";
import Link from "next/link";
import { useActionState } from "react";
import { submitSignup } from "../actions";
import { GROUPS } from "@/lib/dogs";

export default function Join() {
  const [state, action, pending] = useActionState(submitSignup, null);
  if (state?.ok)
    return (
      <main className="main" style={{ maxWidth: 720, margin: "0 auto", width: "100%" }}>
        <section className="panel welcome">
          <h1>Díky, že jsi s námi!</h1>
          <p>Tvoje odpověď nám moc pomůže. Pokud chceš účet, ozveme se ti e-mailem, jakmile ho připravíme.</p>
          <div className="row"><Link className="btn primary" href="/">Prohlédnout si Dogaře</Link></div>
        </section>
      </main>
    );
  return (
    <main className="main" style={{ maxWidth: 760, margin: "0 auto", width: "100%" }}>
      <section className="panel welcome">
        <h1>Pomoz nám postavit Dogaře</h1>
        <p style={{ maxWidth: "62ch" }}>
          Chceme jedno místo, kde najdeš rodokmen každé dogy, zdraví rodičů, výsledky z výstav i výcviku a štěňata přímo od chovatelů.
          Bez neaktuálních webů a bez dohledávání po skupinách. Řekni nám, co ti dnes chybí. Dvě minuty a hotovo.
        </p>
      </section>
      <form action={action} className="panel stack">
        <div className="fgrid">
          <label className="f">Jméno a příjmení *<input name="name" required /></label>
          <label className="f">E-mail *<input name="email" type="email" required /></label>
          <label className="f">Telefon<input name="phone" /></label>
          <label className="f">Jsem…
            <select name="role" defaultValue="chovatel">
              <option value="chovatel">chovatel/ka</option><option value="majitel">majitel/ka dogy</option>
              <option value="zajemce">zájemce o štěně</option><option value="jine">jiné (rozhodčí, klub, příznivec)</option>
            </select>
          </label>
          <label className="f">Chovatelská stanice<input name="kennel_name" placeholder="pokud máš" /></label>
          <label className="f">Moji psi<input name="dog_names" placeholder="jména, klidně volací" /></label>
        </div>
        <div className="f" style={{ display: "grid", gap: 6 }}>
          <span className="small muted">Jaké rázy tě zajímají</span>
          <div className="chips">
            {Object.entries(GROUPS).map(([g, n]) => (
              <label key={g} className="raz" style={{ cursor: "pointer" }}><input type="checkbox" name="colors" value={g} /><i className={`sw sw-${g}`} />{n}</label>
            ))}
          </div>
        </div>
        <label className="f">Co ti dnes chybí? Co dohledáváš složitě nebo vůbec?
          <textarea name="missing" placeholder="Třeba: zdraví rodičů u vrhu, kdo vyhrál minule, přehled potomků mého psa, kde jsou štěňata k mání…" />
        </label>
        <label className="f">Co bys na platformě používal/a nejvíc?
          <textarea name="would_use" placeholder="Profil stanice místo webu, plánování krytí, výsledky výstav, zkoušky a výcvik…" />
        </label>
        <input name="website" tabIndex={-1} autoComplete="off" style={{ position: "absolute", left: -9999 }} aria-hidden />
        <label className="check"><input type="checkbox" name="wants_account" defaultChecked /> Chci účet, abych mohl/a sám/sama spravovat údaje své stanice nebo svých psů</label>
        <label className="check"><input type="checkbox" name="consent" required /> Souhlasím se <Link href="/zasady" target="_blank">zpracováním osobních údajů</Link> za účelem kontaktu a založení účtu.</label>
        {state?.error && <div className="notice">{state.error}</div>}
        <button className="btn primary" disabled={pending}>{pending ? "Odesílám…" : "Odeslat"}</button>
      </form>
    </main>
  );
}
