# Path of Building como herramientas (para Claude)

## Instalar
Si no tenés herramientas `path-of-building`: pedí permiso ("baja unos 60 MB del repositorio oficial de Path of Building"), corré `python "${CLAUDE_SKILL_DIR}/scripts/pob/instalar.py"` y pedile que reinicie Claude. Sin Python: que lo instale.

## Cargar
- **Por defecto:** `load_build` con el código de Export de su Path of Building.
- **Solo si lo elige**, después de decirle el riesgo (`como-usar.md`, camino B): `poe_login` > `poe_characters` > `import_character`.

## Pedido > herramienta
| Pedido | Herramienta |
|---|---|
| Cómo está el personaje | `get_stats` |
| ¿Este ítem sirve? | `compare_item`, `equip_item` |
| Cambiar gema o condiciones | `set_main_skill`, `set_config` |
| Qué nodo | `find_nodes` > `preview_tree` > `tree_picture` (entregá el archivo) |
| Precio de un ítem (B) | `price_check` |
| Buscar mejoras (B) | `trade_search` |
| Orbes, runas, omens | `currency_rates` o `scripts/precios.py` |
| Qué puede salir al craftear | `mod_pool`, `make_item` |
| Qué no calcula PoB | `coverage` |

## Siempre
1. Antes de opinar: personaje actualizado (reimportar o código nuevo).
2. Precios: solo compra instantánea (`status: securable`).
3. De cada ítem: mods, cuáles no sirven, cambio de armadura/evasión/ES, Str/Dex/Int y si sirve para craftear.
4. Con gemas: incluir las de Spirit, cuánto reservan y de dónde sale.
5. Simular de a una cosa.
6. Nunca abrir, mostrar ni compartir `poe_token.json`.
7. Respuesta corta, un paso por vez.

## Trampas conocidas
- `trade_search` filtra por nivel y atributos del build: en carcajes devuelve 0 (usá `price_check` o pasá el link), en joyas hace falta `any_req: true`.
- Sin login no andan `price_check` ni `trade_search`: usá `scripts/precios.py` y filtros a mano en el trade.
- La importación directa apaga las recompensas permanentes de campaña por debajo del nivel 65: las resistencias pueden verse 10 % más bajas que en el juego.
- El segundo set de armas suma solo mientras está activo.
- Impale: sin `set_config` con `impaleSource` e `impaleUptime`, el daño sale muy bajo.
- `mod_pool` son pesos estimados por la comunidad (Craft of Exile), de uso personal: no los publiques ni prometas una chance.
- Guía dentro del juego: archivos `.build` (JSON) en `Documents\My Games\Path of Exile 2\BuildPlanner`. Copiá la estructura de uno que exporte el juego.
