-- Data importovaná z KCHND vidí jen přihlášení (pozvaní) uživatelé.
-- Data od komunity a ukázková data zůstávají veřejná.
do $$
declare t text;
begin
  foreach t in array array['kennels', 'dogs', 'health_records', 'events', 'event_results'] loop
    execute format('drop policy if exists "%s: čte každý" on public.%I', t, t);
    execute format($p$create policy "%s: čte každý (KCHND jen přihlášení)" on public.%I for select
      using (source is distinct from 'kchnd-import' or auth.uid() is not null)$p$, t, t);
  end loop;
end $$;
