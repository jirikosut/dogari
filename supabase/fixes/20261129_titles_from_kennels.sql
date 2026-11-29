-- Oprava importu: tituly (C.I.B., JCh.CZ …) přilepené k názvu stanice a ke jménu psa.
-- Bezpečné spustit opakovaně. Týká se jen záznamů s source = 'kchnd-import'.
begin;

create or replace function pg_temp.strip_titles(s text) returns text language sql immutable as $$
  select trim(regexp_replace(s, '\s+(C\.?\s?I\.?\s?B|CIB|G?Ch|JCh|VCh|JW|ICh|MCh|Int\.?\s?Ch|Multi\s?Ch)\s?[.\-,].*$', '', 'i'))
$$;

-- 1) stanice: očištěný název
create temp table kfix on commit drop as
  select id, name, pg_temp.strip_titles(name) as clean
    from public.kennels where source = 'kchnd-import';

-- kanonická stanice pro každý očištěný název: ta, která už tak jmenuje, jinak libovolná první
create temp table kcanon on commit drop as
  select distinct on (clean) clean, id as canon_id
    from kfix order by clean, (name = clean) desc, id;

-- přepojit psy a vrhy z duplicitních stanic na kanonickou
update public.dogs d set kennel_id = c.canon_id
  from kfix f join kcanon c using (clean)
 where d.kennel_id = f.id and f.id <> c.canon_id;
update public.litters l set kennel_id = c.canon_id
  from kfix f join kcanon c using (clean)
 where l.kennel_id = f.id and f.id <> c.canon_id;
delete from public.kennels k using kfix f join kcanon c using (clean)
 where k.id = f.id and f.id <> c.canon_id
   and not exists (select 1 from public.kennel_members m where m.kennel_id = k.id);

-- přejmenovat kanonické stanice, které měly tituly v názvu
update public.kennels k
   set name = c.clean,
       slug = trim(both '-' from regexp_replace(lower(translate(c.clean,
                'ÁČĎÉĚÍŇÓŘŠŤÚŮÝŽáčďéěíňóřšťúůýžäöüÄÖÜß', 'ACDEEINORSTUUYZacdeeinorstuuyzaouAOUs')), '[^a-z0-9]+', '-', 'g'))
              || '-' || left(k.id::text, 4)
  from kcanon c
 where k.id = c.canon_id and k.name <> c.clean;

-- 2) psi: tituly ze jména přesunout do pole tituly
update public.dogs
   set titles = coalesce(nullif(titles, ''), substr(name, length(pg_temp.strip_titles(name)) + 2)),
       name = pg_temp.strip_titles(name)
 where source = 'kchnd-import' and name <> pg_temp.strip_titles(name);

commit;

select count(*) as stanic_po_oprave from public.kennels where source = 'kchnd-import';
