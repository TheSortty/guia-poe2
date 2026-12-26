"""Login oficial de Path of Exile (OAuth con PKCE) y lectura de personajes de PoE 2.

Usa el mismo cliente público que Path of Building ("pob"), cuyo redirect es localhost:49082-49084.
El token queda en poe_token.json junto a este archivo (no compartirlo).

  python poe_account.py login          abre el navegador y espera la autorización (5 min)
  python poe_account.py list           lista de personajes (JSON)
  python poe_account.py get NOMBRE     personaje completo (JSON de la API)
  python poe_account.py trade ARCHIVO  búsqueda en el trade (JSON con league, type/category, stats...)
"""
import base64, hashlib, http.server, json, os, re, secrets, sys, time, urllib.error, urllib.parse, urllib.request, webbrowser

HERE = os.path.dirname(os.path.abspath(__file__))
TOKEN = os.path.join(HERE, "poe_token.json")
CLIENT = "pob"
SCOPES = "account:profile account:characters account:trade"
UA = "OAuth pob/1.0 (pob-mcp local)"


def post_form(url, data):
    req = urllib.request.Request(url, urllib.parse.urlencode(data).encode(),
                                 {"User-Agent": UA, "Content-Type": "application/x-www-form-urlencoded"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def save(tok):
    tok["expires_at"] = time.time() + tok.get("expires_in", 0) - 60
    with open(TOKEN, "w") as f:
        json.dump(tok, f)


def login():
    verifier = secrets.token_urlsafe(48)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_hex(8)
    got = {}

    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            if "code" in q or "error" in q:
                got.update({k: v[0] for k, v in q.items()})
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write("<h2>Listo, ya podés cerrar esta pestaña.</h2>".encode())

        def log_message(self, *a):
            pass

    srv = None
    for port in (49082, 49083, 49084):
        try:
            srv = http.server.HTTPServer(("127.0.0.1", port), H)
            break
        except OSError:
            continue
    if not srv:
        sys.exit("Los puertos 49082-49084 están ocupados (¿PoB abierto haciendo login?).")
    redirect = f"http://localhost:{port}"
    url = "https://www.pathofexile.com/oauth/authorize?" + urllib.parse.urlencode({
        "client_id": CLIENT, "response_type": "code", "scope": SCOPES, "state": state,
        "redirect_uri": redirect, "code_challenge": challenge, "code_challenge_method": "S256"})
    print("Abrí este link si no se abrió solo:\n" + url, file=sys.stderr)
    webbrowser.open(url)
    srv.timeout = 5
    end = time.time() + 300
    while not got and time.time() < end:
        srv.handle_request()
    srv.server_close()
    if not got:
        sys.exit("No llegó la autorización en 5 minutos.")
    if got.get("state") != state or "code" not in got:
        sys.exit("Autorización rechazada o inválida: " + got.get("error", "state distinto"))
    save(post_form("https://www.pathofexile.com/oauth/token", {
        "client_id": CLIENT, "grant_type": "authorization_code", "code": got["code"],
        "redirect_uri": redirect, "scope": SCOPES, "code_verifier": verifier}))
    print(json.dumps({"ok": True}))


def token():
    if not os.path.exists(TOKEN):
        sys.exit("No hay sesión: corré primero el login.")
    with open(TOKEN) as f:
        tok = json.load(f)
    if time.time() >= tok.get("expires_at", 0):
        if not tok.get("refresh_token"):
            sys.exit("La sesión venció: corré de nuevo el login.")
        save(post_form("https://www.pathofexile.com/oauth/token", {
            "client_id": CLIENT, "grant_type": "refresh_token", "refresh_token": tok["refresh_token"]}))
        with open(TOKEN) as f:
            tok = json.load(f)
    return tok["access_token"]


def api(path):
    req = urllib.request.Request("https://api.pathofexile.com" + path,
                                 headers={"User-Agent": UA, "Authorization": "Bearer " + token()})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read().decode("utf-8")


TRADE = "https://www.pathofexile.com/api/trade2"
STATS_CACHE = os.path.join(HERE, "trade_stats.json")


def trade_req(url, body=None):
    headers = {"User-Agent": UA, "Authorization": "Bearer " + token()}
    if body is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(body).encode()
    req = urllib.request.Request(url, body, headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 429:
            sys.exit(f"El trade pide esperar {e.headers.get('Retry-After', '60')} s (límite de pedidos).")
        sys.exit(f"Trade HTTP {e.code}: {e.read().decode('utf-8', 'replace')[:300]}")


def norm(text):
    return re.sub(r"[+-]?\d+(\.\d+)?", "#", text.lower()).replace("+#", "#").strip()


def stat_index():
    # ponytail: caché sin vencimiento; borrar trade_stats.json si GGG cambia los ids en una liga nueva
    if not os.path.exists(STATS_CACHE):
        data = trade_req(TRADE + "/data/stats")
        with open(STATS_CACHE, "w", encoding="utf-8") as f:
            json.dump(data, f)
    with open(STATS_CACHE, encoding="utf-8") as f:
        data = json.load(f)
    idx = {}
    for group in data["result"]:
        for e in group["entries"]:
            idx.setdefault((group["id"], norm(e["text"])), e["id"])
    return idx


def stat_id(spec, idx, prefer_local):
    if spec.get("id"):
        return spec["id"]
    key = norm(spec["text"])
    keys = [key + " (local)", key] if prefer_local and not key.endswith("(local)") else [key]
    for kind in ([spec["type"]] if spec.get("type") else ["explicit", "pseudo", "implicit", "rune"]):
        for k in keys:
            if (kind, k) in idx:
                return idx[(kind, k)]
    near = sorted({t for (_, t) in idx if key[:12] in t})[:8]
    sys.exit(f"No encontré el stat '{spec['text']}' en el trade. Parecidos: {near}")


def item_text(item):
    """Ítem de la API del trade -> texto que entiende PoB (igual que TradeQueryRequests.lua)."""
    def line(m):
        flags = "" if isinstance(m, str) else "".join("{%s}" % k for k, v in (m.get("flags") or {}).items() if v)  # {crafted}, {desecrated}...
        m = m if isinstance(m, str) else m.get("description", "")
        return flags + re.sub(r"\[(?:[^\]|]*\|)?([^\]|]*)\]", r"\1", m)  # [Resistances|Cold Resistance] -> Cold Resistance
    props = {p["name"]: p["values"][0][0] for p in item.get("properties", []) if p.get("values")}
    out = ["Rarity: " + item.get("rarity", "Rare")]
    if item.get("name"):
        out.append(item["name"])
    out.append(item["typeLine"])
    for k, label in (("Spirit", "Spirit"), ("Armour", "Armour"), ("Evasion Rating", "Evasion"), ("Energy Shield", "Energy Shield")):
        if k in props:
            out.append(f"{label}: {props[k]}")
    if "Quality" in props:
        out.append("Quality: " + props["Quality"].strip("+%"))
    if item.get("ilvl"):
        out.append(f"Item Level: {item['ilvl']}")
    imp = item.get("enchantMods", []) + item.get("runeMods", []) + item.get("implicitMods", [])
    out.append(f"Implicits: {len(imp)}")
    out += [line(m) for m in imp]
    out += [line(m) for m in item.get("explicitMods", [])]
    if item.get("corrupted"):
        out.append("Corrupted")
    return "\n".join(out)


def trade(path):
    with open(path, encoding="utf-8") as f:
        a = json.load(f)
    league = a["league"]
    filters, q = {}, {"status": {"option": a.get("status", "online")}}
    if a.get("name"):
        q["name"] = a["name"]
    if a.get("type"):
        q["type"] = a["type"]
    if a.get("category"):
        filters["type_filters"] = {"filters": {"category": {"option": a["category"]}}}
    if a.get("rarity"):
        filters.setdefault("type_filters", {"filters": {}})["filters"]["rarity"] = {"option": a["rarity"]}
    req = {k: {"max": v} for k, v in (a.get("max_req") or {}).items() if v}
    # el trade descarta con max de str/dex/int los ítems que no piden atributos (anillos, amuletos, cinturones)
    if (a.get("category") or "").startswith("accessory"):
        req = {k: v for k, v in req.items() if k == "lvl"}
    if req:
        filters["req_filters"] = {"filters": req}
    if a.get("max_price"):
        filters["trade_filters"] = {"filters": {"price": {"max": a["max_price"], "option": a.get("currency", "exalted")}}}
    if a.get("stats"):
        idx = stat_index()
        # en armas y armaduras los mods propios del ítem son los "(Local)"
        # ponytail: con solo `type` de un anillo/amuleto también prefiere local; pasar el id si hace falta el global
        local = (a.get("category") or "").startswith(("weapon", "armour")) or (bool(a.get("type")) and not a.get("category"))
        q["stats"] = [{"type": "and", "filters": [
            {"id": stat_id(s, idx, local), "value": {k: s[k] for k in ("min", "max") if s.get(k) is not None}}
            for s in a["stats"]]}]
    if filters:
        q["filters"] = filters
    body = {"query": q, "sort": {"price": "asc"}}
    lg = urllib.parse.quote(league)
    res = trade_req(f"{TRADE}/search/poe2/{lg}", body)
    out = {"total": res.get("total", 0), "url": f"https://www.pathofexile.com/trade2/search/poe2/{lg}/{res.get('id')}", "items": []}
    hashes = res.get("result", [])[: min(int(a.get("limit", 10)), 10)]
    if hashes:
        got = trade_req(f"{TRADE}/fetch/{','.join(hashes)}?query={res['id']}")
        for e in got.get("result", []):
            if not e:
                continue
            p = (e.get("listing") or {}).get("price") or {}
            out["items"].append({"price": p.get("amount"), "currency": p.get("currency"),
                                 "seller": ((e.get("listing") or {}).get("account") or {}).get("name"),
                                 "whisper": (e.get("listing") or {}).get("whisper"),
                                 "item_string": item_text(e["item"])})
    print(json.dumps(out, ensure_ascii=False))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "login":
        login()
    elif cmd == "list":
        print(api("/character/poe2"))
    elif cmd == "trade" and len(sys.argv) > 2:
        trade(sys.argv[2])
    elif cmd == "get" and len(sys.argv) > 2:
        print(api("/character/poe2/" + urllib.parse.quote(sys.argv[2])))
    else:
        sys.exit(__doc__)
