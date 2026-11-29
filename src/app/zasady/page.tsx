export default function Privacy() {
  return (
    <main className="main" style={{ maxWidth: 760 }}>
      <section className="panel">
        <h1>Ochrana osobních údajů</h1>
        <p className="notice">Pracovní verze pro beta provoz. Před ostrým spuštěním ji doplň o identifikaci správce a nech ji zkontrolovat.</p>
        <h2>Kdo údaje zpracovává</h2>
        <p>Správcem je provozovatel platformy Dogaři [doplnit jméno / IČO a kontaktní e-mail].</p>
        <h2>Jaké údaje a proč</h2>
        <p><b>Chovatelské stanice:</b> název stanice, jméno chovatele, obec, kraj a kontakty zveřejňujeme, aby zájemci o štěňata mohli chovatele kontaktovat. Chovatel je může kdykoli upravit nebo požádat o skrytí kontaktu.</p>
        <p><b>Majitelé psů:</b> jméno majitele zveřejňujeme jen tehdy, když to majitel sám vyplní. Jinak ho vidí jen správce.</p>
        <p><b>Uživatelské účty:</b> e-mail, jméno a nepovinně telefon slouží k přihlášení a ke komunikaci o návrzích změn. Nejsou veřejné.</p>
        <p><b>Doklady k návrhům</b> (fotky průkazů původu, posudků): vidí je jen autor a správce, slouží k ověření údajů. Na požádání je smažeme.</p>
        <p><b>Formulář Zapojit se:</b> jméno, e-mail, telefon a odpovědi používáme k vyhodnocení zájmu a k založení účtu.</p>
        <h2>Jak dlouho</h2>
        <p>Účty a návrhy po dobu trvání účtu. Přihlášky z formuláře nejdéle 2 roky, pokud z nich nevznikne účet.</p>
        <h2>Tvoje práva</h2>
        <p>Máš právo na přístup, opravu, výmaz, omezení zpracování a námitku. Stačí napsat na [kontaktní e-mail]. Můžeš se také obrátit na Úřad pro ochranu osobních údajů.</p>
        <h2>Kde data jsou</h2>
        <p>Databáze běží u Supabase (servery v EU, Frankfurt), web u Vercelu. Přihlašovací e-maily odesílá Supabase.</p>
      </section>
    </main>
  );
}
