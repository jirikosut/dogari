import type { Metadata } from "next";
import Link from "next/link";
import "./globals.css";
import { getSessionInfo } from "@/lib/supabase/server";
import { AuthHashHandler } from "@/components/AuthHashHandler";

export const metadata: Metadata = {
  title: "Dogaři – komunita chovatelů německých dog",
  description: "Rodokmeny, vrhy, štěňata, výstavy a výcvik německých dog na jednom místě. Data spravují sami chovatelé a majitelé.",
};

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const { user, profile, supabase } = await getSessionInfo();
  let pending = 0;
  if (profile?.is_admin) {
    const { count } = await supabase.from("change_requests").select("id", { count: "exact", head: true }).eq("status", "pending");
    pending = count ?? 0;
  }
  return (
    <html lang="cs">
      <head>
        <link rel="preconnect" href="https://fonts.googleapis.com" />
        {/* eslint-disable-next-line @next/next/no-page-custom-font */}
        <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,600;12..96,800&family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@500&display=swap" />
      </head>
      <body>
        <AuthHashHandler />
        <header className="top">
          <div className="in">
            <Link className="brand" href="/"><i />Dogaři</Link>
            <span className="proto">BETA</span>
            <nav>
              <Link href="/psi">Psi</Link>
              <Link href="/stanice">Stanice</Link>
              <Link href="/stenata">Štěňata</Link>
              <Link href="/akce">Výstavy a výcvik</Link>
              {profile?.is_admin && (
                <Link href="/admin">Ke schválení{pending > 0 && <span className="badge">{pending}</span>}</Link>
              )}
              {user ? <Link href="/ucet">Můj účet</Link> : <Link href="/prihlaseni">Přihlásit</Link>}
              <Link className="btn primary small" href="/zapojit-se">Zapojit se</Link>
            </nav>
          </div>
        </header>
        <div className="page">{children}</div>
        <footer>
          Dogaři jsou nezávislá komunitní databáze. Údaje doplňují chovatelé a majitelé, každou změnu schvaluje správce a
          u každého záznamu vidíš, jestli je doložený. · <Link href="/zasady">Ochrana osobních údajů</Link> ·{" "}
          <Link href="/zapojit-se">Napiš nám, co ti chybí</Link>
        </footer>
      </body>
    </html>
  );
}
