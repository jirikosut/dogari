-- Druhé kolo: ruční oprava zbylých názvů stanic s tituly (nalezeno kontrolním dotazem).
begin;
create temp table m (dirty text, clean text) on commit drop;
insert into m values
  ('Cevelob WORLD WINNER 2023,', 'Cevelob'),
  ('dei Monti del Keraton Klub.JCh.DE', 'dei Monti del Keraton'),
  ('Sanctus Rochus -CIB, SCh.SK ,GCh.CZ , RO', 'Sanctus Rochus'),
  ('Ch.It', null), ('Ch.It, A, SOC', null), ('GCh.RU,', null), ('GCh.UK,', null);   -- jen tituly, stanice neznámá

-- cíl: existující stanice s čistým názvem, jinak se špinavá přejmenuje
create temp table t on commit drop as
  select k.id as dirty_id, m.clean, (select c.id from public.kennels c where c.name = m.clean limit 1) as target_id
    from m join public.kennels k on k.name = m.dirty;

update public.dogs d set kennel_id = t.target_id from t where d.kennel_id = t.dirty_id and t.target_id is not null;
update public.dogs d set kennel_id = null from t where d.kennel_id = t.dirty_id and t.clean is null;
update public.kennels k set name = t.clean,
       slug = trim(both '-' from regexp_replace(lower(translate(t.clean, 'ÁČĎÉĚÍŇÓŘŠŤÚŮÝŽáčďéěíňóřšťúůýž', 'ACDEEINORSTUUYZacdeeinorstuuyz')), '[^a-z0-9]+', '-', 'g')) || '-' || left(k.id::text, 4)
  from t where k.id = t.dirty_id and t.clean is not null and t.target_id is null;
delete from public.kennels k using t where k.id = t.dirty_id and (t.target_id is not null or t.clean is null);
commit;
select name from public.kennels where name ~* '(ch\.|c\.i\.b|cib|jw|\d{2,})' order by name;
