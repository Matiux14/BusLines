# Bus Lines — rutas de autobús para GTA VI (mod VISE)

Mod de trabajo estilo **bus driver**: eliges una línea, te subes al autobús y el GPS
te lleva parada a parada. Al detenerte en cada parada suben pasajeros, cobras y sigues
a la siguiente. Al terminar la línea te pagan el resumen del turno.

> **English:** a bus-driver job mod for GTA VI running on
> [VISE](https://github.com/letilav0/VISE) (Luau). Fixed lines + unlimited custom
> routes, a permanent route-creation HUD with your stop list, passengers that board
> and pay, GPS guidance and per-stop earnings. Written in Spanish; contributions
> welcome.

Es un mod de **Luau para [VISE](https://github.com/letilav0/VISE)** — el loader con el
que ya juegas (runner VODKA / tequila / LarpCity…). Todo el código es tuyo para
modificar.

---

## Características

- **Turno completo estilo bus driver**: GPS rosa + blip de objetivo, parada, espera,
  subida de pasajeros, cobro y siguiente parada.
- **Pago**: $75 por parada completada + $15 por pasajero que consigue subir
  (todo configurable). El acumulado persiste entre sesiones.
- **Reputación y ranking**: estrellas (1-5) que suben con puntualidad y propinas y
  bajan si dejas pasajeros, con **5 rangos** (Novato → Leyenda) que desbloquean
  bonus de pago. Persisten entre sesiones.
- **Pasajeros reales**: esperan junto a la parada, suben al autobús y bajan en la
  siguiente. Usa la librería oficial `npc_director` de VISE con 8 modelos de civiles
  de GTA VI (si falta la librería, el mod sigue funcionando sin pasajeros).
- **4 líneas fijas** (Ocean Beach · Vice Beach Norte · Aeropuerto VCIA · RUTA CS)
  **+ rutas personalizadas ilimitadas** (Alt+A), con nombres propios (Alt+C).
- **HUD permanente mientras creas la ruta**: a la derecha, siempre visible, con la
  **lista de tus paradas** y su distancia a ti — las existentes y las nuevas que
  añades con Alt+G aparecen ahí (la última, marcada con `>`). Se oculta solo al
  empezar el turno.
- **Captura de paradas reales** con Alt+G (busca el refugio/cartel de autobús más
  cercano; si no hay, guarda tu posición).
- **Paradas exactamente donde las pones**: el ajuste automático a carretera viene
  desactivado (`snap_to_road = false`), así que ni al acercarte en autobús ni con
  Alt+P se mueve ninguna. Si lo activas (`true`), al acercarte se mueve sola a la
  calle más cercana (hasta 90 m) para que el autobús nunca entre por un portal.
- **Persistencia total**: rutas, paradas, nombres, correcciones y dinero se guardan
  en `vise.storage` y sobreviven a cerrar el juego.
- **Hot reload**: guardas el archivo y VISE lo recarga solo (~250 ms), sin reiniciar.

---

## Requisitos

- **GTA VI 1.0.2.1** (probado con VISE 0.9.x; el resto de builds pueden funcionar).
- **[VISE](https://github.com/letilav0/VISE)** instalado en tu runner (VODKA,
  tequila, LarpCity, ReVIctory…). El mod solo necesita VISE — no depende de otros mods.
- `enable_overlay = true` en `vise.ini` (viene así por defecto) y
  `frame_gen_compat = off` si quieres ver el HUD (ver
  [Solución de problemas](#solución-de-problemas)).

---

## Instalar

Opción A (automática — detecta VODKA y cualquier carpeta VISE hermana del proyecto):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Crea respaldo `.bak` de cada fichero que sobrescribe e instala en **todas** las
carpetas VISE detectadas. Para indicar la ruta a mano:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Runner "F:\gta6\VODKA"
```

Opción B (manual): copia estos dos ficheros a la carpeta `scripts` de tu runner:

```
scripts\bus_lines.luau      →  <runner>\scripts\bus_lines.luau
scripts\lib\bus_routes.luau →  <runner>\scripts\lib\bus_routes.luau
```

> Si el juego está abierto, VISE los recarga solo (~250 ms). Para quitarlo: borra
> esos dos ficheros de `<runner>\scripts`.

---

## Teclas

| Tecla | Qué hace |
|---|---|
| **Alt+B** | Empieza / termina el turno |
| **Alt+N** | Cambia de línea o ruta (con el turno parado) |
| **Alt+G** | Añade una parada a la ruta elegida (refugio/cartel más cercano, o tu posición) |
| **Alt+↑ / Alt+↓** | Elige la parada seleccionada en el HUD |
| **Alt+P** | **Mueve la parada seleccionada a tu posición** (corrige paradas de líneas fijas también) |
| **Alt+X** | Borra la parada seleccionada |
| **Alt+E** | Cambia el nombre de la parada (ciclo; no hay teclado en pantalla) |
| **Alt+A** | Crea una ruta nueva y la selecciona |
| **Alt+Shift+A** | Borra la ruta seleccionada (solo si es tuya; nunca la última) |
| **Alt+C** | Cambia el nombre de la ruta (ciclo) |

> El mod **no spawnea autobuses**: se roba uno de la calle (o usa el menú VISE →
> *Vehicles* si prefieres probar rápido). No usa la tecla Insert del menú VISE.

---

## Cómo se juega

1. Arranca el juego. VISE carga el script (si algo falla, mira
   `<runner>\vise.log`, buscando `[bus]`).
2. **Consigue un autobús**: para en seco delante de uno y súbete (GTA es GTA).
   Modelos válidos: **Whiffler Bus** (`bus2`), **Whiffler Dashound** (`coach`),
   **Brute Rental Bus** (`rentalbus`), **Whiffler Airport Bus** (`airbus`).
   Si el vehículo no es de la línea, Alt+B te avisa.
3. **Alt+B** → empieza el turno. El GPS marca la siguiente parada.
4. Detente en la parada ~4 segundos → suben pasajeros, cobras y pasa a la siguiente
   (los que subieron bajan en la parada siguiente).
5. **Alt+B** → termina el turno. Verás el resumen: paradas, pasajeros, lo ganado
   y tu rango con las estrellas.

Ajustes de parada: no hace falta frenar del todo — basta con ir a menos de ~7 km/h
dentro de un radio de 14 m (todo configurable).

## Catálogo de rutas de referencia

El catálogo está en `docs/` y se publica con GitHub Pages (fuente: GitHub Actions;
activa `Settings > Pages > Build and deployment > GitHub Actions` si aún no está
habilitado).
Las fichas de GTA6Transit enlazan a sus mapas originales, que se mantienen en el sitio
fuente; sus coordenadas GTFS son esquemáticas y no equivalen a XYZ del juego. La Ruta
CS incluida en BusLines es jugable y su mapa usa las coordenadas XYZ capturadas en el
juego. Las demás rutas personalizadas siguen guardándose localmente en VISE.

---

## Crear tus rutas

Con el turno parado hay un **HUD permanente a la derecha** con la lista de paradas de
la ruta elegida y la distancia de cada una a tu posición. Así se monta una ruta:

1. **Alt+A** crea una ruta nueva ("Ruta 5", "Ruta 6"…) y la selecciona.
2. Recorre el mapa y pulsa **Alt+G** en cada parada → aparece al final de la lista
   (marcada con `>`), con su nombre por defecto "Parada N".
3. **Alt+↑/Alt+↓** elige parada · **Alt+E** le pone nombre (Playa, Hotel, Mercado…) ·
   **Alt+X** la borra si te equivocaste.
4. **Alt+C** renombra la ruta · **Alt+N** cambia entre tus rutas y las 4 líneas fijas.
5. **Alt+B** y a conducirla.

### Corregir una parada mal ubicada (p. ej. dentro de un edificio)

Las coordenadas de ejemplo salen del catálogo de POIs (el *centro* de cada lugar), así
que alguna parada puede caer **dentro de un edificio**. La solución en el juego:

1. Ponte (a pie o en el autobús) en el sitio exacto donde deba estar la parada — en
   la calle, junto al bordillo.
2. **Alt+↑/Alt+↓** hasta tener seleccionada esa parada en el HUD (`elegida #N`).
3. **Alt+P** → la parada se muda a tu posición y se queda exactamente ahí (con
   `snap_to_road = true` la llevaría a la carretera cercana). Se guarda solo.

> En las líneas oficiales la corrección se guarda aparte (`stop_overrides`), sin tocar
> el fichero de datos. También puedes editar las coordenadas a mano en
> `lib/bus_routes.luau` (ver abajo) — al guardar, VISE recarga solo.

### Líneas fijas vs. tus rutas

| | Líneas fijas (1-4) | Tus rutas |
|---|---|---|
| Añadir paradas (Alt+G) | ✗ (Alt+G salta solo a tu primera ruta) | ✓ |
| Borrar / renombrar paradas | ✗ | ✓ (Alt+X / Alt+E) |
| Mover parada (Alt+P) | ✓ (corrección guardada aparte) | ✓ |
| Renombrar ruta (Alt+C) | ✓ | ✓ |
| Borrar ruta (Alt+Shift+A) | ✗ | ✓ (siempre queda al menos una tuya) |

---

## Pasajeros

Con `passengers = true` (por defecto) en cada parada esperan 1-4 civiles junto al
refugio, suben al autobús y bajan en la parada siguiente. Si te vas sin esperar, se
quedan. Se usan los 8 modelos de la lista `rider_models` (hashes de 64 bits del
catálogo oficial de peds de VISE — los nombres de GTA V ya no existen).

La creación de peds usa la librería oficial **`npc_director`** de VISE (viene en el
runner). Si tu versión no la tiene, el mod carga igual pero sin pasajeros: no es un
error.

---

## Reputación y ranking

Cada turno lleva un marcador de **estrellas** (de 1 a `rating_max`; empiezas en
`rating_start` = 3) y un **rango**. Las estrellas se guardan en `vise.storage`
(clave `rating`) y sobreviven a cerrar el juego; el turno actual lleva su propia
hoja de vida (`session_stats`: paradas, pax entregados/perdidos, propinas, quejas).

**Suben:**

| Evento | Estrellas | Config |
|---|---|---|
| Parada completada | +0.1 | `rating_gain_punctual` |
| Cada pasajero que consigue subir | +0.05 | `rating_gain_tips` |

**Bajan:**

| Evento | Estrellas | Config |
|---|---|---|
| Te vas de una parada con gente aún subiendo (queja) | −0.1 | `rating_loss_complaint` |
| Cada pasajero que se queda en la acera | −0.05 | `rating_decay` |
| Terminas el turno con pasajeros perdidos | −0.2 | `rating_loss_missed_stop` |

**Rangos** — la tabla `unlocks` se recalcula sola con tus estrellas:

| Estrellas | Rango | Bonos de pago |
|---|---|---|
| ≥ 1 | Novato | — |
| ≥ 2 | Conductor | — |
| ≥ 3 | Profesional | +$5 por parada |
| ≥ 4 | Experto | +$10 por parada · +$3 por pasajero |
| ≥ 5 | Leyenda | +$20 por parada · +$5 por pasajero · `event_chance` 0.25¹ |

> Como empiezas con 3 estrellas, abres como **Profesional** (+$5 por parada).
> El bono aplicado es siempre el del rango más alto cumplido y se suma a
> `pay_per_stop` / `rider_pay`.
>
> ¹ **Evento de rango**: al completar una parada, con probabilidad `event_chance`
> (0.25 en Leyenda) recibes una **propina extra** en efectivo igual al pago de la
> parada (`🎉 ¡Evento! ...`). Añade `event_chance` a cualquier rango de `unlocks`
> para que ese rango tenga evento.

**Dónde se ve:**

- Durante el turno, en la línea de objetivo: `Parada 3/6 · Hotel · 120 m · ★★★☆☆ Profesional`.
- En el HUD de creación: `ruta 1/4 · 6 paradas · elegida #2 · ★★★☆☆ Profesional`.
- Al cambiar de rango: aviso en pantalla `⭐ Nuevo rango: Experto · ★★★★☆`.
- Evento de rango (Leyenda, 25 % por parada): `🎉 ¡Evento! Hotel · propina extra +$80 (turno $640)`.
- Al terminar el turno: el resumen lleva `· ⭐ Rango · ★★★☆☆`.
- Cada cambio queda en `vise.log`: `reputación +0.10 → 3.10 · ★★★☆☆ · Profesional · parada_ok`.

Con `reputation_system = false` el sistema se apaga por completo (pagos base, sin
bonus ni penalizaciones).

---

## Configuración

Todo está en **`scripts/lib/bus_routes.luau`** — guardas y VISE recarga solo.

### Ajustes generales

| Ajuste | Qué hace |
|---|---|
| `pay_per_stop` | $ por parada completada |
| `rider_pay` | $ por pasajero que sube |
| `stop_radius` | metros para considerar que llegaste a la parada |
| `max_speed` | velocidad máxima (m/s) para que cuente como parada |
| `dwell_seconds` | segundos detenido antes de cobrar |
| `require_bus` | `false` = acepta cualquier coche (para probar) |
| `buses` | modelos de autobús aceptados |
| `passengers` | `false` = sin pasajeros |
| `rider_min` / `rider_max` | pasajeros por parada |
| `rider_spot_m` | radio alrededor de la parada donde aparecen |
| `rider_board_m` | máx. metros del autobús a los que aparecen (si no, no llegan a subir) |
| `board_wait_extra` | segundos extra esperando a que suban todos |
| `show_debug_marks` | dibuja las paradas de la línea elegida como esferas con nombre |
| `gps_slot` | hueco del GPS (usa 2; el 0 es tu waypoint y el 1 las misiones) |
| `snap_to_road` | ajuste a carretera: por defecto `false` = la parada se queda donde la pones (ni al acercarte ni con Alt+P); cada línea puede forzar su propio valor |
| `road_search_radii` | anillos probados (m), de menor a mayor |
| `road_search_dirs` | direcciones probadas en cada anillo |
| `capture_radius` | metros máximos de Alt+G para dar con una parada real |
| `captured_line_name` | nombre por defecto de tu primera ruta |
| `selected_line` | línea inicial (si no hay rutas tuyas; normalmente se abre tu primera ruta) |
| `reputation_system` | `false` = apaga el sistema de reputación (pagos base, sin bonus) |
| `rating_max` / `rating_start` | estrellas máximas / estrellas con las que empiezas |
| `rating_gain_punctual` | estrellas por parada completada |
| `rating_gain_tips` | estrellas por cada pasajero que sube |
| `rating_loss_complaint` | estrellas por irte de una parada con gente subiendo |
| `rating_loss_missed_stop` | estrellas por terminar el turno con pasajeros perdidos |
| `rating_decay` | estrellas perdidas por cada pasajero que se queda en la acera |
| `unlocks` | rangos por estrellas: `name` y bonos (`bonus_pay`, `rider_pay`, `event_chance`) |

### Líneas y paradas (mismo archivo)

```luau
lines = {
    {
        id = "mi-linea",
        name = "Línea 4 · Mi barrio",
        stops = {
            { name = "Parada 1", x = 1772.4, y = -201.4, z = 8.7 },
            { name = "Parada 2", x = 1915.8, y = 574.8,  z = 3.5 },
        },
    },
},
```

### Conseguir coordenadas

1. **En el juego (lo más cómodo):** ponte en el sitio exacto de la parada y pulsa
   **Alt+P** sobre la parada seleccionada — o **Alt+G** para crear una nueva ahí.
2. **Del catálogo de POIs de VISE** (de donde salen las de ejemplo):
   `plugins/vise-menu/src/world_poi_catalog.hpp` en
   [letilav0/VISE](https://github.com/letilav0/VISE) — 2.757 lugares con nombre.
   **Ojo:** es el *centro* del lugar; si cae dentro de un edificio, corrígelo con Alt+P.
3. **De otros mods**: por ejemplo, la lista de puntos de *Ober Driver*
   (`lib/ober_drops_*.luau`) trae 1.372 puntos de recogida/entrega. **Están en
   decímetros**: divide entre 10 (`17368` → `1736.8`). Si los usas, la licencia es
   CC BY 4.0: crédito obligatorio *"Ober Driver by armaku"* con enlace a
   `https://github.com/armaku-mods/OberDriver`.

---

## Archivos de datos

Las rutas viven en `<runner>\scripts\.data\bus_lines.json` (lo crea y actualiza VISE):

| Clave | Qué guarda |
|---|---|
| `custom_routes` | tus rutas: id, nombre y paradas |
| `custom_seq` | contador para ids únicos (`ruta1`, `ruta2`…) |
| `line_renames` | nombres dados con Alt+C (por id de línea) |
| `stop_overrides` | posiciones corregidas con Alt+P en líneas fijas |
| `total_pay` | dinero ganado acumulado |
| `rating` | estrellas de reputación (1-5) y rango actual |

El formato antiguo (una sola ruta en la clave `captured`) **se migra solo** al cargar.

---

## Solución de problemas

**No se ve el HUD de creación**

1. Mira `<runner>\vise.log` y busca `HUD: disponible=`. Si es `false`, el overlay
   DX12 de VISE está apagado.
2. Causa conocida: si en el arranque aparece
   `Frame generation safe mode: VISE did not patch IDXGISwapChain…`, VISE desactiva
   su overlay para **no romper la generación de cuadros** (DLSS/FSR Frame Generation).
   Solución: añade `frame_gen_compat = off` en `vise.ini` (junto a
   `enable_overlay = true`) y reinicia el juego. El HUD se dibujará; a cambio se
   apaga la generación de cuadros.
3. También debe existir `enable_overlay = true` en `vise.ini` (por defecto, sí).

**No funciona la consola `~`** (en 1.0.2.1 no se abre): no la necesitas. Todo lo que
necesitas está en el HUD y en los mensajes en pantalla (`say()`). El diagnóstico
completo está en `<runner>\vise.log` — busca `[bus]` o `HUD:`.

**El HUD desaparece / los cambios no se aplican**: guardar el archivo dispara un hot
reload (~250 ms) que **cancela un turno activo** — vuelve a pulsar Alt+B.

**Alt+G dice `1:nada ×4`**: en 1.0.2.1 la búsqueda de objetos de parada suele fallar;
el mod guarda entonces **tu posición** (funciona igual).

**Validar sin abrir el juego** (necesita Python):

```powershell
python "%LOCALAPPDATA%\vodka\tools\vise-manage.py" validate `
    "scripts\bus_lines.luau" "scripts\lib\bus_routes.luau" --strict --check
```

Respuesta buena: `OK: 2 .luau file(s) checked (0 errors, 0 warnings)`.

---

## Estructura del proyecto

```
BusLines/
├── README.md            ← esto
├── install.ps1          ← instala en VODKA + runners hermanos (con .bak)
└── scripts/
    ├── bus_lines.luau       ← mod principal (lógica, HUD, teclas, pasajeros)
    └── lib/
        └── bus_routes.luau  ← Ajustes + líneas y coordenadas (fácil de editar)
```

### Detalles técnicos

- **Natives usados** (firma verificada contra el perfil de 1.0.2.1):
  `VISE::_START_GPS_ROUTE` `i32,u32,u32,v3,h->i32` · `VISE::_ADD_CASH` `u32,i64->i64` ·
  `VISE::_SHOW_OBJECTIVE` `str,i32->u32` · `VISE::_CLEAR_OBJECTIVE` `u32->b` ·
  `MAP::BLIP_ADD_FOR_COORDS` `u32,v3->i32` · `MAP::REMOVE_BLIP` `buf->` ·
  `PATH::_STOP_ROUTE_IN_GPS_SLOT` `i32->` · `PATH::IS_POINT_ON_ROAD` `v3->b` ·
  `PATH::GET_APPROX_HEIGHT_FOR_POINT` `f32,f32->f32` ·
  `PATH::_FIND_CLOSEST_NAVMESH_POINT` `v3,f32,i32->v3` ·
  `OBJECT::GET_CLOSEST_OBJECT_OF_TYPE` `v3,f32,u64,b,b->h` ·
  `ENTITY::GET_ENTITY_COORDS` `h,b->v3` · `ENTITY::GET_ENTITY_SPEED` `h->f32` ·
  `ENTITY::GET_ENTITY_MODEL` `h->u64` · `PLAYER::PLAYER_PED_ID` `->h` ·
  `PED::IS_PED_IN_ANY_VEHICLE` `h,b->b` · `PED::GET_VEHICLE_PED_IS_USING` `h,b->h`
- `vise.ui.on_hud` corre en el **hilo de render**: ahí solo se dibuja lo cacheado en
  `refresh_hud()` (el tick). No se llaman natives desde el callback.
- El HUD no usa natives de texto: dibuja con `vise.ui.draw_rect` / `draw_text`, así
  que no depende de idioma ni de fuentes del juego.

---


## Licencia y créditos

- Este mod: **MIT** — ver [LICENSE](LICENSE). Úsalo, cómbialo y publícalo libremente
  conservando los créditos.
- Coordinadas de ejemplo: catálogo de POIs de VISE
  ([shyncf-source/gta6-runtime-hashes](https://github.com/shyncf-source/gta6-runtime-hashes)).
- Receta de búsqueda de carretera/navmesh: `scripts/examples/ped_companions.luau` de VISE.
- Si copias la lista de paradas de Ober Driver: CC BY 4.0, créditos obligatorios.
- No incluyas archivos del juego: el mod solo lleva código y coordenadas.
