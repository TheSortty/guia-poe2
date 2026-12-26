# Personaje: equipo, defensas, gemas y árbol

Índice: [Leer un ítem](#cómo-leer-un-ítem) · [Resistencias](#resistencias) · [Defensas](#defensas) · [Atributos](#atributos) · [Me muero mucho](#me-muero-mucho) · [Gemas](#gemas) · [Árbol](#árbol-de-pasivas) · [Errores reales](#errores-reales-que-ya-cometimos)

## Cómo leer un ítem

- **Color:** blanco (normal, sin mods), azul (mágico, hasta 2), amarillo (raro, hasta 6), naranja (único, mods fijos).
- **Mods (modificadores):** un raro tiene hasta **3 prefijos y 3 sufijos**. En general, los prefijos traen vida, armadura y daño; los sufijos, resistencias, atributos y velocidad.
- **Mod implícito:** el que trae la base, separado del resto. En el texto copiado dice `(implicit)`. No cuenta para el límite de 6 ni se puede sacar: un Sapphire Ring siempre trae resistencia al frío, y eso no lo hace especial.
- **Item level (ilvl):** el nivel de la zona donde cayó. Decide qué tan buenos *pueden ser* los mods. No es el nivel que pide para usarlo.
- **En PC:** apuntá al ítem y apretá `Alt` para ver detalles. `Ctrl+C` copia el texto: es lo más cómodo para pegarlo en el chat.
- **Corrupted:** ya no se puede modificar más. Se puede usar igual.

### Qué buscar en cada pieza

| Pieza | Lo importante |
|---|---|
| Arma | Es la mayor parte del daño de una build de ataques. Cambiala seguido en la campaña. Los magos buscan "+ to Level of … Skills" y daño de hechizo |
| Botas | **Movement Speed** primero, después vida y resistencias |
| Pecho, casco, guantes | Vida, resistencias y mucha defensa base |
| Anillos, amuleto, cinturón | Donde más fácil entran resistencias, vida y atributos |

**Regla simple:** vida y resistencias en todo, daño en el arma. Mods de maná en alguien que no gasta maná, o un "% más de daño de fuego" en alguien que no hace fuego, no suman.

## Resistencias

- Reducen el daño de ese elemento. Con 0 % entra todo; con **75 %, que es el máximo normal**, entra un cuarto. Pasar de 60 a 75 baja el daño que entra de 40 a 25: más de un tercio menos.
- **El juego te las baja** a medida que avanzás: −10 % por acto (Acto 2: −10, Acto 3: −20, Acto 4: −30, Acto 5: −40, Acto 6: −50), hasta **−60 % desde los mapas** (área 65). Por eso un personaje que venía bien empieza a morirse sin haber cambiado nada.
- Para estar en 75 % en mapas hacen falta **+135 % de cada una**, sumando todo.
- El caos va aparte: no tiene esa penalización y es difícil de conseguir. Primero las tres elementales.
- **Pasarse un poco sirve** de margen: cuando cambies una pieza, no te quedás corto.
- Arreglo barato: **runas** de resistencia en los sockets del equipo, y anillos o cinturón del trade.

## Defensas

| Defensa | Qué hace | Atributo |
|---|---|---|
| Armour | Baja el daño físico. Rinde mucho contra golpes chicos y poco contra uno enorme | Str |
| Evasion | Chance de que no te peguen | Dex |
| Energy Shield | Una segunda barra arriba de la vida, que se recarga sola | Int |

Elegí la que dice tu build y juntá esa: mezclar de a poquito rinde menos. **Al comparar dos piezas, mirá siempre cuánta defensa perdés**, no solo lo que ganás.

La vida es de todos: buscala en cada pieza que pueda tenerla.

## Atributos

Strength, Dexterity e Intelligence son **la llave para usar cosas**: cada gema y cada pieza pide un mínimo.

- **Cada support colocado pide 5 de su color**, y se suman entre todos: rojo pide Str, verde Dex, azul Int. Cuatro supports verdes son 20 de Dex.
- **Muchas habilidades piden dos atributos.** Las de espada, por ejemplo, piden Str y Dex a la vez, aunque la clase arranque fuerte en uno solo.
- **El pedido crece con el nivel de la gema.** En una que reparte mitad y mitad (como Engage): nivel 5 pide 17 de cada uno, nivel 7 pide 24, nivel 9 pide 32.

- Si una gema se pone roja o deja de andar después de cambiar equipo, casi seguro perdiste atributos.
- Los nodos chicos de "Attribute" del árbol dejan elegir cuál de los tres. Sirven para tapar agujeros. **No elijas todos iguales:** repartilos según lo que piden las gemas que vas a usar en los próximos niveles.
- **Para cambiar uno ya elegido**, devolvés ese punto (ver "Respec") y lo ponés de nuevo eligiendo otro. En niveles bajos cuesta poco oro.
- **Dejá margen.** Subir de nivel una gema pide más atributos: si estás justo, el próximo nivel no entra.

## Me muero mucho

Revisá en orden y frená en el primero que falle:

1. **Resistencias** elementales por debajo de 60-75 %.
2. **Recompensas de la campaña sin buscar**: dan resistencias, vida y Spirit (tabla en `campania.md`).
3. **Vida**: si varias piezas no tienen "maximum Life", ahí está el agujero.
4. **Nivel:** estás 3 o más niveles abajo del área (el nivel de la zona figura en el mapa). Repetí la zona anterior o hacé opcionales.
5. **Equipo viejo:** piezas de hace 10 niveles o más.
6. **Frasco de vida** viejo o sin cargas.
7. **Posición:** quedarse quieto. Muchos golpes que matan de una se esquivan, y no hay equipo que los aguante.
8. En mapas: **los mods del waystone** (ver `mapas.md`).

El **Death Recap** (la pantalla al morir) muestra qué daño te mató. Si fue de un elemento, es resistencia; si fue físico, es armadura, evasión o esquivar.

## Gemas

- Las habilidades salen de **gemas sin tallar (uncut)**: click derecho y elegís qué habilidad hacer. Una uncut nivel 7 puede hacer cualquier habilidad que se desbloquee hasta ese nivel, y sale en nivel 7.
- **Para subir una gema**, usá una uncut del mismo tipo y de nivel mayor sobre ella.
- **Nivel de personaje que pide cada gema:** 1→1, 2→3, 3→6, 4→10, 5→14, 6→18, 7→22, 8→26, 9→31, 10→36, 11→41, 12→46, 13→52, 14→58, 15→64, 16→66, 17→72, 18→78, 19→84, 20→90. Si la principal está dos o más escalones abajo de lo que ya podés usar, subila.
- **Tres tipos:** Skill (activas), Spirit (auras, heraldos, minions: quedan prendidas y reservan **Spirit**) y Support (mejoran a otra).

### Supports

- Una gema tallada empieza con **2 lugares**. Los **Jeweller's Orbs** la dejan en un número fijo: Lesser → 3, Greater → 4, Perfect → 5. No hace falta ir en orden: un Greater lleva una de 2 a 4.
- El Perfect es caro. **Con 4 en la habilidad principal alcanza** por mucho tiempo.
- No se pueden poner dos supports de la misma familia en una habilidad (por ejemplo, dos versiones del mismo efecto): el juego no te deja. El mismo support sí puede ir en habilidades distintas.
- **Mirá las etiquetas (tags).** Un support que dice "Melee" no hace nada en una habilidad sin esa etiqueta, aunque parezca cuerpo a cuerpo. Es el error más común.
- **Prioridad:** primero la habilidad con la que matás. Después el resto.
- Una gema mal tallada no se pierde: **The Hooded One** la vuelve uncut a cambio de oro (nuevo en 1.0). Ojo: según las guías, se pierden los lugares de support que le habías agregado.

## Árbol de pasivas

- Un punto por nivel, más los de la campaña. Los nodos grandes (**Notables**) valen el viaje; los chicos son el camino.
- **Seguí el orden de tu guía.** Si hay que elegir, andá al Notable que más daño o vida dé por punto gastado, contando el camino.
- **Joyas:** van en los engarces (Jewel Socket) del árbol. Una joya con 2 o 3 mods de tu build suele costar muy poco y rinde más que varios nodos chicos.
- **Weapon Set:** esos puntos se pueden asignar distinto para cada set de armas. Al principio ponelos igual en los dos.

### Respec (deshacer puntos)

Se paga con oro, a **The Hooded One** (en el pueblo, desde el Acto 1) o a **Doryani** después de la campaña. Elegís "Refund Passives", marcás los nodos y confirmás. El precio sube con el nivel, así que los cambios grandes convienen temprano. Planeá primero el camino nuevo y devolvé solo lo necesario. [Más detalle](https://gamertagmythras.com/blog/path-of-exile-2/path-of-exile-2-how-to-respec) (escrito para el último parche de Early Access).

## Errores reales que ya cometimos

Nos pasaron jugando. Usalos para avisar antes:

- **Cambiar una daga y perder Intelligence:** las gemas dejaron de funcionar. Se arregló con una runa, pero hay que mirar los tres atributos *antes* de comprar.
- **Comprar botas "mejores" y perder 171 de armadura** sin darse cuenta. Decí siempre lo que se pierde.
- **Comprar algo que cumple justo** con lo pedido. A los dos niveles no alcanza.
- **Un aura que no hacía nada:** Herald of Blood, en una build que no provocaba sangrado. Preguntate qué activa cada cosa.
- **Creerle a un número del simulador sin leer la gema.** Path of Building mostraba +30 % con un mod de Rage "on Melee Hit" y la habilidad no tenía la etiqueta Melee.
- **Sacar nodos que sí servían.** Si la persona duda de un consejo, medí o revisá de nuevo: a veces tiene razón.
- **Poner un frasco de vida en el segundo lugar:** no se puede, ese es para maná.
- **Gastar mucho por +2 %.** Si la mejora no se siente, guardá la moneda.
- **Poner todos los atributos en Strength con un personaje de espadas:** al nivel 19 tenía 16 de Dex y no podía poner ninguna gema nueva.
- **Gastar puntos en nodos para un arma que todavía no tenía** (dos armas, usando una de dos manos): no hacían nada. Primero lo que funciona con lo puesto hoy.
