"use client";
import { useEffect } from "react";
import { createClient } from "@/lib/supabase/client";

/** Pozvánky a odkazy ze Supabase dashboardu posílají tokeny v #hash. Tady je převezmeme. */
export function AuthHashHandler() {
  useEffect(() => {
    const h = new URLSearchParams(window.location.hash.slice(1));
    const access_token = h.get("access_token"), refresh_token = h.get("refresh_token");
    if (!access_token || !refresh_token) return;
    createClient().auth.setSession({ access_token, refresh_token }).then(({ error }) => {
      window.location.replace(error ? "/prihlaseni?chyba=1" : "/ucet");
    });
  }, []);
  return null;
}
