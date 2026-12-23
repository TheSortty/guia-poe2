"""Precios de PoE 2 en vivo, desde poe.ninja. Solo usa la librería estándar de Python.

  python precios.py                      cambio del día (divine, chaos, exalted)
  python precios.py "essence of the body" omen    busca por nombre, en inglés
  python precios.py 6 chaos              convierte 6 chaos a las otras monedas
  python precios.py --top Ritual         lo más caro de una categoría
  python precios.py --liga "Otra Liga"   si cambió la liga (sirve con todo lo anterior)
  python precios.py --prueba             se revisa a sí mismo, sin internet
"""
import argparse, json, sys, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor

LIGA = "Conquerors of Wraeclast"  # cambiar cuando empiece una liga nueva
TIPOS = ["Currency", "Essences", "Ritual", "Abyss", "Runes", "Fragments", "Forgemarks", "Breach"]
URL = "https://poe.ninja/poe2/api/economy/exchange/current/overview?"


def bajar(liga, tipo):
    req = urllib.request.Request(URL + urllib.parse.urlencode({"league": liga, "type": tipo}),
                                 headers={"User-Agent": "Mozilla/5.0"})
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            return tipo, json.load(r)
    except (urllib.error.URLError, TimeoutError, ValueError) as e:
        return tipo, e


def filas(datos):
    """[(nombre, valor en exalted, cambio % de 7 días, medido en divines)], de más caro a más barato."""
    ex = datos["core"]["rates"]["exalted"]
    nombres = {i["id"]: i["name"] for i in datos["core"].get("items", []) + datos.get("items", [])}
    out = [(nombres.get(l["id"], l["id"]), l["primaryValue"] * ex,
            (l.get("sparkline") or {}).get("totalChange")) for l in datos["lines"] if l.get("primaryValue")]
    return sorted(out, key=lambda f: -f[1])


def convertir(cantidad, moneda, tasas):
    """tasas = cuántos exalted y cuántos chaos vale 1 divine."""
    por_divine = {"divine": 1.0, **tasas}
    divines = cantidad / por_divine[moneda]
    return {m: divines * por_divine[m] for m in ("exalted", "chaos", "divine")}


def fila(f):
    cambio = "" if f[2] is None else f"  ({f[2]:+.0f} % contra el divine en 7 días)"
    return f"  {f[0]}: {f[1]:,.1f} ex{cambio}"


def prueba():
    d = {"core": {"rates": {"exalted": 300, "chaos": 30}, "items": []},
         "items": [{"id": "a", "name": "Cosa A"}, {"id": "b", "name": "Cosa B"}],
         "lines": [{"id": "a", "primaryValue": 0.01}, {"id": "b", "primaryValue": 2, "sparkline": {"totalChange": -5}}]}
    assert [f[0] for f in filas(d)] == ["Cosa B", "Cosa A"]
    assert abs(filas(d)[1][1] - 3) < 1e-9
    assert abs(convertir(6, "chaos", d["core"]["rates"])["exalted"] - 60) < 1e-9
    print("OK")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("buscar", nargs="*")
    p.add_argument("--liga", default=LIGA)
    p.add_argument("--top", choices=TIPOS)
    p.add_argument("--prueba", action="store_true")
    a = p.parse_args()
    if a.prueba:
        return prueba()

    es_conversion = len(a.buscar) == 2 and a.buscar[1].lower() in ("exalted", "chaos", "divine")
    tipos = [a.top] if a.top else TIPOS if a.buscar and not es_conversion else []
    with ThreadPoolExecutor(4) as pool:
        datos = dict(pool.map(lambda t: bajar(a.liga, t), dict.fromkeys(["Currency", *tipos])))
    base = datos["Currency"]
    if isinstance(base, Exception) or not base.get("lines"):
        sys.exit(f"No pude leer poe.ninja para la liga «{a.liga}»: {base if isinstance(base, Exception) else 'sin datos'}.\n"
                 "Si empezó una liga nueva, probá con --liga \"Nombre\".")
    tasas = {m: base["core"]["rates"][m] for m in ("exalted", "chaos")}
    print(f"{a.liga}: 1 divine = {tasas['exalted']:.0f} exalted = {tasas['chaos']:.1f} chaos; "
          f"1 chaos = {tasas['exalted'] / tasas['chaos']:.1f} exalted")

    if es_conversion:
        r = convertir(float(a.buscar[0].replace(",", ".")), a.buscar[1].lower(), tasas)
        print("  " + " = ".join(f"{v:,.2f} {m}" for m, v in r.items()))
        return
    for t in tipos:
        if isinstance(datos[t], Exception):
            print(f"  [{t}] no respondió: {datos[t]}")
            continue
        fs = filas(datos[t])
        if not a.top:
            fs = [f for f in fs if any(w.lower() in f[0].lower() for w in a.buscar)]
        if fs:
            print(f"[{t}]")
            print("\n".join(fila(f) for f in fs[:15]))


if __name__ == "__main__":
    main()
