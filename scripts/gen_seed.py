"""Vygeneruje supabase/seed.sql s UKÁZKOVÝMI (smyšlenými) daty. Žádná data z KCHND."""
import uuid, json, random, datetime as dt
random.seed(7)
NS = uuid.UUID("6f1c2a52-0000-4000-8000-000000000000")
uid = lambda s: str(uuid.uuid5(NS, s))
q = lambda v: "null" if v is None else ("true" if v is True else "false" if v is False else str(v) if isinstance(v, int) else "'" + str(v).replace("'", "''") + "'")

kennels = [
  ("od-modreho-kamene", "od Modrého kamene", "Petra Ukázková", "Jihomoravský", "Mikulov", "petra@example.com", "+420 600 000 001", 2009, "Modré a černé dogy na jižní Moravě. Psi žijí s námi doma, štěňata odchováváme v kuchyni.", True),
  ("zlata-hriva", "Zlatá hříva", "Martin Vzorový", "Vysočina", "Telč", "martin@example.com", "+420 600 000 002", 2014, "Žluté a žíhané dogy pro rodiny. Vybíráme spojení s ohledem na zdraví a povahu.", True),
  ("harlekyn-z-podhuri", "Harlekýn z Podhůří", "Jana Příkladová", "Liberecký", "Jablonec n. N.", "jana@example.com", None, 2017, "Skvrnité a plášťové dogy. Pravidelně na výstavách, hlavně na klubových.", False),
  ("bohemia-giants", "Bohemia Giants", "Tomáš Demo", "Středočeský", "Benešov", "tomas@example.com", "+420 600 000 004", 2005, "Jedna z nejstarších stanic v kraji. Žíhané dogy, odchovanci v celé Evropě.", True),
  ("stribrny-tygr", "Stříbrný tygr", "Lucie Testovací", "Plzeňský", "Klatovy", None, "+420 600 000 005", 2020, "Malá stanice, šedí tygři a černé dogy.", False),
]
out = ["-- UKÁZKOVÁ DATA (smyšlená). Jména, kontakty i výsledky jsou vymyšlené pro testování.", "-- Skutečné jsou jen názvy organizací (FCI, ČMKU, ČMKS, KCHND) jako číselník.", "begin;",
  "insert into public.breeds (id, name, fci_no) values ('nemecka-doga', 'Německá doga', 235);"]
orgs = [("fci", "Fédération Cynologique Internationale", "FCI", "international", "BE", None, "https://www.fci.be"),
        ("cmku", "Českomoravská kynologická unie", "ČMKU", "national_kennel", "CZ", "fci", "https://www.cmku.cz"),
        ("cmks", "Českomoravská kynologická společnost", "ČMKS", "training_authority", "CZ", None, None),
        ("kchnd", "Klub chovatelů německých dog", "KCHND", "breed_club", "CZ", "cmku", "https://www.nemecka-doga.cz")]
for o in orgs:
  out.append("insert into public.organizations (id, slug, name, short_name, type, country, parent_id, web) values (%s);" % ", ".join(map(q, [uid("o"+o[0]), o[0], o[1], o[2], o[3], o[4], uid("o"+o[5]) if o[5] else None, o[6]])))
out.append("insert into public.organization_breeds values (%s, 'nemecka-doga');" % q(uid("okchnd")))
for k in kennels:
  out.append("insert into public.kennels (id, slug, name, breeder_name, region, city, email, phone, founded_year, about, verified) values (%s);" % ", ".join(map(q, [uid("k"+k[0]), *k])))
  if k[9]: out.append("insert into public.kennel_organizations values (%s, %s);" % (q(uid("k"+k[0])), q(uid("okchnd"))))

dogs = {}
def dog(key, name, call, sex, birth, color, kennel, sire=None, dam=None, breed=False, dead=None, titles=None, verified=True, litter=None, about=None):
  dogs[key] = dict(id=uid("d"+key), name=name, call_name=call, sex=sex, birth_date=birth, color=color, kennel_id=uid("k"+kennel) if kennel else None,
    sire_id=uid("d"+sire) if sire else None, dam_id=uid("d"+dam) if dam else None, breeding_approved=breed, death_date=dead, titles=titles,
    verified=verified, litter_id=uid("l"+litter) if litter else None, about=about, reg_no="ČLP/DN/%05d" % (10000 + len(dogs)))

# zakladatelé
dog("atlas", "Atlas von Hohen Tor", "Atlas", "M", "2012-03-04", "zihana", None, breed=True, dead="2021-06-01", titles="C.I.B., Ch.CZ, Ch.SK")
dog("bella", "Bella Zlatá hříva", "Bella", "F", "2013-05-11", "zluta", "zlata-hriva", breed=True, dead="2022-01-20", titles="Ch.CZ")
dog("czar", "Czar Bohemia Giants", "Czar", "M", "2014-08-02", "zluta", "bohemia-giants", breed=True, dead="2023-02-11")
dog("dita", "Dita Bohemia Giants", "Dita", "F", "2015-02-14", "zihana", "bohemia-giants", breed=True, dead="2024-09-30", titles="JCh.CZ")
dog("onyx", "Onyx od Modrého kamene", "Onyx", "M", "2015-04-21", "cerna", "od-modreho-kamene", breed=True, titles="Ch.CZ, Ch.PL")
dog("saphira", "Saphira od Modrého kamene", "Saphira", "F", "2016-07-07", "modra", "od-modreho-kamene", breed=True)
dog("domino", "Domino Harlekýn z Podhůří", "Domino", "M", "2017-10-10", "skvrnita", "harlekyn-z-podhuri", breed=True, titles="C.I.B.")
dog("perla", "Perla Harlekýn z Podhůří", "Perla", "F", "2018-01-15", "plastova", "harlekyn-z-podhuri", breed=True)
# 2. generace
dog("eros", "Eros Zlatá hříva", "Eros", "M", "2018-04-01", "zihana", "zlata-hriva", "atlas", "bella", breed=True, titles="Ch.CZ, Klubový vítěz 2021", litter="zh-e")
dog("ela", "Ela Zlatá hříva", "Ela", "F", "2018-04-01", "zluta", "zlata-hriva", "atlas", "bella", litter="zh-e")
dog("fenix", "Fénix Bohemia Giants", "Fénix", "M", "2019-06-12", "zluta", "bohemia-giants", "czar", "dita", breed=True, litter="bg-f")
dog("fiona", "Fiona Bohemia Giants", "Fiona", "F", "2019-06-12", "zihana", "bohemia-giants", "czar", "dita", breed=True, titles="JCh.CZ, Ch.CZ", litter="bg-f")
dog("blue", "Blue Moon od Modrého kamene", "Blue", "M", "2019-09-09", "modra", "od-modreho-kamene", "onyx", "saphira", breed=True, litter="mk-b")
dog("bara", "Bára od Modrého kamene", "Bára", "F", "2019-09-09", "cerna_z_modrych", "od-modreho-kamene", "onyx", "saphira", breed=True, litter="mk-b")
dog("gaja", "Gaja Harlekýn z Podhůří", "Gaja", "F", "2020-03-03", "skvrnita", "harlekyn-z-podhuri", "domino", "perla", breed=True, litter="hp-g")
dog("grafit", "Grafit Stříbrný tygr", "Grafit", "M", "2021-05-05", "sedy_tygr", "stribrny-tygr", "onyx", None, verified=False)
# 3. generace
dog("hugo", "Hugo Zlatá hříva", "Hugo", "M", "2022-02-02", "zihana", "zlata-hriva", "eros", "fiona", breed=True, litter="zh-h", titles="JCh.CZ")
dog("hanka", "Hanka Zlatá hříva", "Hanka", "F", "2022-02-02", "zluta", "zlata-hriva", "eros", "fiona", litter="zh-h")
dog("hera", "Héra Zlatá hříva", "Héra", "F", "2022-02-02", "zihana", "zlata-hriva", "eros", "fiona", breed=True, litter="zh-h")
dog("cobalt", "Cobalt od Modrého kamene", "Kobi", "M", "2022-11-20", "modra", "od-modreho-kamene", "blue", "bara", litter="mk-c")
dog("cora", "Cora od Modrého kamene", "Cora", "F", "2022-11-20", "modra", "od-modreho-kamene", "blue", "bara", breed=True, litter="mk-c")
dog("ice", "Ice Harlekýn z Podhůří", "Ice", "M", "2023-04-04", "skvrnita", "harlekyn-z-podhuri", "domino", "gaja", litter="hp-i", verified=False)
dog("indi", "Indi Harlekýn z Podhůří", "Indi", "F", "2023-04-04", "plastova", "harlekyn-z-podhuri", "domino", "gaja", litter="hp-i", verified=False)
dog("garnet", "Garnet Bohemia Giants", "Garry", "M", "2023-08-15", "zluta", "bohemia-giants", "fenix", "ela", litter="bg-g")
# nejmladší vrh (štěňata k mání)
for i, (c, cn, s, col) in enumerate([("ja", "Jasper", "M", "zihana"), ("jb", "Juno", "F", "zluta"), ("jc", "Jolie", "F", "zihana"), ("jd", "Jack", "M", "zluta")]):
  dog(c, f"{cn} Zlatá hříva", cn, s, "2026-10-02", col, "zlata-hriva", "hugo", "hera" if False else "hanka", litter="zh-j", verified=False)

litters = [
  ("zh-e", "zlata-hriva", "E", "atlas", "bella", "2018-04-01", None, "closed", 5, 4, None, None, None, True),
  ("bg-f", "bohemia-giants", "F", "czar", "dita", "2019-06-12", None, "closed", 6, 3, None, None, None, True),
  ("mk-b", "od-modreho-kamene", "B", "onyx", "saphira", "2019-09-09", None, "closed", 4, 5, None, None, None, True),
  ("hp-g", "harlekyn-z-podhuri", "G", "domino", "perla", "2020-03-03", None, "closed", 3, 4, None, None, None, True),
  ("zh-h", "zlata-hriva", "H", "eros", "fiona", "2022-02-02", None, "closed", 4, 6, None, None, None, True),
  ("mk-c", "od-modreho-kamene", "C", "blue", "bara", "2022-11-20", None, "closed", 5, 2, None, None, None, True),
  ("hp-i", "harlekyn-z-podhuri", "I", "domino", "gaja", "2023-04-04", None, "closed", 4, 3, None, None, None, False),
  ("bg-g", "bohemia-giants", "G", "fenix", "ela", "2023-08-15", None, "closed", 5, 5, None, None, None, True),
  ("zh-j", "zlata-hriva", "J", "hugo", "hanka", "2026-10-02", None, "available", 5, 4, 2, 1, "Štěňata budou k odběru v polovině prosince. Rodiče DKK A/A, srdce bez nálezu.", False),
  ("mk-d", "od-modreho-kamene", "D", "cobalt", "cora", None, "2027-03-01", "planned", None, None, None, None, "Plánované krytí na leden 2027. Zájemci se mohou ozvat už teď.", False),
]
# pozn.: zh-j je spojení sourozenců jen pro ukázku dat? Ne – opravíme na hugo × cora (jiná stanice)
litters[8] = ("zh-j", "zlata-hriva", "J", "hugo", "cora", "2026-10-02", None, "available", 5, 4, 2, 1, "Štěňata budou k odběru v polovině prosince. Rodiče DKK A/A, srdce bez nálezu.", False)
for k in ("ja", "jb", "jc", "jd"): dogs[k]["dam_id"] = uid("dcora")
lit_sql = []
for l in litters:
  lit_sql.append("insert into public.litters (id, kennel_id, letter, sire_id, dam_id, birth_date, expected_date, status, males, females, available_males, available_females, note, verified) values (%s);" %
    ", ".join(map(q, [uid("l"+l[0]), uid("k"+l[1]), l[2], uid("d"+l[3]), uid("d"+l[4]), l[5], l[6], l[7], l[8], l[9], l[10], l[11], l[12], l[13]])))
# psi bez rodičů nejdřív (FK), pak po generacích – vložíme bez rodičů a doplníme updatem
cols = ["id","name","call_name","sex","birth_date","death_date","color","reg_no","kennel_id","breeding_approved","titles","about","verified"]
for d in dogs.values():
  out.append("insert into public.dogs (%s) values (%s);" % (", ".join(cols), ", ".join(q(d[c]) for c in cols)))
out.extend(lit_sql)
for d in dogs.values():
  if d["sire_id"] or d["dam_id"] or d["litter_id"]:
    out.append("update public.dogs set sire_id = %s, dam_id = %s, litter_id = %s where id = %s;" % (q(d["sire_id"]), q(d["dam_id"]), q(d["litter_id"]), q(d["id"])))

health = []
for key in ["onyx","saphira","domino","perla","eros","fiona","fenix","blue","bara","gaja","hugo","hera","cora"]:
  y = int(dogs[key]["birth_date"][:4]) + 2
  health.append((key, "DKK (kyčle)", random.choice(["A/A","A/A","A/B","B/B"]), f"{y}-0{random.randint(1,9)}-1{random.randint(0,9)}", True))
  health.append((key, "DLK (lokty)", random.choice(["0/0","0/0","0/1"]), f"{y}-0{random.randint(1,9)}-1{random.randint(0,9)}", True))
  if random.random() < .7: health.append((key, "Srdce (echo)", "bez nálezu", f"{y+1}-0{random.randint(1,9)}-0{random.randint(1,9)}", random.random() < .6))
for h in health:
  out.append("insert into public.health_records (dog_id, kind, result, exam_date, verified) values (%s);" % ", ".join(map(q, [uid("d"+h[0]), *h[1:]])))

shows = [("Klubová výstava (ukázka)", "Konopiště", "klubová", "kchnd"), ("Mezinárodní výstava psů (ukázka)", "Brno", "mezinárodní", "cmku"),
         ("Národní výstava psů (ukázka)", "Klatovy", "národní", "cmku"), ("Speciální výstava dog (ukázka)", "Lysá nad Labem", "speciální", "kchnd")]
judges = ["Ing. Ukázkový Rozhodčí", "Mgr. Vzorová Posuzovatelka", "John Example (GB)", "Anna Beispiel (DE)"]
events = {}
def event(kind, name, date, place, subtype, org, breed=True):
  key = f"{kind}|{name}|{date}"
  if key not in events:
    events[key] = uid("e"+key)
    out.append("insert into public.events (id, kind, subtype, name, event_date, place, organizer_id, breed_id, verified) values (%s);" % ", ".join(map(q, [
      events[key], kind, subtype, name, date, place, uid("o"+org), "nemecka-doga" if breed else None, True])))
  return events[key]
# výstavy se konají ve stejné dny pro víc psů
show_days = {y: [(random.choice(shows), f"{y}-{random.randint(3,10):02d}-{random.randint(1,28):02d}") for _ in range(4)] for y in range(2016, 2027)}
for key in ["onyx","domino","eros","fiona","fenix","blue","gaja","hugo","hera","cora","cobalt","garnet","ice"]:
  by = int(dogs[key]["birth_date"][:4])
  for _ in range(random.randint(2, 5)):
    y = random.randint(by + 1, min(by + 6, 2026)); (s_, date) = random.choice(show_days[y])
    if date > "2026-11-29": continue
    eid = event("show", s_[0], date, s_[1], s_[2], s_[3])
    grade = random.choice(["V", "V", "V", "VD"]); pl = random.choice([1, 1, 2, 3, None]) if grade == "V" else None
    aw = random.choice(["CAC", "CAC, CACIB", "CAC, CACIB, BOB", "res. CAC", "", "", "Klubový vítěz"]) if pl == 1 else ""
    out.append("insert into public.event_results (event_id, dog_id, class, grade, placement, awards, judge, verified) values (%s);" % ", ".join(map(q, [
      eid, uid("d"+key), random.choice(["mezitřída", "otevřená", "šampionů", "mladých"]), grade, pl, aw or None, random.choice(judges), True])))
# výcvik: zkoušky a soutěže (stejná struktura jako výstavy)
for key, ex, grade, pts, date in [("eros", "ZOP", "prospěl", 82, "2020-05-16"), ("hugo", "BH-VT", "prospěl", None, "2024-04-20"),
                                   ("cora", "ZOP", "prospěla", 91, "2024-09-07"), ("garnet", "ZZO", "prospěl", 74, "2025-06-14")]:
  eid = event("exam", f"Zkouška {ex} (ukázka)", date, "Kynologické cvičiště Ukázkov", ex, "cmks", breed=False)
  out.append("insert into public.event_results (event_id, dog_id, class, grade, points, verified) values (%s);" % ", ".join(map(q, [eid, uid("d"+key), ex, grade, pts, True])))
eid = event("competition", "Memoriál dogařů – výcviková soutěž (ukázka)", "2025-09-20", "Lysá nad Labem", "výcvik", "kchnd")
for i, key in enumerate(["cora", "eros", "hugo"]):
  out.append("insert into public.event_results (event_id, dog_id, class, grade, placement, points, awards, verified) values (%s);" % ", ".join(map(q, [eid, uid("d"+key), "ZOP", "výborně" if i == 0 else "velmi dobře", i + 1, [96, 88, 81][i], "Vítěz memoriálu" if i == 0 else None, True])))
out.append("commit;")
open("supabase/seed.sql", "w", encoding="utf-8").write("\n".join(out) + "\n")
print(len(dogs), "psů,", len(litters), "vrhů,", len(health), "vyšetření")
