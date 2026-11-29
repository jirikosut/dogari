"""
Volitelný import z lokální databáze dogy.sqlite do Supabase.

POZOR: dogy.sqlite obsahuje data stažená z databáze KCHND. Jejich zveřejnění
je právní riziko (databázové právo klubu). Skript proto bez parametru
--souhlas-kchnd nic neodešle a jen vypíše, co by importoval.

Použití (Windows, PowerShell):
  Set-Alias python "$env:LOCALAPPDATA\\Programs\\Python\\Python312\\python.exe"
  python import_dogy_sqlite.py C:\\osob\\anymali\\dogy.sqlite                 # jen přehled (dry run)
  $env:SUPABASE_URL="https://xxxx.supabase.co"
  $env:SUPABASE_SERVICE_ROLE_KEY="eyJ..."
  python import_dogy_sqlite.py C:\\osob\\anymali\\dogy.sqlite --souhlas-kchnd  # skutečný import

Import je opakovatelný: id záznamů se počítají deterministicky z id v KCHND,
takže druhé spuštění záznamy přepíše, nezdvojí. Nepotřebuje žádné balíčky navíc.
"""
import json, os, re, sqlite3, sys, unicodedata, urllib.request, uuid

NS = uuid.UUID("0b9e1c5e-6a1d-4c39-9d6f-4b6e7a0d0001")
uid = lambda *parts: str(uuid.uuid5(NS, ":".join(map(str, parts))))
SOURCE = "kchnd-import"

COLOR = {
    "Žlutá": "zluta", "Žíhaná": "zihana", "Černá": "cerna", "Černá plášťová": "plastova", "Černá plátová": "plastova",
    "Černobíle skvrnitá": "skvrnita", "Modrá": "modra", "Černá do modrých": "cerna_z_modrych",
    "Černošedě skvrnitá": "sedy_tygr", "Porcelánový tygr-nestandard": "sedy_tygr",
}
SHOW_SUBTYPE = lambda t: (t or "").lower() or None
GRADE_SHORT = {"výborná": "V", "velmi dobrá": "VD", "dobrá": "D", "dostatečná": "dost.", "velmi nadějný": "VN", "nadějný": "N"}


def slugify(s):
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", s).strip("-")[:60] or "stanice"


TITLES = re.compile(r"\s+(C\.?\s?I\.?\s?B|CIB|G?Ch|JCh|VCh|JW|ICh|MCh|Int\.?\s?Ch|Multi\s?Ch)\s?[.\-,].*$", re.I)


def strip_titles(s):
    return TITLES.sub("", (s or "").strip()).strip()


def clean_name(full):
    # "Byč Može A LA ITALIANA - CIB, Ch.PL" i "X Y C.I.B.-J, JCh.CZ" → bez titulů
    return strip_titles((full or "").split(" - ")[0])


def load(path):
    db = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    merges = {r["dup_id"]: r["canon_id"] for r in db.execute("select dup_id, canon_id from dog_merges")}
    canon = lambda i: merges.get(i, i) if i is not None else None
    dogs = [dict(r) for r in db.execute("select * from dogs") if r["id"] not in merges]
    ids = {d["id"] for d in dogs}

    kennels = {}
    for d in dogs:
        k = strip_titles(d["kennel"])
        if k and k not in kennels:
            kennels[k] = {"id": uid("kennel", k), "slug": f"{slugify(k)}-{uid('kennel', k)[:4]}", "name": k, "source": SOURCE}

    rows = {}
    for d in dogs:
        f, m = canon(d["father_id"]), canon(d["mother_id"])
        rows[d["id"]] = {
            "id": uid("dog", d["id"]),
            "name": clean_name(d["full_name"]) or f"pes {d['id']}",
            "call_name": d["call_name"],
            "sex": d["sex"] if d["sex"] in ("M", "F") else "F",
            "birth_date": d["birth_date"] or None,
            "is_deceased": bool(d["deceased"]),
            "color": COLOR.get((d["color"] or "").strip()),
            "reg_no": d["reg_no"],
            "titles": d["titles"],
            "breeding_approved": bool(d["breeding"]),
            "kennel_id": kennels[strip_titles(d["kennel"])]["id"] if strip_titles(d["kennel"]) else None,
            "sire_id": uid("dog", f) if f in ids and f != d["id"] else None,
            "dam_id": uid("dog", m) if m in ids and m != d["id"] else None,
            "source": SOURCE,
            "source_ref": str(d["id"]),
            "_f": f if f in ids else None, "_m": m if m in ids else None,
        }

    # pořadí: rodiče před potomky (cykly rozpojíme)
    order, state = [], {}
    def visit(i, stack=()):
        if state.get(i) == 2: return
        if state.get(i) == 1:   # cyklus → odstřihnout vazbu
            return "cycle"
        state[i] = 1
        r = rows[i]
        for key, pid in (("sire_id", r["_f"]), ("dam_id", r["_m"])):
            if pid is not None and visit(pid) == "cycle":
                r[key] = None
        state[i] = 2
        order.append(i)
    sys.setrecursionlimit(100000)
    for i in rows: visit(i)
    dog_rows = [{k: v for k, v in rows[i].items() if not k.startswith("_")} for i in order]

    health = []
    for d in dogs:
        for col, kind in (("heart_test", "Srdce (echo)"), ("eye_test", "Oči"), ("dna_test", "DNA")):
            if d[col]:
                health.append({"id": uid("health", d["id"], col), "dog_id": uid("dog", d["id"]), "kind": kind,
                               "result": "vyšetřeno (výsledek nedoložen)", "source": SOURCE})

    events = []
    for s in db.execute("select * from shows"):
        title = re.sub(r"\s*-?\s*\d{1,2}\.\s*\d{1,2}\.\s*\d{4}.*$|\s*/.*$", "", s["title"] or "").strip() or "Výstava"
        events.append({"id": uid("show", s["id"]), "kind": "show", "subtype": SHOW_SUBTYPE(s["show_type"]), "name": title,
                       "event_date": s["show_date"], "place": s["place"], "breed_id": "nemecka-doga", "url": s["url"],
                       "source": SOURCE, "source_ref": str(s["id"])})
    results = []
    for n, e in enumerate(db.execute("select * from show_entries where dog_id is not null")):
        did = canon(e["dog_id"])
        if did not in ids or not e["grade"] or e["grade"] == "absence": continue
        results.append({"id": uid("entry", e["show_id"], did, e["class"], n), "event_id": uid("show", e["show_id"]), "dog_id": uid("dog", did),
                        "class": e["class"], "grade": GRADE_SHORT.get(e["grade"], e["grade"]), "placement": e["placement"],
                        "awards": e["awards"], "judge": e["judge"], "source": SOURCE})
    return list(kennels.values()), dog_rows, health, events, results


def push(table, rows, url, key, batch=500):
    for i in range(0, len(rows), batch):
        req = urllib.request.Request(
            f"{url}/rest/v1/{table}?on_conflict=id", data=json.dumps(rows[i:i + batch]).encode(), method="POST",
            headers={"apikey": key, "Content-Type": "application/json", "Prefer": "resolution=merge-duplicates,return=minimal",
                     # starý service_role klíč (JWT) chce i Authorization; nový sb_secret_ stačí v apikey
                     **({"Authorization": f"Bearer {key}"} if key.startswith("eyJ") else {})})
        try:
            urllib.request.urlopen(req, timeout=120).read()
        except urllib.error.HTTPError as e:
            sys.exit(f"Chyba při importu {table} (dávka od {i}): {e.code} {e.read().decode()[:500]}")
        print(f"  {table}: {min(i + batch, len(rows))}/{len(rows)}", end="\r")
    print()


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args: sys.exit(__doc__)
    kennels, dogs, health, events, results = load(args[0])
    print(f"Stanice {len(kennels)}, psi {len(dogs)}, zdravotní záznamy {len(health)}, výstavy {len(events)}, výsledky {len(results)}")
    print(f"Bez barvy {sum(1 for d in dogs if not d['color'])}, s oběma rodiči {sum(1 for d in dogs if d['sire_id'] and d['dam_id'])}")
    if "--souhlas-kchnd" not in sys.argv:
        print("\nNic neodesláno. Data pocházejí z KCHND, skutečný import spusť jen s --souhlas-kchnd.")
        return
    url, key = os.environ.get("SUPABASE_URL", "").rstrip("/"), os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")
    if not url or not key: sys.exit("Nastav SUPABASE_URL a SUPABASE_SERVICE_ROLE_KEY.")
    for table, rows in (("kennels", kennels), ("dogs", dogs), ("health_records", health), ("events", events), ("event_results", results)):
        push(table, rows, url, key)
    print("Hotovo. Importované záznamy mají source = 'kchnd-import' a verified = false.")


if __name__ == "__main__":
    main()
