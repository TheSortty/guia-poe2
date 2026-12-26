"""Baja los datos de Craft of Exile (PoE 2) y las cotizaciones de poe.ninja a data/.

  python data_sync.py           baja solo lo viejo (Craft of Exile > 24 h, poe.ninja > 1 h)
  python data_sync.py --force   baja todo de nuevo
  python data_sync.py --coe-hours 48 --ninja-hours 2

Datos de Craft of Exile: estimaciones de la comunidad, para uso personal (no subirlos a ningún repo).
"""
import argparse, json, os, sys, time, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "data")
UA = "Mozilla/5.0 (personal PoE2 helper; data sync)"
LEAGUE = "Conquerors of Wraeclast"
COE = "https://www.craftofexile.com/json/poe2/"
COE_FILES = {"poec_data.json": COE + "main/poec_data.json",
             "poec_prices.json": COE + "prices/poec_prices.json",
             "poec_lang.us.json": COE + "lang/poec_lang.us.json",
             "poec_common.json": COE + "poec_common.json"}


def ninja_url(league):
    return ("https://poe.ninja/poe2/api/economy/exchange/current/overview?"
            + urllib.parse.urlencode({"league": league, "type": "Currency"}))


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        body = r.read().decode("utf-8")
    # Craft of Exile envuelve el JSON como JS ("poecd={...};"): se toma el primer objeto desde la primera {
    i = body.find("{")
    if i < 0:
        raise ValueError("respuesta sin JSON")
    return json.JSONDecoder().raw_decode(body, i)[0]


def sync(force=False, coe_hours=24, ninja_hours=1, league=LEAGUE, verbose=False):
    log = (lambda m: print(m, file=sys.stderr)) if verbose else (lambda m: None)
    os.makedirs(DATA, exist_ok=True)
    info_path = os.path.join(DATA, "sync_info.json")
    info = json.load(open(info_path, encoding="utf-8")) if os.path.exists(info_path) else {}
    jobs = [(name, url, coe_hours) for name, url in COE_FILES.items()]
    jobs.append(("ninja_currency.json", ninja_url(league), ninja_hours))
    for name, url, hours in jobs:
        path = os.path.join(DATA, name)
        if not force and os.path.exists(path) and time.time() - os.path.getmtime(path) < hours * 3600:
            log(f"{name}: al día")
            continue
        try:
            data = fetch(url)  # secuencial, de a uno
        except Exception as e:
            log(f"{name}: falló ({e}); queda el archivo anterior si había")
            continue
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False)
        os.replace(tmp, path)
        info[name] = {"url": url, "fetched": time.strftime("%Y-%m-%d %H:%M:%S"), "epoch": int(time.time())}
        log(f"{name}: bajado")
    with open(info_path, "w", encoding="utf-8") as f:
        json.dump(info, f, indent=1)
    return info


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--coe-hours", type=float, default=24)
    ap.add_argument("--ninja-hours", type=float, default=1)
    ap.add_argument("--league", default=LEAGUE)
    a = ap.parse_args()
    sys.stderr.reconfigure(encoding="utf-8")
    sync(a.force, a.coe_hours, a.ninja_hours, a.league, verbose=True)
