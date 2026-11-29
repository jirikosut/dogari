-- Převzatá data (KCHND, weby stanic, facebookové skupiny) vidí jen přihlášení uživatelé.
-- Data od komunity a ukázková data zůstávají veřejná. Nahrazuje politiku z migrace 3.
do $$
declare t text;
begin
  foreach t in array array['kennels', 'dogs', 'health_records', 'events', 'event_results'] loop
    execute format('drop policy if exists "%s: čte každý" on public.%I', t, t);
    execute format('drop policy if exists "%s: čte každý (KCHND jen přihlášení)" on public.%I', t, t);
    execute format('drop policy if exists "%s: čtení (převzatá jen přihl.)" on public.%I', t, t);
    execute format($p$create policy "%s: čtení (převzatá jen přihl.)" on public.%I for select
      using (coalesce(source, '') not in ('kchnd-import', 'web-stanice', 'facebook-skupina') or auth.uid() is not null)$p$, t, t);
  end loop;
end $$;
