// Barevné rázy a pomocné funkce pro zobrazení
export const COLORS: Record<string, { label: string; sw: string; group: string }> = {
  zluta: { label: "žlutá", sw: "y", group: "ZZ" },
  zihana: { label: "žíhaná", sw: "b", group: "ZZ" },
  cerna: { label: "černá", sw: "k", group: "CS" },
  plastova: { label: "černá plášťová", sw: "k", group: "CS" },
  skvrnita: { label: "skvrnitá", sw: "h", group: "CS" },
  modra: { label: "modrá", sw: "m", group: "M" },
  cerna_z_modrych: { label: "černá z modrých", sw: "k", group: "M" },
  sedy_tygr: { label: "šedý tygr", sw: "t", group: "ST" },
};
export const GROUPS: Record<string, string> = { ZZ: "Žlutá a žíhaná", CS: "Černá a skvrnitá", M: "Modrá", ST: "Šedý tygr" };

export const EVENT_KINDS: Record<string, string> = {
  show: "Výstava", breed_survey: "Bonitace", exam: "Zkouška", competition: "Soutěž", other: "Akce",
};
export const LITTER_STATUS: Record<string, string> = {
  planned: "Plánovaný", born: "Narozený", available: "Štěňata k mání", closed: "Odchovaný",
};

export const fmtDate = (d?: string | null) => {
  if (!d) return "?";
  const [y, m, dd] = d.slice(0, 10).split("-");
  return `${+dd}. ${+m}. ${y}`;
};
export const year = (d?: string | null) => (d ? d.slice(0, 4) : "?");
export const ageYears = (d?: string | null) =>
  d ? Math.floor((Date.now() - Date.parse(d)) / 3.156e10) : null;

export type Dog = {
  id: string; name: string; call_name: string | null; sex: "M" | "F"; birth_date: string | null; death_date: string | null; is_deceased: boolean;
  color: string | null; color_group: string | null; reg_no: string | null; kennel_id: string | null; sire_id: string | null;
  dam_id: string | null; litter_id: string | null; breeding_approved: boolean; titles: string | null; about: string | null;
  photo_url: string | null; owner_public_name: string | null; verified: boolean; chip: string | null;
};

// Pole, která lze navrhovat ke změně (musí odpovídat cr_allowed_columns v databázi)
export type Field = { key: string; label: string; type: "text" | "date" | "number" | "textarea" | "select" | "bool" | "dog" | "kennel"; options?: [string, string][]; sex?: "M" | "F" };
const colorOpts = Object.entries(COLORS).map(([k, v]) => [k, v.label] as [string, string]);
export const ENTITY_FIELDS: Record<string, { label: string; fields: Field[] }> = {
  dog: {
    label: "Pes",
    fields: [
      { key: "name", label: "Celé jméno (včetně stanice)", type: "text" },
      { key: "call_name", label: "Volací jméno", type: "text" },
      { key: "sex", label: "Pohlaví", type: "select", options: [["M", "pes"], ["F", "fena"]] },
      { key: "birth_date", label: "Datum narození", type: "date" },
      { key: "death_date", label: "Datum úmrtí", type: "date" },
      { key: "is_deceased", label: "Už nežije (datum neznám)", type: "bool" },
      { key: "color", label: "Barevný ráz", type: "select", options: colorOpts },
      { key: "reg_no", label: "Číslo zápisu", type: "text" },
      { key: "chip", label: "Čip", type: "text" },
      { key: "kennel_id", label: "Chovatelská stanice", type: "kennel" },
      { key: "sire_id", label: "Otec", type: "dog", sex: "M" },
      { key: "dam_id", label: "Matka", type: "dog", sex: "F" },
      { key: "breeding_approved", label: "Uchovněn/a", type: "bool" },
      { key: "titles", label: "Tituly", type: "text" },
      { key: "owner_public_name", label: "Majitel (zveřejnit jméno)", type: "text" },
      { key: "about", label: "O psovi", type: "textarea" },
    ],
  },
  kennel: {
    label: "Chovatelská stanice",
    fields: [
      { key: "name", label: "Název stanice", type: "text" },
      { key: "breeder_name", label: "Chovatel", type: "text" },
      { key: "region", label: "Kraj", type: "text" },
      { key: "city", label: "Obec", type: "text" },
      { key: "email", label: "E-mail", type: "text" },
      { key: "phone", label: "Telefon", type: "text" },
      { key: "web", label: "Web", type: "text" },
      { key: "facebook", label: "Facebook / Instagram", type: "text" },
      { key: "founded_year", label: "Rok založení", type: "number" },
      { key: "about", label: "O stanici", type: "textarea" },
    ],
  },
  litter: {
    label: "Vrh",
    fields: [
      { key: "letter", label: "Písmeno vrhu", type: "text" },
      { key: "sire_id", label: "Otec", type: "dog", sex: "M" },
      { key: "dam_id", label: "Matka", type: "dog", sex: "F" },
      { key: "status", label: "Stav", type: "select", options: Object.entries(LITTER_STATUS) },
      { key: "birth_date", label: "Datum narození", type: "date" },
      { key: "expected_date", label: "Očekávaný termín", type: "date" },
      { key: "males", label: "Počet psů", type: "number" },
      { key: "females", label: "Počet fen", type: "number" },
      { key: "available_males", label: "Volní psi", type: "number" },
      { key: "available_females", label: "Volné feny", type: "number" },
      { key: "note", label: "Poznámka pro zájemce", type: "textarea" },
    ],
  },
  health_record: {
    label: "Zdravotní vyšetření",
    fields: [
      { key: "kind", label: "Vyšetření", type: "select", options: [["DKK (kyčle)", "DKK (kyčle)"], ["DLK (lokty)", "DLK (lokty)"], ["Srdce (echo)", "Srdce (echo)"], ["Štítná žláza", "Štítná žláza"], ["Oči", "Oči"], ["DNA", "DNA"], ["Jiné", "Jiné"]] },
      { key: "result", label: "Výsledek", type: "text" },
      { key: "exam_date", label: "Datum vyšetření", type: "date" },
      { key: "examiner", label: "Veterinář / pracoviště", type: "text" },
    ],
  },
  event_result: {
    label: "Výsledek z výstavy, zkoušky nebo soutěže",
    fields: [
      { key: "class", label: "Třída / stupeň zkoušky", type: "text" },
      { key: "grade", label: "Hodnocení", type: "text" },
      { key: "placement", label: "Umístění", type: "number" },
      { key: "points", label: "Body", type: "number" },
      { key: "awards", label: "Ocenění (CAC, CACIB, BOB…)", type: "text" },
      { key: "judge", label: "Rozhodčí", type: "text" },
    ],
  },
};
