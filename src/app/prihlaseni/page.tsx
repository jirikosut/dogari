"use client";
import Link from "next/link";
import { useActionState } from "react";
import { sendMagicLink } from "../actions";

export default function Login() {
  const [state, action, pending] = useActionState(sendMagicLink, null);
  return (
    <main className="main" style={{ maxWidth: 520, margin: "0 auto", width: "100%" }}>
      <section className="panel">
        <h1>Přihlášení</h1>
        {typeof window !== "undefined" && window.location.search.includes("chyba") && (
          <div className="notice">Přihlašovací odkaz už neplatí nebo byl použitý. Pošli si nový.</div>
        )}
        <p className="muted">Bez hesla. Pošleme ti na e-mail odkaz, kterým se přihlásíš.</p>
        {state?.ok ? (
          <div className="okbox">Odkaz je na cestě. Zkontroluj e-mail (i složku hromadné nebo spam).</div>
        ) : (
          <form action={action} className="stack">
            <label className="f">E-mail<input name="email" type="email" required autoComplete="email" /></label>
            {state?.error && <div className="notice">{state.error}</div>}
            <button className="btn primary" disabled={pending}>{pending ? "Posílám…" : "Poslat přihlašovací odkaz"}</button>
          </form>
        )}
        <p className="small muted">Účty zakládáme chovatelům a majitelům na vyžádání. Ještě ho nemáš? <Link href="/zapojit-se">Požádej o něj</Link>.</p>
      </section>
    </main>
  );
}
