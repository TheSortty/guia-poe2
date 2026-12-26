"""Instala Path of Building (PoE 2) como herramientas de Claude (MCP). Solo Windows, Python 64 bits.

  python instalar.py                 baja unos 60 MB del repositorio oficial, instala y conecta
  python instalar.py --destino RUTA  otra carpeta (sin acentos ni espacios)
  python instalar.py --sin-registrar no toca la configuración de Claude
"""
import argparse, hashlib, json, os, shutil, subprocess, sys, time, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

AQUI = Path(__file__).resolve().parent
VERSION = "v0.26.0"
ORIGEN = f"https://raw.githubusercontent.com/PathOfBuildingCommunity/PathOfBuilding-PoE2/{VERSION}/"
PROPIOS = ["lanzar.py", "server.lua", "poe_account.py", "craft_data.py", "data_sync.py", "herramientas/combo.lua"]
MCP = "path-of-building"


def local(ruta):
    for de, a in (("src/", "pob-test-combo/"), ("runtime/lua/", "lua/"), ("runtime/", "")):
        if ruta.startswith(de):
            return a + ruta[len(de):]
    raise ValueError(ruta)


def blob(b):
    return hashlib.sha1(b"blob %d\0" % len(b) + b).hexdigest()


def bajar(origen, destino, ruta, sha):
    if ".." in ruta or ":" in ruta:
        sys.exit(f"Ruta rara en el manifiesto: {ruta}")
    f = destino / local(ruta)
    if f.exists() and blob(f.read_bytes()) == sha:
        return
    for intento in range(4):
        try:
            with urllib.request.urlopen(origen + urllib.parse.quote(ruta), timeout=60) as r:
                b = r.read()
            break
        except OSError:
            if intento == 3:
                raise
            time.sleep(3 * (intento + 1))
    if blob(b) != sha:
        b = b.replace(b"\r\n", b"\n")
    if blob(b) != sha:
        sys.exit(f"{ruta} no coincide con el oficial; no se instala.")
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_bytes(b)


def parchar(destino):
    for nombre, d in json.loads((AQUI / "cambios.json").read_text("utf-8")).items():
        f = destino / "pob-test-combo" / nombre
        lineas = f.read_bytes().replace(b"\r\n", b"\n").decode("utf-8").split("\n")
        for i1, i2, nuevas in reversed(d["ops"]):
            lineas[i1:i2] = nuevas
        b = "\n".join(lineas).encode("utf-8")
        if hashlib.sha256(b).hexdigest() != d["sha256"]:
            sys.exit(f"No pude aplicar los cambios a {nombre}.")
        f.write_bytes(b)


def registrar(cmd):
    claude = shutil.which("claude")
    if claude:  # Claude Code (terminal y pestaña Code)
        subprocess.run([claude, "mcp", "remove", "-s", "user", MCP], capture_output=True)
        r = subprocess.run([claude, "mcp", "add", "-s", "user", MCP, "--", *cmd], capture_output=True, text=True)
        print("Claude Code: conectado" if r.returncode == 0 else f"Claude Code: falló ({r.stderr.strip()})")
    cfg = Path(os.environ.get("APPDATA", "")) / "Claude" / "claude_desktop_config.json"
    if cfg.parent.is_dir():  # Claude de escritorio
        try:
            data = json.loads(cfg.read_text("utf-8-sig")) if cfg.exists() else {}
        except ValueError:
            print(f"No toqué {cfg}: tiene un error de formato.")
        else:
            if cfg.exists():
                shutil.copy2(cfg, cfg.with_suffix(".json.bak"))
            data.setdefault("mcpServers", {})[MCP] = {"command": cmd[0], "args": cmd[1:]}
            cfg.write_text(json.dumps(data, indent=2), "utf-8")
            print("Claude de escritorio: conectado")
    print("Si no aparece, agregá esto en la configuración MCP:")
    print(json.dumps({"mcpServers": {MCP: {"command": cmd[0], "args": cmd[1:]}}}, indent=2))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--destino", default=os.environ.get("SystemDrive", "C:") + "\\pob-mcp")
    p.add_argument("--origen", default=ORIGEN, help=argparse.SUPPRESS)
    p.add_argument("--sin-registrar", action="store_true")
    a = p.parse_args()
    if os.name != "nt" or sys.maxsize < 2**32:
        sys.exit("Hace falta Windows y Python de 64 bits.")
    destino = Path(a.destino).resolve()
    if not str(destino).isascii() or " " in str(destino):
        sys.exit("Elegí una carpeta sin acentos ni espacios (--destino).")
    destino.mkdir(parents=True, exist_ok=True)

    archivos = json.loads((AQUI / "manifiesto.json").read_text("utf-8"))
    print(f"Bajando {len(archivos)} archivos de Path of Building {VERSION}...")
    with ThreadPoolExecutor(12) as ex:
        list(ex.map(lambda x: bajar(a.origen, destino, *x), archivos.items()))
    parchar(destino)
    for n in PROPIOS:
        (destino / n).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(AQUI / n, destino / n)

    cmd = [sys.executable, str(destino / "lanzar.py")]
    print("Probando...")
    r = subprocess.run(cmd, input='{"jsonrpc":"2.0","id":1,"method":"tools/list"}\n', capture_output=True,
                       text=True, encoding="utf-8", errors="replace", timeout=600)
    try:
        linea = next(l for l in r.stdout.splitlines() if '"tools"' in l)
        n = len(json.loads(linea)["result"]["tools"])
    except (StopIteration, ValueError, KeyError):
        sys.exit("El servidor no arrancó:\n" + r.stderr[-1500:])
    print(f"Anda: {n} herramientas.")
    if not a.sin_registrar:
        registrar(cmd)
    print("Listo. Cerrá Claude del todo (también del área de notificación), abrilo y pedile: 'conectá mi cuenta de PoE'.")


if __name__ == "__main__":
    main()
