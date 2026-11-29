-- Práva: návštěvník čte, chovatel/majitel navrhuje změny, admin schvaluje.
-- Všechno hlídá databáze (row-level security), ne frontend.

-- ---------------------------------------------------------------------------
-- Pomocné funkce
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false)
$$;

create or replace function public.is_kennel_member(k uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.kennel_members where kennel_id = k and user_id = auth.uid())
$$;

create or replace function public.is_dog_owner(d uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.dog_owners where dog_id = d and user_id = auth.uid())
$$;

-- Smí uživatel u daného psa něco navrhovat jako "pověřená osoba"?
-- (majitel psa nebo chovatel stanice, ze které pes pochází)
create or replace function public.can_manage_dog(d uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or public.is_dog_owner(d)
      or exists (select 1 from public.dogs where id = d and kennel_id is not null and public.is_kennel_member(kennel_id))
$$;

create or replace function public.has_consent()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and gdpr_consent_at is not null)
$$;

-- ---------------------------------------------------------------------------
-- Profil se založí sám po prvním přihlášení
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, display_name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Uživatel nesmí sám sobě přidělit admina (prvního admina nastavíš v SQL editoru, tam auth.uid() je null)
create or replace function public.protect_profile()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.is_admin is distinct from old.is_admin and auth.uid() is not null and not public.is_admin() then
    raise exception 'Jen admin může měnit role';
  end if;
  return new;
end $$;
create trigger profiles_protect before update on public.profiles
  for each row execute function public.protect_profile();

-- ---------------------------------------------------------------------------
-- updated_at + audit všech změn katalogu
-- ---------------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;

create or replace function public.audit_row()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  ent text := case tg_table_name
    when 'dogs' then 'dog' when 'kennels' then 'kennel' when 'litters' then 'litter'
    when 'health_records' then 'health_record' when 'events' then 'event' when 'event_results' then 'event_result' end;
  cr uuid := nullif(current_setting('dogari.change_request', true), '')::uuid;
begin
  if tg_op = 'DELETE' then
    insert into public.audit_log (actor, entity_type, entity_id, op, old_data, change_request_id)
    values (auth.uid(), ent, old.id, 'delete', to_jsonb(old), cr);
    return old;
  elsif tg_op = 'UPDATE' then
    if to_jsonb(old) - 'updated_at' = to_jsonb(new) - 'updated_at' then return new; end if;
    insert into public.audit_log (actor, entity_type, entity_id, op, old_data, new_data, change_request_id)
    values (auth.uid(), ent, new.id, 'update', to_jsonb(old), to_jsonb(new), cr);
  else
    insert into public.audit_log (actor, entity_type, entity_id, op, new_data, change_request_id)
    values (auth.uid(), ent, new.id, 'insert', to_jsonb(new), cr);
  end if;
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['kennels', 'dogs', 'litters', 'health_records', 'events', 'event_results'] loop
    execute format('create trigger %I_touch before update on public.%I for each row execute function public.touch_updated_at()', t, t);
    execute format('create trigger %I_audit after insert or update or delete on public.%I for each row execute function public.audit_row()', t, t);
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Row-level security
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.kennels enable row level security;
alter table public.dogs enable row level security;
alter table public.litters enable row level security;
alter table public.health_records enable row level security;
alter table public.event_results enable row level security;
alter table public.events enable row level security;
alter table public.breeds enable row level security;
alter table public.organizations enable row level security;
alter table public.organization_breeds enable row level security;
alter table public.kennel_organizations enable row level security;
alter table public.kennel_members enable row level security;
alter table public.dog_owners enable row level security;
alter table public.change_requests enable row level security;
alter table public.audit_log enable row level security;
alter table public.signups enable row level security;

-- Katalog čte každý (i nepřihlášený). Zapisuje jen admin, ostatní přes návrhy.
do $$
declare t text;
begin
  foreach t in array array['kennels', 'dogs', 'litters', 'health_records', 'events', 'event_results'] loop
    execute format('create policy "%s: čte každý" on public.%I for select using (true)', t, t);
    execute format('create policy "%s: admin zapisuje" on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t, t);
  end loop;
end $$;

-- Číselníky plemen a organizací: čte každý, spravuje admin (zatím bez auditu)
do $$
declare t text;
begin
  foreach t in array array['breeds', 'organizations', 'organization_breeds', 'kennel_organizations'] loop
    execute format('create policy "%s: čte každý" on public.%I for select using (true)', t, t);
    execute format('create policy "%s: admin zapisuje" on public.%I for all to authenticated using (public.is_admin()) with check (public.is_admin())', t, t);
  end loop;
end $$;
create trigger organizations_touch before update on public.organizations for each row execute function public.touch_updated_at();

-- Výjimka pro novinky: chovatel sám založí vrh své stanice (zobrazí se jako "neověřeno").
create policy "litters: chovatel zakládá vrh své stanice" on public.litters
  for insert to authenticated
  with check (public.has_consent() and public.is_kennel_member(kennel_id) and verified = false and created_by = auth.uid());
create policy "litters: chovatel upravuje neověřený vrh" on public.litters
  for update to authenticated
  using (public.is_kennel_member(kennel_id) and verified = false)
  with check (public.is_kennel_member(kennel_id) and verified = false);

-- Profily: každý vidí jen svůj, admin všechny.
create policy "profiles: vlastní" on public.profiles for select to authenticated using (id = auth.uid() or public.is_admin());
create policy "profiles: úprava vlastního" on public.profiles for update to authenticated using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());

-- Vazby chovatel/majitel: vidí dotčený uživatel a admin, mění jen admin.
create policy "kennel_members: čtení" on public.kennel_members for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "kennel_members: admin" on public.kennel_members for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "dog_owners: čtení" on public.dog_owners for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "dog_owners: admin" on public.dog_owners for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Návrhy změn: podá každý přihlášený se souhlasem, vidí autor a admin.
create policy "cr: podání" on public.change_requests for insert to authenticated
  with check (created_by = auth.uid() and status = 'pending' and reviewed_by is null and public.has_consent());
create policy "cr: čtení" on public.change_requests for select to authenticated
  using (created_by = auth.uid() or public.is_admin());
create policy "cr: autor stáhne čekající" on public.change_requests for delete to authenticated
  using (created_by = auth.uid() and status = 'pending');
-- Schvaluje se jen funkcí review_change_request (žádný přímý update).

-- Historie: čte každý (transparentnost dat), zapisují jen triggery.
create policy "audit: čte každý" on public.audit_log for select using (true);

-- Přihlášky z výzvy: vložit může kdokoli, číst jen admin.
create policy "signups: vložení" on public.signups for insert to anon, authenticated with check (consent and status = 'new');
create policy "signups: admin čte" on public.signups for select to authenticated using (public.is_admin());
create policy "signups: admin mění" on public.signups for update to authenticated using (public.is_admin()) with check (public.is_admin());

-- Audit nechceme zveřejňovat celý: kontakty v old/new jsou stejně veřejné u stanic,
-- ale profily do auditu nejdou (nejsou auditované).

-- ---------------------------------------------------------------------------
-- Schválení / zamítnutí návrhu (jediná cesta, jak se návrh propíše do dat)
-- ---------------------------------------------------------------------------
-- Povolené sloupce pro každou entitu (nic jiného návrh nezmění)
create or replace function public.cr_allowed_columns(ent text)
returns text[] language sql immutable as $$
  select case ent
    when 'dog' then array['breed_id','name','call_name','sex','birth_date','death_date','is_deceased','color','reg_no','chip','kennel_id','sire_id','dam_id','litter_id','breeding_approved','titles','about','photo_url','owner_public_name']
    when 'kennel' then array['name','slug','country','breeder_name','region','city','email','phone','web','facebook','founded_year','about','logo_url']
    when 'litter' then array['kennel_id','letter','sire_id','dam_id','birth_date','expected_date','status','males','females','available_males','available_females','note']
    when 'health_record' then array['dog_id','kind','result','exam_date','examiner']
    when 'event' then array['kind','subtype','name','event_date','place','country','organizer_id','breed_id','url']
    when 'event_result' then array['event_id','dog_id','class','grade','placement','points','awards','judge']
  end
$$;

create or replace function public.review_change_request(p_id uuid, p_approve boolean, p_note text default null, p_mark_verified boolean default false)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  r public.change_requests;
  tbl text;
  cols text[];
  filtered jsonb;
  k text;
  sets text := '';
  new_id uuid;
begin
  if not public.is_admin() then raise exception 'Schvalovat může jen admin'; end if;
  select * into r from public.change_requests where id = p_id for update;
  if not found then raise exception 'Návrh neexistuje'; end if;
  if r.status <> 'pending' then raise exception 'Návrh už byl vyřízen'; end if;

  if not p_approve then
    update public.change_requests set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note where id = p_id;
    return null;
  end if;

  tbl := case r.entity_type when 'dog' then 'dogs' when 'kennel' then 'kennels' when 'litter' then 'litters'
           when 'health_record' then 'health_records' when 'event' then 'events' when 'event_result' then 'event_results' end;
  cols := public.cr_allowed_columns(r.entity_type);

  perform set_config('dogari.change_request', p_id::text, true);

  -- výsledek z akce, která v databázi ještě není: nejdřív založ akci
  if r.entity_type = 'event_result' and r.op = 'create' and (r.payload ->> 'event_id') is null and r.payload ? '_new_event' then
    insert into public.events (kind, subtype, name, event_date, place, organizer_id, breed_id, created_by, verified)
    select coalesce(e.kind, 'show'), e.subtype, e.name, e.event_date, e.place, e.organizer_id, e.breed_id, r.created_by, p_mark_verified
      from jsonb_populate_record(null::public.events, r.payload -> '_new_event') e
    returning id into new_id;
    r.payload := r.payload || jsonb_build_object('event_id', new_id);
  end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into filtered
    from jsonb_each(r.payload) where key = any (cols);
  if p_mark_verified then filtered := filtered || jsonb_build_object('verified', true); end if;
  if filtered = '{}'::jsonb then raise exception 'Návrh neobsahuje žádné povolené pole'; end if;

  if r.op = 'update' then
    for k in select jsonb_object_keys(filtered) loop
      sets := sets || format('%I = (jsonb_populate_record(null::public.%I, $1)).%I, ', k, tbl, k);
    end loop;
    execute format('update public.%I set %s updated_at = now() where id = $2 returning id', tbl, sets)
      into new_id using filtered, r.entity_id;
    if new_id is null then raise exception 'Záznam k úpravě neexistuje'; end if;
  else
    if tbl in ('dogs', 'litters', 'events') then filtered := filtered || jsonb_build_object('created_by', r.created_by); end if;
    select string_agg(format('%I', key), ', ') into sets from jsonb_object_keys(filtered) key;
    execute format('insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1) returning id', tbl, sets)
      into new_id using filtered;
    -- autor nového psa se stává jeho majitelem, pokud to tak v návrhu uvedl
    if tbl = 'dogs' and coalesce((r.payload ->> '_i_am_owner')::boolean, false) then
      insert into public.dog_owners (dog_id, user_id) values (new_id, r.created_by) on conflict do nothing;
    end if;
  end if;

  update public.change_requests
     set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now(), review_note = p_note, applied_entity_id = new_id
   where id = p_id;
  return new_id;
end $$;

revoke all on function public.review_change_request(uuid, boolean, text, boolean) from public, anon;
grant execute on function public.review_change_request(uuid, boolean, text, boolean) to authenticated;

-- Admin označí existující záznam jako ověřený (doložený dokumentem)
create or replace function public.set_verified(p_entity text, p_id uuid, p_verified boolean)
returns void language plpgsql security definer set search_path = public as $$
declare tbl text;
begin
  if not public.is_admin() then raise exception 'Jen admin'; end if;
  tbl := case p_entity when 'dog' then 'dogs' when 'kennel' then 'kennels' when 'litter' then 'litters'
           when 'health_record' then 'health_records' when 'event' then 'events' when 'event_result' then 'event_results' end;
  if tbl is null then raise exception 'Neznámá entita'; end if;
  execute format('update public.%I set verified = $1 where id = $2', tbl) using p_verified, p_id;
end $$;
revoke all on function public.set_verified(text, uuid, boolean) from public, anon;
grant execute on function public.set_verified(text, uuid, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Veřejné pohledy pro web
-- ---------------------------------------------------------------------------
-- Jména uživatelů u návrhů vidí admin; veřejně jen počet čekajících návrhů u psa
create or replace view public.pending_counts with (security_invoker = false) as
  select entity_type, entity_id, count(*)::int as pending
    from public.change_requests where status = 'pending' and entity_id is not null
   group by entity_type, entity_id;
grant select on public.pending_counts to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Úložiště: doklady k návrhům (soukromé) a fotky (veřejné)
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('evidence', 'evidence', false, 10485760, array['image/jpeg','image/png','image/webp','image/heic','application/pdf']),
  ('photos', 'photos', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy "evidence: nahrání do vlastní složky" on storage.objects for insert to authenticated
  with check (bucket_id = 'evidence' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "evidence: čte autor a admin" on storage.objects for select to authenticated
  using (bucket_id = 'evidence' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "photos: čte každý" on storage.objects for select using (bucket_id = 'photos');
create policy "photos: nahrání do vlastní složky" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- Chovatel může rovnou založit štěňata ke svému vrhu (neověřená, schválením je admin ověří)
create policy "dogs: chovatel zakládá štěňata své stanice" on public.dogs
  for insert to authenticated
  with check (public.has_consent() and kennel_id is not null and public.is_kennel_member(kennel_id)
              and verified = false and created_by = auth.uid());
create policy "dogs: chovatel upravuje svá neověřená štěňata" on public.dogs
  for update to authenticated
  using (kennel_id is not null and public.is_kennel_member(kennel_id) and verified = false and created_by = auth.uid())
  with check (kennel_id is not null and public.is_kennel_member(kennel_id) and verified = false and created_by = auth.uid());

-- ---------------------------------------------------------------------------
-- Výslovná oprávnění pro API role (pro případ, že projekt nemá automatické granty).
-- Co kdo skutečně smí, dál rozhoduje row-level security výše.
-- ---------------------------------------------------------------------------
grant usage on schema public to anon, authenticated;
grant select on all tables in schema public to anon, authenticated;
grant insert, update, delete on all tables in schema public to authenticated;
grant insert on public.signups to anon;
grant usage, select on all sequences in schema public to authenticated;
grant execute on all functions in schema public to anon, authenticated;
revoke execute on function public.review_change_request(uuid, boolean, text, boolean) from anon;
revoke execute on function public.set_verified(text, uuid, boolean) from anon;
