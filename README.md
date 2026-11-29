# Dogaři – komunitní databáze německých dog (PoC)

Web, kde chovatelé a majitelé sami spravují údaje o svých dogách: rodokmeny, vrhy, štěňata,
zdraví, výstavy i výcvik. Každá změna je návrh s doložením, správce ji schválí a vše se zapisuje do historie.

**Technika:** Supabase (databáze Postgres, přihlášení e-mailem bez hesla, úložiště dokladů) + Next.js na Vercelu.
Provoz pro stovky uživatelů vyjde na free tarifech na 0 Kč.

## Co umí

| Kdo | Co může |
|---|---|
| Návštěvník (bez přihlášení) | prohlížet psy, rodokmeny, stanice, štěňata, výstavy a výcvik; vyplnit formulář „Zapojit se“ |
| Přihlášený uživatel | posílat návrhy oprav a doplnění k čemukoli, s přiloženým dokladem |
| Chovatel (propojený se stanicí) | navíc rovnou založit vrh a štěňata své stanice (zobrazí se jako „neověřeno“) |
| Majitel (propojený se psem) | návrhy k jeho psovi jsou ve frontě označené jako „majitel / chovatel“ |
| Správce (admin) | schvaluje / zamítá návrhy, označuje údaje jako ověřené, zve uživatele a propojuje je se stanicí či psem, vidí přihlášky z výzvy |

Práva hlídá databáze (row-level security), ne web. I kdyby někdo obešel web, do dat přímo nezapíše.

**Datový model je připravený na růst:** plemena, organizace (kluby chovatelů, ČMKU, ČMKS, FCI; víc klubů na plemeno, různé země),
akce s typem (výstava, bonitace, zkouška, soutěž) a výsledky. Výcvik se eviduje stejně jako výstavy.

## Zprovoznění (asi 30 minut, potřebuješ jen prohlížeč)

### 1. Supabase (databáze a přihlášení)
1. Na [supabase.com](https://supabase.com) se přihlas (třeba přes GitHub) → **New project**.
   Název `dogari`, region **Central EU (Frankfurt)**, heslo databáze si ulož do správce hesel.
2. Po založení otevři **SQL Editor** → **New query** → vlož celý obsah souboru `supabase/setup_all.sql` → **Run**.
   Založí tabulky, práva a ukázková data (smyšlená).
3. **Authentication → Sign In / Providers → Email**: nech zapnuté. V **Authentication → Settings** vypni
   **Allow new users to sign up** (účty zakládá jen správce).
4. **Project Settings → API**: zkopíruj `Project URL`, `anon public` klíč a `service_role` klíč (ten je tajný).

### 2. Vercel (web)
1. Na [vercel.com](https://vercel.com) se přihlas přes GitHub → **Add New → Project** → vyber repozitář `dogari`.
2. V **Environment Variables** vyplň (viz `.env.example`):
   `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `NEXT_PUBLIC_SITE_URL` (adresa, kterou ti Vercel dá, např. `https://dogari.vercel.app`).
3. **Deploy**.
4. Zpátky v Supabase: **Authentication → URL Configuration** → Site URL = adresa z Vercelu, do Redirect URLs přidej `https://<tvoje-adresa>/auth/callback`.

### 3. První správce (ty)
1. Supabase → **Authentication → Users → Add user → Send invitation** → tvůj e-mail.
2. Klikni na odkaz v e-mailu (přihlásí tě na web).
3. Supabase → SQL Editor: `update profiles set is_admin = true where email = 'tvuj@email.cz';`
4. Na webu v **Můj účet** potvrď souhlas. Nahoře se objeví **Ke schválení**. Další lidi už zveš přímo z webu.

### 4. Před výzvou na Facebooku
- **E-maily:** vestavěné odesílání Supabase zvládne jen pár e-mailů za hodinu. Pro reálný provoz napoj SMTP
  (např. Resend nebo Brevo, free tarif stačí): Supabase → Authentication → Emails → SMTP Settings.
  Tam taky přelož šablony e-mailů do češtiny.
- **Zásady ochrany osobních údajů** (`/zasady`): doplň správce a kontakt.
- **Ukázková data:** pro ostré spuštění je smaž (`truncate dogs, kennels, litters, events cascade;`) nebo nech jako ukázku s upozorněním.

## Import vlastních dat (volitelné)

`scripts/import_dogy_sqlite.py` načte `dogy.sqlite` (stanice, psi s rodiči, výstavy, zdravotní příznaky).
Bez parametru `--souhlas-kchnd` nic neodešle, jen vypíše přehled. **Data pocházejí z KCHND, jejich veřejné
zveřejnění je právní riziko**, proto import spouštěj až po vyjasnění práv. Importované záznamy mají `source = 'kchnd-import'`
a jdou kdykoli smazat jedním příkazem.

## Pro vývoj
```
cp .env.example .env.local   # doplň klíče
npm install
npm run dev                  # http://localhost:3000
```
- `supabase/migrations/` schéma a práva, `supabase/seed.sql` ukázková data (generuje `scripts/gen_seed.py`)
- `test/rls_test.sql` test práv nad lokálním Postgresem (`test/supabase_shim.sql` napodobí Supabase)
