-- Dogaři: kompletní nastavení databáze (schéma, práva, ukázková data).
-- Vlož celé do Supabase → SQL Editor → Run. Spouštěj jen jednou na prázdném projektu.

-- Dogaři: komunitní databáze německých dog
-- Schéma: plemena a organizace, katalog (stanice, psi, vrhy, zdraví, akce a výsledky), uživatelé a role,
-- návrhy změn se schvalováním, audit, přihlášky z výzvy.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- Číselníky
-- ---------------------------------------------------------------------------
create type public.dog_color as enum (
  'zluta', 'zihana',                         -- skupina ZZ
  'cerna', 'plastova', 'skvrnita',           -- skupina CS
  'modra', 'cerna_z_modrych',                -- skupina M
  'sedy_tygr'                                -- skupina ST
);
create type public.dog_sex as enum ('M', 'F');
create type public.cr_status as enum ('pending', 'approved', 'rejected');
create type public.cr_op as enum ('create', 'update');
create type public.litter_status as enum ('planned', 'born', 'available', 'closed');

create or replace function public.color_group(c public.dog_color)
returns text language sql immutable as $$
  select case
    when c in ('zluta', 'zihana') then 'ZZ'
    when c in ('cerna', 'plastova', 'skvrnita') then 'CS'
    when c in ('modra', 'cerna_z_modrych') then 'M'
    when c = 'sedy_tygr' then 'ST'
  end
$$;

-- ---------------------------------------------------------------------------
-- Uživatelé
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text,
  email text,
  phone text,
  is_admin boolean not null default false,
  gdpr_consent_at timestamptz,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Plemena a organizace (připraveno na víc plemen, víc klubů a víc zemí)
-- ---------------------------------------------------------------------------
create table public.breeds (
  id text primary key,                 -- např. 'nemecka-doga'
  name text not null,
  fci_no int,
  created_at timestamptz not null default now()
);

create type public.org_type as enum (
  'breed_club',          -- klub chovatelů (jedno plemeno může mít víc klubů, v každé zemi jiné)
  'national_kennel',     -- národní kynologická organizace (ČMKU)
  'training_authority',  -- výcviková autorita (ČMKS ...)
  'international'        -- FCI, EuDDC ...
);

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  short_name text,
  type public.org_type not null,
  country char(2) not null default 'CZ',
  parent_id uuid references public.organizations (id) on delete set null,   -- klub → ČMKU → FCI
  web text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organization_breeds (
  organization_id uuid not null references public.organizations (id) on delete cascade,
  breed_id text not null references public.breeds (id) on delete cascade,
  primary key (organization_id, breed_id)
);

-- ---------------------------------------------------------------------------
-- Katalog
-- ---------------------------------------------------------------------------
create table public.kennels (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique,
  name text not null,
  country char(2) not null default 'CZ',
  breeder_name text,          -- jméno chovatele je veřejné (CHS je vázaná na fyzickou osobu)
  region text,
  city text,
  email text,
  phone text,
  web text,
  facebook text,
  founded_year int,
  about text,
  logo_url text,
  verified boolean not null default false,
  source text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.dogs (
  id uuid primary key default gen_random_uuid(),
  breed_id text not null default 'nemecka-doga' references public.breeds (id),
  name text not null,                    -- celé jméno včetně názvu stanice
  call_name text,
  sex public.dog_sex not null,
  birth_date date,
  death_date date,
  is_deceased boolean not null default false,   -- úmrtí bez známého data
  color public.dog_color,
  color_group text generated always as (public.color_group(color)) stored,
  reg_no text,                           -- číslo zápisu (ČLP/...)
  chip text,
  kennel_id uuid references public.kennels (id) on delete set null,   -- stanice chovatele (odkud pes je)
  sire_id uuid references public.dogs (id) on delete set null,
  dam_id uuid references public.dogs (id) on delete set null,
  litter_id uuid,
  breeding_approved boolean not null default false,  -- uchovněn/a
  titles text,
  about text,
  photo_url text,
  owner_public_name text,                -- jen pokud majitel souhlasí se zveřejněním
  verified boolean not null default false,
  source text,                           -- odkud záznam pochází (komunita, import …)
  source_ref text,                       -- id v původním zdroji
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint dogs_not_own_parent check (sire_id is distinct from id and dam_id is distinct from id)
);
create index on public.dogs (kennel_id);
create index on public.dogs (sire_id);
create index on public.dogs (dam_id);
create index on public.dogs (color_group);
create unique index dogs_source_ref on public.dogs (source, source_ref) where source_ref is not null;
create index dogs_name_search on public.dogs using gin (to_tsvector('simple', name || ' ' || coalesce(call_name, '')));

-- členství stanice v klubech (M:N, stanice může být ve víc klubech)
create table public.kennel_organizations (
  kennel_id uuid not null references public.kennels (id) on delete cascade,
  organization_id uuid not null references public.organizations (id) on delete cascade,
  primary key (kennel_id, organization_id)
);

create table public.litters (
  id uuid primary key default gen_random_uuid(),
  breed_id text not null default 'nemecka-doga' references public.breeds (id),
  kennel_id uuid not null references public.kennels (id) on delete cascade,
  letter text,
  sire_id uuid references public.dogs (id) on delete set null,
  dam_id uuid references public.dogs (id) on delete set null,
  birth_date date,
  expected_date date,
  status public.litter_status not null default 'born',
  males int,
  females int,
  available_males int,
  available_females int,
  note text,
  verified boolean not null default false,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.litters (kennel_id);
alter table public.dogs add constraint dogs_litter_fk foreign key (litter_id) references public.litters (id) on delete set null;

create table public.health_records (
  id uuid primary key default gen_random_uuid(),
  dog_id uuid not null references public.dogs (id) on delete cascade,
  kind text not null,          -- DKK, DLK, srdce (echo), štítná žláza, DNA ...
  result text not null,
  exam_date date,
  examiner text,
  verified boolean not null default false,   -- ověřeno = doložené dokumentem
  source text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.health_records (dog_id);

-- Akce: výstavy, bonitace, zkoušky, soutěže, memoriály. Výcvik se eviduje stejně jako výstavy.
create type public.event_kind as enum ('show', 'breed_survey', 'exam', 'competition', 'other');

create table public.events (
  id uuid primary key default gen_random_uuid(),
  kind public.event_kind not null,
  subtype text,            -- klubová, speciální, národní, mezinárodní / ZVV1, BH, coursing ...
  name text not null,
  event_date date not null,
  place text,
  country char(2) not null default 'CZ',
  organizer_id uuid references public.organizations (id) on delete set null,
  breed_id text references public.breeds (id),   -- null = víc plemen
  url text,
  verified boolean not null default false,
  source text,
  source_ref text,
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.events (event_date desc);

create table public.event_results (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  dog_id uuid not null references public.dogs (id) on delete cascade,
  class text,              -- třída (výstavy) / stupeň zkoušky (výcvik)
  grade text,              -- V, VD ... / prospěl, výborně
  placement int,
  points numeric,          -- body u zkoušek a soutěží
  awards text,             -- CAC, CACIB, BOB, Klubový vítěz ...
  judge text,
  verified boolean not null default false,
  source text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.event_results (dog_id);
create index on public.event_results (event_id);

-- ---------------------------------------------------------------------------
-- Kdo smí co: chovatel ↔ stanice, majitel ↔ pes
-- ---------------------------------------------------------------------------
create table public.kennel_members (
  kennel_id uuid not null references public.kennels (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (kennel_id, user_id)
);
create table public.dog_owners (
  dog_id uuid not null references public.dogs (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (dog_id, user_id)
);

-- ---------------------------------------------------------------------------
-- Návrhy změn (nic se nepřepisuje napřímo) a audit
-- ---------------------------------------------------------------------------
create table public.change_requests (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null default auth.uid() references auth.users (id) on delete cascade,
  entity_type text not null check (entity_type in ('dog', 'kennel', 'litter', 'health_record', 'event', 'event_result')),
  entity_id uuid,                 -- null = nový záznam
  op public.cr_op not null,
  payload jsonb not null,         -- navrhované hodnoty
  snapshot jsonb,                 -- hodnoty v okamžiku návrhu (pro zobrazení rozdílu)
  evidence text[] not null default '{}',   -- cesty k souborům v úložišti "evidence"
  note text,
  status public.cr_status not null default 'pending',
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  review_note text,
  applied_entity_id uuid,
  created_at timestamptz not null default now(),
  constraint cr_update_needs_id check (op = 'create' or entity_id is not null)
);
create index on public.change_requests (status, created_at);
create index on public.change_requests (created_by);

create table public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid,
  entity_type text not null,
  entity_id uuid not null,
  op text not null,
  old_data jsonb,
  new_data jsonb,
  change_request_id uuid
);
create index on public.audit_log (entity_type, entity_id, at desc);

-- ---------------------------------------------------------------------------
-- Výzva na Facebooku: "co vám chybí / chci účet"
-- ---------------------------------------------------------------------------
create table public.signups (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  email text not null,
  phone text,
  role text not null check (role in ('chovatel', 'majitel', 'zajemce', 'jine')),
  kennel_name text,
  dog_names text,
  colors text[],
  missing text,          -- co vám dnes chybí
  would_use text,        -- co byste používali
  wants_account boolean not null default false,
  consent boolean not null check (consent),
  status text not null default 'new' check (status in ('new', 'invited', 'done', 'ignored')),
  created_at timestamptz not null default now()
);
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
-- UKÁZKOVÁ DATA (smyšlená). Jména, kontakty i výsledky jsou vymyšlené pro testování.
-- Skutečné jsou jen názvy organizací (FCI, ČMKU, ČMKS, KCHND) jako číselník.
begin;
insert into public.breeds (id, name, fci_no) values ('nemecka-doga', 'Německá doga', 235);
insert into public.organizations (id, slug, name, short_name, type, country, parent_id, web) values ('73147421-10d5-5e80-a469-822ddf9e8878', 'fci', 'Fédération Cynologique Internationale', 'FCI', 'international', 'BE', null, 'https://www.fci.be');
insert into public.organizations (id, slug, name, short_name, type, country, parent_id, web) values ('0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'cmku', 'Českomoravská kynologická unie', 'ČMKU', 'national_kennel', 'CZ', '73147421-10d5-5e80-a469-822ddf9e8878', 'https://www.cmku.cz');
insert into public.organizations (id, slug, name, short_name, type, country, parent_id, web) values ('9c29b878-e888-57e9-b451-7b6889ce91a4', 'cmks', 'Českomoravská kynologická společnost', 'ČMKS', 'training_authority', 'CZ', null, null);
insert into public.organizations (id, slug, name, short_name, type, country, parent_id, web) values ('c47faf07-4b35-5919-b115-d28408f4c48b', 'kchnd', 'Klub chovatelů německých dog', 'KCHND', 'breed_club', 'CZ', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'https://www.nemecka-doga.cz');
insert into public.organization_breeds values ('c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga');
insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values ('00b1d0e1-2b90-5010-ad3e-439948774062', 'od-modreho-kamene', 'od Modrého kamene', 'Petra Ukázková', 'Jihomoravský', 'Mikulov', 'petra@example.com', '+420 600 000 001', 2009, 'Modré a černé dogy na jižní Moravě. Psi žijí s námi doma, štěňata odchováváme v kuchyni.', true);
insert into public.kennel_organizations values ('00b1d0e1-2b90-5010-ad3e-439948774062', 'c47faf07-4b35-5919-b115-d28408f4c48b');
insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values ('e72ad62e-91f6-545b-bbbc-2854bd9f03af', 'zlata-hriva', 'Zlatá hříva', 'Martin Vzorový', 'Vysočina', 'Telč', 'martin@example.com', '+420 600 000 002', 2014, 'Žluté a žíhané dogy pro rodiny. Vybíráme spojení s ohledem na zdraví a povahu.', true);
insert into public.kennel_organizations values ('e72ad62e-91f6-545b-bbbc-2854bd9f03af', 'c47faf07-4b35-5919-b115-d28408f4c48b');
insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values ('7c3ccf69-c968-5cda-a5b7-47531d762a48', 'harlekyn-z-podhuri', 'Harlekýn z Podhůří', 'Jana Příkladová', 'Liberecký', 'Jablonec n. N.', 'jana@example.com', null, 2017, 'Skvrnité a plášťové dogy. Pravidelně na výstavách, hlavně na klubových.', false);
insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values ('44107ce8-ae21-5bb4-b8a3-b865ac316447', 'bohemia-giants', 'Bohemia Giants', 'Tomáš Demo', 'Středočeský', 'Benešov', 'tomas@example.com', '+420 600 000 004', 2005, 'Jedna z nejstarších stanic v kraji. Žíhané dogy, odchovanci v celé Evropě.', true);
insert into public.kennel_organizations values ('44107ce8-ae21-5bb4-b8a3-b865ac316447', 'c47faf07-4b35-5919-b115-d28408f4c48b');
insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values ('a7cf8764-7861-545d-b3ae-34182c4f22ab', 'stribrny-tygr', 'Stříbrný tygr', 'Lucie Testovací', 'Plzeňský', 'Klatovy', null, '+420 600 000 005', 2020, 'Malá stanice, šedí tygři a černé dogy.', false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('31a6e03e-3950-531a-8e83-6a57ed3ec182', 'Atlas von Hohen Tor', 'Atlas', 'M', '2012-03-04', '2021-06-01', 'zihana', 'ČLP/DN/10000', null, true, 'C.I.B., Ch.CZ, Ch.SK', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('7d310f62-3698-5a13-82f4-90f6d9d26315', 'Bella Zlatá hříva', 'Bella', 'F', '2013-05-11', '2022-01-20', 'zluta', 'ČLP/DN/10001', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', true, 'Ch.CZ', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('5abab43e-1511-50b6-b92d-501253003a7e', 'Czar Bohemia Giants', 'Czar', 'M', '2014-08-02', '2023-02-11', 'zluta', 'ČLP/DN/10002', '44107ce8-ae21-5bb4-b8a3-b865ac316447', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('202d7b59-4f55-5e4b-a1bb-0ee1aa38b3ba', 'Dita Bohemia Giants', 'Dita', 'F', '2015-02-14', '2024-09-30', 'zihana', 'ČLP/DN/10003', '44107ce8-ae21-5bb4-b8a3-b865ac316447', true, 'JCh.CZ', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('c8d9560a-6912-52c6-8245-7e4249b576a0', 'Onyx od Modrého kamene', 'Onyx', 'M', '2015-04-21', null, 'cerna', 'ČLP/DN/10004', '00b1d0e1-2b90-5010-ad3e-439948774062', true, 'Ch.CZ, Ch.PL', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('f07fa617-b585-59ce-b659-99ec7028472a', 'Saphira od Modrého kamene', 'Saphira', 'F', '2016-07-07', null, 'modra', 'ČLP/DN/10005', '00b1d0e1-2b90-5010-ad3e-439948774062', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('0257901e-860d-504c-901e-b6433369c9dc', 'Domino Harlekýn z Podhůří', 'Domino', 'M', '2017-10-10', null, 'skvrnita', 'ČLP/DN/10006', '7c3ccf69-c968-5cda-a5b7-47531d762a48', true, 'C.I.B.', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('d15de78e-7fbf-5166-97d4-fd61fbb591b7', 'Perla Harlekýn z Podhůří', 'Perla', 'F', '2018-01-15', null, 'plastova', 'ČLP/DN/10007', '7c3ccf69-c968-5cda-a5b7-47531d762a48', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('62ee8b39-5b99-51fb-a785-4fdd596271a5', 'Eros Zlatá hříva', 'Eros', 'M', '2018-04-01', null, 'zihana', 'ČLP/DN/10008', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', true, 'Ch.CZ, Klubový vítěz 2021', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('bf63b750-1847-500c-8c92-0153d86fcc4d', 'Ela Zlatá hříva', 'Ela', 'F', '2018-04-01', null, 'zluta', 'ČLP/DN/10009', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('9e1d1dca-339a-55d0-a632-999e05237032', 'Fénix Bohemia Giants', 'Fénix', 'M', '2019-06-12', null, 'zluta', 'ČLP/DN/10010', '44107ce8-ae21-5bb4-b8a3-b865ac316447', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('f22d538a-23c7-5c3c-9ec7-81977ab85e05', 'Fiona Bohemia Giants', 'Fiona', 'F', '2019-06-12', null, 'zihana', 'ČLP/DN/10011', '44107ce8-ae21-5bb4-b8a3-b865ac316447', true, 'JCh.CZ, Ch.CZ', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('8baa7167-3419-56d8-a2af-70534b75bbe9', 'Blue Moon od Modrého kamene', 'Blue', 'M', '2019-09-09', null, 'modra', 'ČLP/DN/10012', '00b1d0e1-2b90-5010-ad3e-439948774062', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('87b46228-b1b7-5dd4-8c0c-3141039a1e27', 'Bára od Modrého kamene', 'Bára', 'F', '2019-09-09', null, 'cerna_z_modrych', 'ČLP/DN/10013', '00b1d0e1-2b90-5010-ad3e-439948774062', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('ffb07388-4653-5537-be89-88c31d48418e', 'Gaja Harlekýn z Podhůří', 'Gaja', 'F', '2020-03-03', null, 'skvrnita', 'ČLP/DN/10014', '7c3ccf69-c968-5cda-a5b7-47531d762a48', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('f24e4886-c343-5776-a5be-f5f3d626f02c', 'Grafit Stříbrný tygr', 'Grafit', 'M', '2021-05-05', null, 'sedy_tygr', 'ČLP/DN/10015', 'a7cf8764-7861-545d-b3ae-34182c4f22ab', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'Hugo Zlatá hříva', 'Hugo', 'M', '2022-02-02', null, 'zihana', 'ČLP/DN/10016', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', true, 'JCh.CZ', null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('f985cc84-10dd-57b6-a927-7d6ebb04c8dd', 'Hanka Zlatá hříva', 'Hanka', 'F', '2022-02-02', null, 'zluta', 'ČLP/DN/10017', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'Héra Zlatá hříva', 'Héra', 'F', '2022-02-02', null, 'zihana', 'ČLP/DN/10018', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'Cobalt od Modrého kamene', 'Kobi', 'M', '2022-11-20', null, 'modra', 'ČLP/DN/10019', '00b1d0e1-2b90-5010-ad3e-439948774062', false, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('78936131-f6e2-5292-b87d-45c859dce4ca', 'Cora od Modrého kamene', 'Cora', 'F', '2022-11-20', null, 'modra', 'ČLP/DN/10020', '00b1d0e1-2b90-5010-ad3e-439948774062', true, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'Ice Harlekýn z Podhůří', 'Ice', 'M', '2023-04-04', null, 'skvrnita', 'ČLP/DN/10021', '7c3ccf69-c968-5cda-a5b7-47531d762a48', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('930e8cc1-28aa-5ad2-9a1d-ebeffeb0606a', 'Indi Harlekýn z Podhůří', 'Indi', 'F', '2023-04-04', null, 'plastova', 'ČLP/DN/10022', '7c3ccf69-c968-5cda-a5b7-47531d762a48', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'Garnet Bohemia Giants', 'Garry', 'M', '2023-08-15', null, 'zluta', 'ČLP/DN/10023', '44107ce8-ae21-5bb4-b8a3-b865ac316447', false, null, null, true);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('1ef5fc9a-430c-518c-a60e-f07936c952b7', 'Jasper Zlatá hříva', 'Jasper', 'M', '2026-10-02', null, 'zihana', 'ČLP/DN/10024', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('07fa8b14-dba7-56c5-9237-a9289d954080', 'Juno Zlatá hříva', 'Juno', 'F', '2026-10-02', null, 'zluta', 'ČLP/DN/10025', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('4def5809-68bc-5038-9781-a27343e5a077', 'Jolie Zlatá hříva', 'Jolie', 'F', '2026-10-02', null, 'zihana', 'ČLP/DN/10026', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, false);
insert into public.dogs (id, name, call_name, sex, birth_date, death_date, color, reg_no, kennel_id, breeding_approved, titles, about, verified) values ('15eb41f2-ef7e-501d-b5e5-74f781464137', 'Jack Zlatá hříva', 'Jack', 'M', '2026-10-02', null, 'zluta', 'ČLP/DN/10027', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', false, null, null, false);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('805af285-5c9c-507d-b154-4793fed1fda6', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', 'E', '31a6e03e-3950-531a-8e83-6a57ed3ec182', '7d310f62-3698-5a13-82f4-90f6d9d26315', '2018-04-01', null, 'closed', 5, 4, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('0c88ca68-9881-5d9e-9fb8-c39ad1389e11', '44107ce8-ae21-5bb4-b8a3-b865ac316447', 'F', '5abab43e-1511-50b6-b92d-501253003a7e', '202d7b59-4f55-5e4b-a1bb-0ee1aa38b3ba', '2019-06-12', null, 'closed', 6, 3, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('569d0f86-cdf5-5c27-948c-9ab879da90e9', '00b1d0e1-2b90-5010-ad3e-439948774062', 'B', 'c8d9560a-6912-52c6-8245-7e4249b576a0', 'f07fa617-b585-59ce-b659-99ec7028472a', '2019-09-09', null, 'closed', 4, 5, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('9d257d1a-c899-53b0-9aa8-5404431578ab', '7c3ccf69-c968-5cda-a5b7-47531d762a48', 'G', '0257901e-860d-504c-901e-b6433369c9dc', 'd15de78e-7fbf-5166-97d4-fd61fbb591b7', '2020-03-03', null, 'closed', 3, 4, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('fd2e2cb5-0be9-5d59-9d43-b18c5a96aeef', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', 'H', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', '2022-02-02', null, 'closed', 4, 6, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('691bede5-8e20-55a1-bdb6-9e04501bd18f', '00b1d0e1-2b90-5010-ad3e-439948774062', 'C', '8baa7167-3419-56d8-a2af-70534b75bbe9', '87b46228-b1b7-5dd4-8c0c-3141039a1e27', '2022-11-20', null, 'closed', 5, 2, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('9331f38d-20b2-56dc-bcfd-e4ce4d2da7f4', '7c3ccf69-c968-5cda-a5b7-47531d762a48', 'I', '0257901e-860d-504c-901e-b6433369c9dc', 'ffb07388-4653-5537-be89-88c31d48418e', '2023-04-04', null, 'closed', 4, 3, null, null, null, false);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('0c002987-beda-51e2-b756-b0a38ad63856', '44107ce8-ae21-5bb4-b8a3-b865ac316447', 'G', '9e1d1dca-339a-55d0-a632-999e05237032', 'bf63b750-1847-500c-8c92-0153d86fcc4d', '2023-08-15', null, 'closed', 5, 5, null, null, null, true);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('b9933fe5-3b52-504b-b0af-8ff93a9436e1', 'e72ad62e-91f6-545b-bbbc-2854bd9f03af', 'J', '729554f0-17c4-5a64-8b20-d5d2a9ddde11', '78936131-f6e2-5292-b87d-45c859dce4ca', '2026-10-02', null, 'available', 5, 4, 2, 1, 'Štěňata budou k odběru v polovině prosince. Rodiče DKK A/A, srdce bez nálezu.', false);
insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values ('2cba5f90-61ff-5bd7-a24f-8b4bf3608388', '00b1d0e1-2b90-5010-ad3e-439948774062', 'D', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', '78936131-f6e2-5292-b87d-45c859dce4ca', null, '2027-03-01', 'planned', null, null, null, null, 'Plánované krytí na leden 2027. Zájemci se mohou ozvat už teď.', false);
update public.dogs set sire_id = '31a6e03e-3950-531a-8e83-6a57ed3ec182', dam_id = '7d310f62-3698-5a13-82f4-90f6d9d26315', litter_id = '805af285-5c9c-507d-b154-4793fed1fda6' where id = '62ee8b39-5b99-51fb-a785-4fdd596271a5';
update public.dogs set sire_id = '31a6e03e-3950-531a-8e83-6a57ed3ec182', dam_id = '7d310f62-3698-5a13-82f4-90f6d9d26315', litter_id = '805af285-5c9c-507d-b154-4793fed1fda6' where id = 'bf63b750-1847-500c-8c92-0153d86fcc4d';
update public.dogs set sire_id = '5abab43e-1511-50b6-b92d-501253003a7e', dam_id = '202d7b59-4f55-5e4b-a1bb-0ee1aa38b3ba', litter_id = '0c88ca68-9881-5d9e-9fb8-c39ad1389e11' where id = '9e1d1dca-339a-55d0-a632-999e05237032';
update public.dogs set sire_id = '5abab43e-1511-50b6-b92d-501253003a7e', dam_id = '202d7b59-4f55-5e4b-a1bb-0ee1aa38b3ba', litter_id = '0c88ca68-9881-5d9e-9fb8-c39ad1389e11' where id = 'f22d538a-23c7-5c3c-9ec7-81977ab85e05';
update public.dogs set sire_id = 'c8d9560a-6912-52c6-8245-7e4249b576a0', dam_id = 'f07fa617-b585-59ce-b659-99ec7028472a', litter_id = '569d0f86-cdf5-5c27-948c-9ab879da90e9' where id = '8baa7167-3419-56d8-a2af-70534b75bbe9';
update public.dogs set sire_id = 'c8d9560a-6912-52c6-8245-7e4249b576a0', dam_id = 'f07fa617-b585-59ce-b659-99ec7028472a', litter_id = '569d0f86-cdf5-5c27-948c-9ab879da90e9' where id = '87b46228-b1b7-5dd4-8c0c-3141039a1e27';
update public.dogs set sire_id = '0257901e-860d-504c-901e-b6433369c9dc', dam_id = 'd15de78e-7fbf-5166-97d4-fd61fbb591b7', litter_id = '9d257d1a-c899-53b0-9aa8-5404431578ab' where id = 'ffb07388-4653-5537-be89-88c31d48418e';
update public.dogs set sire_id = 'c8d9560a-6912-52c6-8245-7e4249b576a0', dam_id = null, litter_id = null where id = 'f24e4886-c343-5776-a5be-f5f3d626f02c';
update public.dogs set sire_id = '62ee8b39-5b99-51fb-a785-4fdd596271a5', dam_id = 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', litter_id = 'fd2e2cb5-0be9-5d59-9d43-b18c5a96aeef' where id = '729554f0-17c4-5a64-8b20-d5d2a9ddde11';
update public.dogs set sire_id = '62ee8b39-5b99-51fb-a785-4fdd596271a5', dam_id = 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', litter_id = 'fd2e2cb5-0be9-5d59-9d43-b18c5a96aeef' where id = 'f985cc84-10dd-57b6-a927-7d6ebb04c8dd';
update public.dogs set sire_id = '62ee8b39-5b99-51fb-a785-4fdd596271a5', dam_id = 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', litter_id = 'fd2e2cb5-0be9-5d59-9d43-b18c5a96aeef' where id = '2ed8b6c6-55a6-555e-a432-30dfa70b7f1c';
update public.dogs set sire_id = '8baa7167-3419-56d8-a2af-70534b75bbe9', dam_id = '87b46228-b1b7-5dd4-8c0c-3141039a1e27', litter_id = '691bede5-8e20-55a1-bdb6-9e04501bd18f' where id = '6667cfb2-4d83-5b2f-99b2-eabacef141e5';
update public.dogs set sire_id = '8baa7167-3419-56d8-a2af-70534b75bbe9', dam_id = '87b46228-b1b7-5dd4-8c0c-3141039a1e27', litter_id = '691bede5-8e20-55a1-bdb6-9e04501bd18f' where id = '78936131-f6e2-5292-b87d-45c859dce4ca';
update public.dogs set sire_id = '0257901e-860d-504c-901e-b6433369c9dc', dam_id = 'ffb07388-4653-5537-be89-88c31d48418e', litter_id = '9331f38d-20b2-56dc-bcfd-e4ce4d2da7f4' where id = '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f';
update public.dogs set sire_id = '0257901e-860d-504c-901e-b6433369c9dc', dam_id = 'ffb07388-4653-5537-be89-88c31d48418e', litter_id = '9331f38d-20b2-56dc-bcfd-e4ce4d2da7f4' where id = '930e8cc1-28aa-5ad2-9a1d-ebeffeb0606a';
update public.dogs set sire_id = '9e1d1dca-339a-55d0-a632-999e05237032', dam_id = 'bf63b750-1847-500c-8c92-0153d86fcc4d', litter_id = '0c002987-beda-51e2-b756-b0a38ad63856' where id = '37bcad6b-1aaa-5e8b-b644-c75640d69c77';
update public.dogs set sire_id = '729554f0-17c4-5a64-8b20-d5d2a9ddde11', dam_id = '78936131-f6e2-5292-b87d-45c859dce4ca', litter_id = 'b9933fe5-3b52-504b-b0af-8ff93a9436e1' where id = '1ef5fc9a-430c-518c-a60e-f07936c952b7';
update public.dogs set sire_id = '729554f0-17c4-5a64-8b20-d5d2a9ddde11', dam_id = '78936131-f6e2-5292-b87d-45c859dce4ca', litter_id = 'b9933fe5-3b52-504b-b0af-8ff93a9436e1' where id = '07fa8b14-dba7-56c5-9237-a9289d954080';
update public.dogs set sire_id = '729554f0-17c4-5a64-8b20-d5d2a9ddde11', dam_id = '78936131-f6e2-5292-b87d-45c859dce4ca', litter_id = 'b9933fe5-3b52-504b-b0af-8ff93a9436e1' where id = '4def5809-68bc-5038-9781-a27343e5a077';
update public.dogs set sire_id = '729554f0-17c4-5a64-8b20-d5d2a9ddde11', dam_id = '78936131-f6e2-5292-b87d-45c859dce4ca', litter_id = 'b9933fe5-3b52-504b-b0af-8ff93a9436e1' where id = '15eb41f2-ef7e-501d-b5e5-74f781464137';
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('c8d9560a-6912-52c6-8245-7e4249b576a0', 'DKK (kyčle)', 'A/B', '2017-03-16', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('c8d9560a-6912-52c6-8245-7e4249b576a0', 'DLK (lokty)', '0/1', '2017-01-11', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('f07fa617-b585-59ce-b659-99ec7028472a', 'DKK (kyčle)', 'A/A', '2018-06-19', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('f07fa617-b585-59ce-b659-99ec7028472a', 'DLK (lokty)', '0/0', '2018-09-13', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('f07fa617-b585-59ce-b659-99ec7028472a', 'Srdce (echo)', 'bez nálezu', '2019-07-07', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('0257901e-860d-504c-901e-b6433369c9dc', 'DKK (kyčle)', 'A/A', '2019-09-16', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('0257901e-860d-504c-901e-b6433369c9dc', 'DLK (lokty)', '0/0', '2019-02-13', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('0257901e-860d-504c-901e-b6433369c9dc', 'Srdce (echo)', 'bez nálezu', '2020-01-07', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('d15de78e-7fbf-5166-97d4-fd61fbb591b7', 'DKK (kyčle)', 'A/A', '2020-01-18', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('d15de78e-7fbf-5166-97d4-fd61fbb591b7', 'DLK (lokty)', '0/0', '2020-05-16', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('d15de78e-7fbf-5166-97d4-fd61fbb591b7', 'Srdce (echo)', 'bez nálezu', '2021-02-05', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('62ee8b39-5b99-51fb-a785-4fdd596271a5', 'DKK (kyčle)', 'A/A', '2020-02-19', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('62ee8b39-5b99-51fb-a785-4fdd596271a5', 'DLK (lokty)', '0/1', '2020-04-15', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('62ee8b39-5b99-51fb-a785-4fdd596271a5', 'Srdce (echo)', 'bez nálezu', '2021-02-01', false);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('f22d538a-23c7-5c3c-9ec7-81977ab85e05', 'DKK (kyčle)', 'B/B', '2021-09-16', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('f22d538a-23c7-5c3c-9ec7-81977ab85e05', 'DLK (lokty)', '0/0', '2021-08-19', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('9e1d1dca-339a-55d0-a632-999e05237032', 'DKK (kyčle)', 'A/B', '2021-05-13', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('9e1d1dca-339a-55d0-a632-999e05237032', 'DLK (lokty)', '0/0', '2021-04-11', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('9e1d1dca-339a-55d0-a632-999e05237032', 'Srdce (echo)', 'bez nálezu', '2022-09-08', false);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('8baa7167-3419-56d8-a2af-70534b75bbe9', 'DKK (kyčle)', 'B/B', '2021-05-19', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('8baa7167-3419-56d8-a2af-70534b75bbe9', 'DLK (lokty)', '0/0', '2021-02-18', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('8baa7167-3419-56d8-a2af-70534b75bbe9', 'Srdce (echo)', 'bez nálezu', '2022-06-03', false);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('87b46228-b1b7-5dd4-8c0c-3141039a1e27', 'DKK (kyčle)', 'B/B', '2021-01-11', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('87b46228-b1b7-5dd4-8c0c-3141039a1e27', 'DLK (lokty)', '0/1', '2021-06-15', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('87b46228-b1b7-5dd4-8c0c-3141039a1e27', 'Srdce (echo)', 'bez nálezu', '2022-08-08', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('ffb07388-4653-5537-be89-88c31d48418e', 'DKK (kyčle)', 'A/A', '2022-05-17', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('ffb07388-4653-5537-be89-88c31d48418e', 'DLK (lokty)', '0/1', '2022-02-10', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'DKK (kyčle)', 'A/B', '2024-08-14', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'DLK (lokty)', '0/1', '2024-07-15', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'Srdce (echo)', 'bez nálezu', '2025-08-06', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'DKK (kyčle)', 'A/A', '2024-08-10', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'DLK (lokty)', '0/0', '2024-05-12', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('78936131-f6e2-5292-b87d-45c859dce4ca', 'DKK (kyčle)', 'B/B', '2024-07-17', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('78936131-f6e2-5292-b87d-45c859dce4ca', 'DLK (lokty)', '0/0', '2024-03-17', true);
insert into public.health_records (dog_id, kind, result, exam_date, verified) values ('78936131-f6e2-5292-b87d-45c859dce4ca', 'Srdce (echo)', 'bez nálezu', '2025-05-03', false);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('76b7faee-81d9-5df3-9ec9-b43e60b64a84', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2019-04-11', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('76b7faee-81d9-5df3-9ec9-b43e60b64a84', 'c8d9560a-6912-52c6-8245-7e4249b576a0', 'šampionů', 'VD', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('0d2fd465-e906-57a7-b092-fa4cc2fa796c', 'show', 'národní', 'Národní výstava psů (ukázka)', '2021-07-16', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('0d2fd465-e906-57a7-b092-fa4cc2fa796c', 'c8d9560a-6912-52c6-8245-7e4249b576a0', 'mladých', 'VD', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('3f434bef-00b6-5bf6-8c99-d8b38676446e', 'show', 'speciální', 'Speciální výstava dog (ukázka)', '2021-10-10', 'Lysá nad Labem', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('3f434bef-00b6-5bf6-8c99-d8b38676446e', 'c8d9560a-6912-52c6-8245-7e4249b576a0', 'otevřená', 'V', 1, 'CAC', 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('cc48a595-96e8-510f-81fa-fd36c78d17a0', 'show', 'klubová', 'Klubová výstava (ukázka)', '2022-07-17', 'Konopiště', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('cc48a595-96e8-510f-81fa-fd36c78d17a0', '0257901e-860d-504c-901e-b6433369c9dc', 'otevřená', 'V', 1, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('868f7197-7212-597c-bdf4-e5a122a56300', 'show', 'klubová', 'Klubová výstava (ukázka)', '2018-10-28', 'Konopiště', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('868f7197-7212-597c-bdf4-e5a122a56300', '0257901e-860d-504c-901e-b6433369c9dc', 'otevřená', 'V', 3, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('561fa83b-fd44-5575-9520-dbf4d614393b', 'show', 'speciální', 'Speciální výstava dog (ukázka)', '2018-04-16', 'Lysá nad Labem', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('561fa83b-fd44-5575-9520-dbf4d614393b', '0257901e-860d-504c-901e-b6433369c9dc', 'otevřená', 'V', 2, null, 'John Example (GB)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('e8e26558-24a1-500c-a5cc-bcfc1391b1b3', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2023-09-24', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('e8e26558-24a1-500c-a5cc-bcfc1391b1b3', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'šampionů', 'V', 1, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('a7300dce-a6c1-5bd5-be7d-188827d9ec3a', 'show', 'národní', 'Národní výstava psů (ukázka)', '2024-10-09', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('a7300dce-a6c1-5bd5-be7d-188827d9ec3a', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'otevřená', 'V', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('8fa5ac8c-7fbe-5dad-a90f-4854e8869696', 'show', 'národní', 'Národní výstava psů (ukázka)', '2022-05-23', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('8fa5ac8c-7fbe-5dad-a90f-4854e8869696', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'otevřená', 'V', 1, 'CAC, CACIB', 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('b9c9900a-bb63-5b4c-a78a-02127b56978d', 'show', 'národní', 'Národní výstava psů (ukázka)', '2023-05-12', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('b9c9900a-bb63-5b4c-a78a-02127b56978d', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'mladých', 'V', 2, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('3f434bef-00b6-5bf6-8c99-d8b38676446e', 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', 'mezitřída', 'V', 1, 'Klubový vítěz', 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2024-06-17', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', 'f22d538a-23c7-5c3c-9ec7-81977ab85e05', 'šampionů', 'V', 3, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('e8e26558-24a1-500c-a5cc-bcfc1391b1b3', '9e1d1dca-339a-55d0-a632-999e05237032', 'šampionů', 'V', null, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('d37f8a0c-be4f-5c00-abeb-6722c9adf7b9', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2023-08-21', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('d37f8a0c-be4f-5c00-abeb-6722c9adf7b9', '9e1d1dca-339a-55d0-a632-999e05237032', 'mezitřída', 'VD', null, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('3be47388-3c8e-5669-baaa-193e4669dde3', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2023-06-26', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('3be47388-3c8e-5669-baaa-193e4669dde3', '9e1d1dca-339a-55d0-a632-999e05237032', 'mezitřída', 'V', 1, 'res. CAC', 'Mgr. Vzorová Posuzovatelka', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('4d1d1b1d-33d3-5dad-88fe-94ef00127adf', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2025-04-08', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('4d1d1b1d-33d3-5dad-88fe-94ef00127adf', '9e1d1dca-339a-55d0-a632-999e05237032', 'šampionů', 'V', 1, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('0d2fd465-e906-57a7-b092-fa4cc2fa796c', '8baa7167-3419-56d8-a2af-70534b75bbe9', 'mladých', 'V', 1, 'res. CAC', 'Mgr. Vzorová Posuzovatelka', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('e39c48d2-72ca-5db7-9cec-bb096db7d1b7', 'show', 'národní', 'Národní výstava psů (ukázka)', '2025-08-03', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('e39c48d2-72ca-5db7-9cec-bb096db7d1b7', '8baa7167-3419-56d8-a2af-70534b75bbe9', 'mladých', 'V', 3, null, 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('d37f8a0c-be4f-5c00-abeb-6722c9adf7b9', '8baa7167-3419-56d8-a2af-70534b75bbe9', 'mezitřída', 'V', 2, null, 'John Example (GB)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('58162cf2-f1ef-5626-90e0-6c45f15fcdaa', 'show', 'národní', 'Národní výstava psů (ukázka)', '2020-08-20', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('58162cf2-f1ef-5626-90e0-6c45f15fcdaa', '8baa7167-3419-56d8-a2af-70534b75bbe9', 'mladých', 'VD', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('3be47388-3c8e-5669-baaa-193e4669dde3', 'ffb07388-4653-5537-be89-88c31d48418e', 'otevřená', 'V', 1, 'Klubový vítěz', 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('5b79bb8a-bde9-59b3-a99c-61dabb12aa0d', 'show', 'klubová', 'Klubová výstava (ukázka)', '2021-05-04', 'Konopiště', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5b79bb8a-bde9-59b3-a99c-61dabb12aa0d', 'ffb07388-4653-5537-be89-88c31d48418e', 'otevřená', 'V', 1, 'Klubový vítěz', 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('cc48a595-96e8-510f-81fa-fd36c78d17a0', 'ffb07388-4653-5537-be89-88c31d48418e', 'otevřená', 'V', 3, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('7757cc51-da23-51ed-97ca-590e39a29e73', 'show', 'národní', 'Národní výstava psů (ukázka)', '2026-04-27', 'Klatovy', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757cc51-da23-51ed-97ca-590e39a29e73', 'ffb07388-4653-5537-be89-88c31d48418e', 'mezitřída', 'V', 2, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', 'ffb07388-4653-5537-be89-88c31d48418e', 'mezitřída', 'V', 1, null, 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', '729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'mezitřída', 'V', 1, 'res. CAC', 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757cc51-da23-51ed-97ca-590e39a29e73', '729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'otevřená', 'V', 1, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2025-08-15', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'šampionů', 'V', 1, 'CAC, CACIB, BOB', 'Mgr. Vzorová Posuzovatelka', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('7757a47b-37c1-54ab-922d-3fa786f6bb67', 'show', 'speciální', 'Speciální výstava dog (ukázka)', '2025-06-11', 'Lysá nad Labem', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757a47b-37c1-54ab-922d-3fa786f6bb67', '2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'šampionů', 'V', 2, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '2ed8b6c6-55a6-555e-a432-30dfa70b7f1c', 'otevřená', 'V', 1, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('b07428e8-2165-5148-a4c3-417eff684655', 'show', 'mezinárodní', 'Mezinárodní výstava psů (ukázka)', '2026-10-20', 'Brno', '0b8ebdce-8dd5-5920-be8f-f6fdd7ab0041', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('b07428e8-2165-5148-a4c3-417eff684655', '78936131-f6e2-5292-b87d-45c859dce4ca', 'mladých', 'VD', null, null, 'Anna Beispiel (DE)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('e39c48d2-72ca-5db7-9cec-bb096db7d1b7', '78936131-f6e2-5292-b87d-45c859dce4ca', 'otevřená', 'V', 2, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757cc51-da23-51ed-97ca-590e39a29e73', '78936131-f6e2-5292-b87d-45c859dce4ca', 'mezitřída', 'V', 1, 'CAC', 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'šampionů', 'V', 3, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'otevřená', 'VD', null, null, 'Mgr. Vzorová Posuzovatelka', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757a47b-37c1-54ab-922d-3fa786f6bb67', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'šampionů', 'V', 2, null, 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('e39c48d2-72ca-5db7-9cec-bb096db7d1b7', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'otevřená', 'V', 2, null, 'John Example (GB)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', '6667cfb2-4d83-5b2f-99b2-eabacef141e5', 'mezitřída', 'V', 3, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('dcb1dde4-a5da-579e-b6ac-9fc79b06b128', 'show', 'klubová', 'Klubová výstava (ukázka)', '2026-10-21', 'Konopiště', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('dcb1dde4-a5da-579e-b6ac-9fc79b06b128', '37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'mezitřída', 'V', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'mezitřída', 'V', 3, null, 'Anna Beispiel (DE)', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('c30d4f9b-8c97-5b33-b7e4-c4a6082ecfbe', 'show', 'klubová', 'Klubová výstava (ukázka)', '2024-03-26', 'Konopiště', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('c30d4f9b-8c97-5b33-b7e4-c4a6082ecfbe', '37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'otevřená', 'V', 1, 'CAC', 'Anna Beispiel (DE)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('7757a47b-37c1-54ab-922d-3fa786f6bb67', '37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'otevřená', 'V', 2, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('dcb1dde4-a5da-579e-b6ac-9fc79b06b128', '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'otevřená', 'V', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('5d5eb0b1-fba9-5cda-ad41-0398525da870', '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'mezitřída', 'V', 2, null, 'Anna Beispiel (DE)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'otevřená', 'V', null, null, 'Anna Beispiel (DE)', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('724b0d47-2828-54b2-a87a-a96ff69b7b8e', '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'mezitřída', 'VD', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values ('b07428e8-2165-5148-a4c3-417eff684655', '2fa7c2b6-fd97-56f1-84e3-d294e9664c1f', 'šampionů', 'VD', null, null, 'Ing. Ukázkový Rozhodčí', true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('9172b460-990e-5c22-9fe6-cc0fbd9cea25', 'exam', 'ZOP', 'Zkouška ZOP (ukázka)', '2020-05-16', 'Kynologické cvičiště Ukázkov', '9c29b878-e888-57e9-b451-7b6889ce91a4', null, true);
insert into public.event_results (event_id, dog_id, class, grade, points, verified) values ('9172b460-990e-5c22-9fe6-cc0fbd9cea25', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'ZOP', 'prospěl', 82, true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('c9be3165-cd23-54a7-a593-23ac2a05394f', 'exam', 'BH-VT', 'Zkouška BH-VT (ukázka)', '2024-04-20', 'Kynologické cvičiště Ukázkov', '9c29b878-e888-57e9-b451-7b6889ce91a4', null, true);
insert into public.event_results (event_id, dog_id, class, grade, points, verified) values ('c9be3165-cd23-54a7-a593-23ac2a05394f', '729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'BH-VT', 'prospěl', null, true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('b6bbae65-7556-5b83-b4b0-47ea002054e3', 'exam', 'ZOP', 'Zkouška ZOP (ukázka)', '2024-09-07', 'Kynologické cvičiště Ukázkov', '9c29b878-e888-57e9-b451-7b6889ce91a4', null, true);
insert into public.event_results (event_id, dog_id, class, grade, points, verified) values ('b6bbae65-7556-5b83-b4b0-47ea002054e3', '78936131-f6e2-5292-b87d-45c859dce4ca', 'ZOP', 'prospěla', 91, true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('d28582f2-0b97-55da-9994-c833b768e944', 'exam', 'ZZO', 'Zkouška ZZO (ukázka)', '2025-06-14', 'Kynologické cvičiště Ukázkov', '9c29b878-e888-57e9-b451-7b6889ce91a4', null, true);
insert into public.event_results (event_id, dog_id, class, grade, points, verified) values ('d28582f2-0b97-55da-9994-c833b768e944', '37bcad6b-1aaa-5e8b-b644-c75640d69c77', 'ZZO', 'prospěl', 74, true);
insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values ('78c96125-6a1f-5f94-92d3-1ebf1379c704', 'competition', 'výcvik', 'Memoriál dogařů – výcviková soutěž (ukázka)', '2025-09-20', 'Lysá nad Labem', 'c47faf07-4b35-5919-b115-d28408f4c48b', 'nemecka-doga', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, points, awards, verified) values ('78c96125-6a1f-5f94-92d3-1ebf1379c704', '78936131-f6e2-5292-b87d-45c859dce4ca', 'ZOP', 'výborně', 1, 96, 'Vítěz memoriálu', true);
insert into public.event_results (event_id, dog_id, class, grade, placement, points, awards, verified) values ('78c96125-6a1f-5f94-92d3-1ebf1379c704', '62ee8b39-5b99-51fb-a785-4fdd596271a5', 'ZOP', 'velmi dobře', 2, 88, null, true);
insert into public.event_results (event_id, dog_id, class, grade, placement, points, awards, verified) values ('78c96125-6a1f-5f94-92d3-1ebf1379c704', '729554f0-17c4-5a64-8b20-d5d2a9ddde11', 'ZOP', 'velmi dobře', 3, 81, null, true);
commit;
