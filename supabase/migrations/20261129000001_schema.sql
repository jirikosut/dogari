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
