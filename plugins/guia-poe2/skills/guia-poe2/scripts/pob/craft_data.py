"""Crafteo y precios de PoE 2 con los datos de Craft of Exile y poe.ninja (bajados por data_sync.py).

  python craft_data.py pool "Heavy Belt" 65 [filtro] [min_mod_level]   mods posibles a ese ilvl
  python craft_data.py make ARCHIVO.json                               valida mods -> líneas del ítem
  python craft_data.py rates [cantidad moneda]                         cotizaciones (y conversión)
Salida en JSON por stdout. Pesos de Craft of Exile = estimaciones de la comunidad.
"""
import json, os, re, sys
import data_sync

DATA = data_sync.DATA
MAX_AFFIX = {"normal": 0, "magic": 1, "rare": 3}
ALIAS = {"c": "chaos", "chaos": "chaos", "ex": "exalted", "exa": "exalted", "exalt": "exalted", "exalted": "exalted",
         "div": "divine", "divine": "divine", "d": "divine", "alch": "alch", "alchemy": "alch"}


def load(name):
    with open(os.path.join(DATA, name), encoding="utf-8") as f:
        return json.load(f)


def coe():
    data_sync.sync()  # baja solo si el archivo está viejo
    return load("poec_data.json")


def norm(t):
    return re.sub(r"\s+", " ", re.sub(r"[#+\-%\d.]", " ", t.lower())).strip()


def base_of(d, name):
    i = d["bitems"]["name"].get(name)
    if i is None:
        near = [n for n in d["bitems"]["name"] if name.lower() in n.lower() or n.lower() in name.lower()][:8]
        sys.exit(f"No conozco la base '{name}'. Parecidas: {near}")
    return d["bitems"]["seq"][i]["id_base"]


def tiers_at(d, mid, base, ilvl, min_level=0):
    """Tiers del mod en esa base, del peor al mejor, con su número (T1 = el mejor que existe)."""
    ts = d["tiers"].get(mid, {}).get(base) or []
    out = []
    for i, t in enumerate(ts):
        vals = json.loads(t["nvalues"]) if t["nvalues"] else []
        out.append({"tier": len(ts) - i, "ilvl": int(t["ilvl"]), "weight": int(t["weighting"] or 0), "values": vals,
                    "ok": min_level <= int(t["ilvl"]) <= ilvl})
    return out


def fmt_vals(vals):
    g = lambda x: f"{x:g}" if isinstance(x, (int, float)) else str(x)
    return ", ".join(f"{g(v[0])}-{g(v[1])}" if isinstance(v, list) else g(v) for v in vals)


def base_mods(d, base):
    mods = d["modifiers"]
    for mid in d["basemods"].get(base, []):
        m = mods["seq"][mods["ind"][mid]]
        if m["affix"] in ("prefix", "suffix"):
            yield mid, m


def pool(name, ilvl, filt="", min_level=0):
    d = coe()
    base, ilvl = base_of(d, name), int(ilvl)
    groups = {g["id_mgroup"]: g["name_mgroup"] for g in d["mgroups"]["seq"]}
    rows, total = [], {"prefix": 0, "suffix": 0}
    otros = 0
    for mid, m in base_mods(d, base):
        ts = tiers_at(d, mid, base, ilvl, int(min_level))
        w = sum(t["weight"] for t in ts if t["ok"])
        if m["id_mgroup"] != "1":  # desecrados / esencias: no salen con orbes comunes
            otros += 1
            continue
        if not w:
            continue
        total[m["affix"]] += w
        rows.append((m, w, ts))
    out = {"base": name, "ilvl": ilvl, "min_mod_level": int(min_level), "prefix": [], "suffix": [],
           "nota": f"Pesos estimados por Craft of Exile. {otros} mods más solo salen por esencia/desecración (no entran en el azar)."}
    for m, w, ts in sorted(rows, key=lambda r: -r[1]):
        if filt and filt.lower() not in m["name_modifier"].lower():
            continue
        ok = [t for t in ts if t["ok"]]
        best = ok[-1]
        nxt = next((t for t in ts if t["ilvl"] > ilvl), None)
        out[m["affix"]].append({
            "mod": m["name_modifier"], "grupo": ",".join(json.loads(m["modgroups"] or "[]")),
            "chance_%": round(100 * w / total[m["affix"]], 2),
            "mejor_tier": f"T{best['tier']} {fmt_vals(best['values'])} (ilvl {best['ilvl']})",
            "tiers": [f"T{t['tier']} {fmt_vals(t['values'])} ilvl{t['ilvl']} w{t['weight']}" for t in reversed(ok)],
            **({"siguiente": f"T{nxt['tier']} {fmt_vals(nxt['values'])} pide ilvl {nxt['ilvl']}"} if nxt else {})})
    return out


def find_mod(d, base, text):
    key = norm(text)
    hits = [(mid, m) for mid, m in base_mods(d, base) if key == norm(m["name_modifier"])]
    hits = hits or [(mid, m) for mid, m in base_mods(d, base) if key in norm(m["name_modifier"])]
    hits.sort(key=lambda h: (h[1]["id_mgroup"] != "1", len(h[1]["name_modifier"])))  # los comunes primero, el más corto
    return hits[0] if hits else (None, None)


def make(spec):
    """spec: {base, ilvl, rarity, mods:[{text, value}]} -> {ok, errors, lines, prefixes, suffixes}"""
    d = coe()
    base, ilvl = base_of(d, spec["base"]), int(spec["ilvl"])
    rarity = (spec.get("rarity") or "rare").lower()
    errors, lines, used, count = [], [], set(), {"prefix": 0, "suffix": 0}
    detalle = []
    for want in spec.get("mods", []):
        mid, m = find_mod(d, base, want["text"])
        if not m:
            errors.append(f"'{want['text']}' no puede salir en {spec['base']}")
            continue
        ts = tiers_at(d, mid, base, ilvl)
        ok = [t for t in ts if t["ok"]]
        if not ok:
            errors.append(f"'{m['name_modifier']}' pide ilvl {ts[0]['ilvl'] if ts else '?'} (el ítem es {ilvl})")
            continue
        val = want.get("value", "max")
        vals = val if isinstance(val, list) else [val]
        tier = None
        if vals == ["max"]:
            tier = ok[-1]
            vals = [v[1] if isinstance(v, list) else v for v in tier["values"]]
        else:
            vals = [float(v) for v in vals]
            for t in reversed(ok):
                tv = t["values"]
                if len(tv) == len(vals) and all((v[0] <= x <= v[1]) if isinstance(v, list) else x == v for v, x in zip(tv, vals)):
                    tier = t
                    break
            if not tier:
                higher = [t for t in ts if t["ilvl"] > ilvl and len(t["values"]) == len(vals) and all(
                    (v[0] <= x <= v[1]) if isinstance(v, list) else x == v for v, x in zip(t["values"], vals))]
                why = f"pide ilvl {higher[0]['ilvl']}" if higher else "fuera de rango"
                errors.append(f"'{m['name_modifier']}' = {fmt_vals(vals)}: {why}; a ilvl {ilvl} el máximo es {fmt_vals(ok[-1]['values'])}")
                continue
        grp = set(json.loads(m["modgroups"] or "[]"))
        if grp & used:
            errors.append(f"'{m['name_modifier']}' repite grupo {sorted(grp & used)} (no pueden salir dos del mismo grupo)")
            continue
        used |= grp
        count[m["affix"]] += 1
        txt = m["name_modifier"].strip()
        for x in vals:
            txt = txt.replace("#", f"{x:g}" if isinstance(x, (int, float)) else str(x), 1)
        lines += txt.split("\n")
        detalle.append(f"{m['affix']} T{tier['tier']} {txt}" + ("" if m["id_mgroup"] == "1" else " (esencia/desecrado)"))
    lim = MAX_AFFIX.get(rarity, 3)
    for a in ("prefix", "suffix"):
        if count[a] > lim:
            errors.append(f"demasiados {'prefijos' if a == 'prefix' else 'sufijos'}: {count[a]} (máximo {lim} en {rarity})")
    return {"ok": not errors, "errors": errors, "lines": lines, "detalle": detalle,
            "prefixes": count["prefix"], "suffixes": count["suffix"]}


def rates(amount=None, cur=None):
    data_sync.sync()
    n = load("ninja_currency.json")
    ex_per_div = n["core"]["rates"]["exalted"]
    names = {i["id"]: i["name"] for i in n["items"]}
    table = {l["id"]: {"name": names.get(l["id"], l["id"]), "div": l["primaryValue"],
                       "ex": round(l["primaryValue"] * ex_per_div, 3)} for l in n["lines"]}
    table["divine"] = {"name": "Divine Orb", "div": 1, "ex": ex_per_div}
    info = load("sync_info.json").get("ninja_currency.json", {})
    out = {"actualizado": info.get("fetched"), "div_en_ex": ex_per_div, "div_en_chaos": n["core"]["rates"]["chaos"],
           "chaos_en_ex": round(table["chaos"]["ex"], 2) if "chaos" in table else None}
    if amount is None:
        out["monedas"] = {k: v for k, v in sorted(table.items(), key=lambda kv: -kv[1]["div"])}
        return out
    c = ALIAS.get(cur.lower(), cur.lower())
    if c not in table:
        c = next((k for k, v in table.items() if cur.lower() in v["name"].lower()), None)
    if not c:
        sys.exit(f"No conozco la moneda '{cur}'")
    div = float(amount) * table[c]["div"]
    out["conversion"] = {"de": f"{amount} {table[c]['name']}", "exalted": round(div * ex_per_div, 1), "divine": round(div, 4),
                         "chaos": round(div * n["core"]["rates"]["chaos"], 2)}
    return out


def demo():
    # sin red: chequea el armado con un mini set de datos
    assert norm("+170 to maximum Life") == norm("+# to maximum Life") == "to maximum life"
    assert fmt_vals([[1, 2], 3.0]) == "1-2, 3"


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    a = sys.argv[1:]
    if not a:
        sys.exit(__doc__)
    if a[0] == "pool" and len(a) >= 3:
        r = pool(a[1], a[2], a[3] if len(a) > 3 else "", a[4] if len(a) > 4 else 0)
    elif a[0] == "make" and len(a) == 2:
        r = make(json.load(open(a[1], encoding="utf-8")))
    elif a[0] == "rates":
        r = rates(*(a[1:3] if len(a) >= 3 else []))
    elif a[0] == "demo":
        demo()
        r = {"ok": True}
    else:
        sys.exit(__doc__)
    print(json.dumps(r, ensure_ascii=False))
