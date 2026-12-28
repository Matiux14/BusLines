-- ============================================================================
--  Bus Lines — líneas de autobús con paradas fijas (trabajo estilo bus driver)
--  Mod Luau para VISE · GTA VI 1.0.2.1 · runner VODKA / LarpCity / ReVIctory...
--
--  Cómo jugar:
--    1. Roba un autobús de la calle (o spawnea uno: menú VISE -> Vehicles ->
--       "bus2" / "coach" / "rentalbus" / "airbus").
--    2. Alt+B arranca el turno: el GPS te marca la parada.
--    3. Detente en la parada unos segundos: suben pasajeros, cobras y pasas a la
--       siguiente (los que subieron bajan en la parada siguiente).
--    4. Alt+B termina el turno. Alt+N cambia de línea (con el turno parado).
--    5. Alt+G guarda la parada de autobús real (refugio/cartel) que tengas más
--       cerca; se acumulan en la línea "Mis paradas".
--    6. Mientras CREAS la ruta (sin turno) hay un HUD fijo a la derecha con
--       la LISTA de paradas de tu ruta y sus distancias: las que ya tienes y
--       las nuevas que añades con Alt+G aparecen ahí (la nueva queda marcada
--       con ">"). Alt+↑/Alt+↓ elige parada, Alt+X la borra, Alt+E le cambia
--       el nombre (ciclo; no hay teclado en pantalla) y Alt+P la mueve a tu
--       posición (así se corrigen también paradas de líneas fijas). El HUD
--       solo se oculta al empezar el turno (Alt+B) — la ruta se guarda sola.
--       Alt+C cambia el nombre de la RUTA actual (ciclo de nombres, guardado).
--    7. Puedes tener varias rutas tuyas: Alt+A crea una nueva (y la
--       selecciona), Alt+Shift+A borra la seleccionada. Alt+G añade paradas a
--       la ruta elegida (si es una línea fija, salta solo a tu primera ruta).
--
--  Guarda el archivo y VISE lo recarga solo (hot reload), sin reiniciar.
--  Errores y avisos: mira vise.log junto al .exe del runner.
-- ============================================================================

local Routes = require("bus_routes")
local MenuBridge = require("menu_bridge")
local Debug = require("debug_draw")

-- Pasajeros: librería oficial de VISE para crear peds con higiene de streaming.
-- Si no está (otra versión del runner), el mod sigue igual pero sin pasajeros.
local ok_director, NpcDirector = pcall(require, "npc_director")
local cast: any = nil                        -- Director de npc_director (al empezar turno)
local drain_cast: any = nil                  -- director a limpiar cuando acaben de bajar
local riders: { [string]: string } = {}      -- ped -> "subiendo" | "a-bordo"
local boarding = 0                           -- cuántos están subiendo ahora mismo
local used_seats: { [number]: boolean } = {} -- asientos ya asignados en esta parada
local rider_seats: { [string]: number } = {} -- asiento asignado a cada pasajero
local rider_retry: { [string]: number } = {} -- veces que ha intentado volver a subir
local rider_out: { [string]: number } = {}   -- "bajando": s que faltan para soltarlo
local rider_force: { [string]: number } = {} -- veces que se le ha mandado bajar
local LEAVE_WAIT = 12.0                      -- s máx. esperando a que baje del bus
local boarding_stop = -1 -- parada en la que se abrió la cola (evita reabrirla)
local board_timer = 0.0                      -- sondeo de subida (cada 0.5 s)
local board_retry = 3.0                      -- cuenta atrás para re-mandar TASK_ENTER_VEHICLE
local BOARD_TIMEOUT = 20000                  -- ms que el ped intenta subir (antes 10 s: se pasaba)
local BOARD_MAX_TRY = 4                      -- reintentos de subida por pasajero

local WALLET = 0x96F2DE61           -- PATHSET_PLAYER_CURRENCY (cartera)
local COLOR_OBJECTIVE = 0x0490DEB3  -- rosa de misión del GPS
local STYLE_OBJECTIVE = 0x1857A152  -- estilo de blip de objetivo
local NO_ENTITY = string.rep("\0", 16)
local WORDS_EVERY = 1.0             -- segundos entre refrescos de la línea de objetivo
local WORDS_MS = 8000               -- ms de vida del texto (0 lo dejaría fijo para siempre)

local key_shift = MenuBridge.bind_key("B", { alt = true })
local key_line = MenuBridge.bind_key("N", { alt = true })
local key_capture = MenuBridge.bind_key("G", { alt = true })
-- Edición de la ruta (modo creación, sin turno).
local key_sel_up = MenuBridge.bind_key("UP", { alt = true })
local key_sel_down = MenuBridge.bind_key("DOWN", { alt = true })
local key_delete = MenuBridge.bind_key("X", { alt = true })
local key_move = MenuBridge.bind_key("P", { alt = true })
local key_rename = MenuBridge.bind_key("E", { alt = true })
local key_line_name = MenuBridge.bind_key("C", { alt = true })
local key_new_route = MenuBridge.bind_key("A", { alt = true })
local key_del_route = MenuBridge.bind_key("A", { alt = true, shift = true })

-- Paradas de autobús reales del juego (refugios y carteles), del catálogo de
-- props de VISE. Sus posiciones no están en ningún fichero: se encuentran en
-- el juego con OBJECT::GET_CLOSEST_OBJECT_OF_TYPE.
local BUS_STOP_MODELS = {
    "prop_am_busstop_02a",
    "prop_am_busstop_03a",
    "prop_am_busstop_04a",
    "prop_am_sign_busstop_02a",
}
local bus_stop_hashes: { string } = {}
for _, m in ipairs(BUS_STOP_MODELS) do
    bus_stop_hashes[#bus_stop_hashes + 1] = string.upper(vise.mm3_64(m))
end

type Stop = { name: string, x: number, y: number, z: number }
type Line = { id: string, name: string, stops: { Stop }, snap_to_road: boolean? }

-- Tus rutas (creadas con Alt+A y rellenas con Alt+G). Persisten en
-- .data/bus_lines.json (clave "custom_routes"); el formato antiguo con una
-- sola ruta (clave "captured") se migra automáticamente. Siempre existe al
-- menos una ruta propia.
local custom_routes: { Line } = {}

local function read_stops(raw: any): { Stop }
    local stops: { Stop } = {}
    if type(raw) == "table" then
        for _, c in ipairs(raw) do
            if type(c) == "table" and type(c.x) == "number" and type(c.y) == "number" and type(c.z) == "number" then
                stops[#stops + 1] = {
                    name = if type(c.name) == "string" then c.name else string.format("Parada %d", #stops + 1),
                    x = c.x,
                    y = c.y,
                    z = c.z,
                }
            end
        end
    end
    return stops
end

local raw_routes = vise.storage.get("custom_routes")
if type(raw_routes) == "table" then
    for _, r in ipairs(raw_routes) do
        if type(r) == "table" and type(r.id) == "string" and type(r.name) == "string" then
            custom_routes[#custom_routes + 1] = { id = r.id, name = r.name, stops = read_stops(r.stops) }
        end
    end
end
if #custom_routes == 0 then
    local default_name = if type(Routes.captured_line_name) == "string" and Routes.captured_line_name ~= ""
        then Routes.captured_line_name else "Mis paradas"
    custom_routes[1] = { id = "capturadas", name = default_name, stops = read_stops(vise.storage.get("captured")) }
end

local function save_custom_routes()
    vise.storage.set("custom_routes", custom_routes)
end

local custom_ids: { [string]: boolean } = {}
for _, r in ipairs(custom_routes) do
    custom_ids[r.id] = true
end

-- No mostrar dos veces una línea fija que también quedó guardada como ruta propia.
local function is_builtin_duplicate(route: Line): boolean
    for _, fixed in ipairs(Routes.lines) do
        if route.name == fixed.name and #route.stops == #fixed.stops then
            local matches = true
            for i, stop in ipairs(route.stops) do
                local fixed_stop = fixed.stops[i]
                if stop.name ~= fixed_stop.name
                    or math.abs(stop.x - fixed_stop.x) > 0.01
                    or math.abs(stop.y - fixed_stop.y) > 0.01
                    or math.abs(stop.z - fixed_stop.z) > 0.01 then
                    matches = false
                    break
                end
            end
            if matches then
                return true
            end
        end
    end
    return false
end

-- ¿Es una ruta propia (editable)? Las cuatro líneas del fichero son fijas.
local function is_custom(l: Line): boolean
    return custom_ids[l.id] == true
end

-- Contador para ids únicos de rutas nuevas ("ruta1", "ruta2", ...).
local raw_seq = vise.storage.get("custom_seq")
local next_seq: number = if type(raw_seq) == "number" then raw_seq else 0

-- Líneas del fichero + tus rutas (siempre en este orden).
local all_lines: { Line } = {}
for _, l in ipairs(Routes.lines) do
    all_lines[#all_lines + 1] = l
end
for _, r in ipairs(custom_routes) do
    if not is_builtin_duplicate(r) then
        all_lines[#all_lines + 1] = r
    end
end

-- Posiciones corregidas con Alt+P en líneas FIJAS (las tuyas se guardan solas
-- en custom_routes). Las líneas del fichero no se modifican en el almacén, así
-- que sus movimientos van aquí, por id de línea y número de parada.
local stop_overrides: { [string]: any } = {}
local raw_ov = vise.storage.get("stop_overrides")
if type(raw_ov) == "table" then
    for k, v in pairs(raw_ov) do
        if type(k) == "string" and type(v) == "table" then
            stop_overrides[k] = v
        end
    end
end
for _, l in ipairs(all_lines) do
    if not is_custom(l) then
        local list = stop_overrides[l.id]
        if type(list) == "table" then
            for _, o in ipairs(list) do
                local i = if type(o.i) == "number" then o.i else 0
                local s = l.stops[i]
                if s ~= nil and type(o.x) == "number" and type(o.y) == "number" and type(o.z) == "number" then
                    s.x, s.y, s.z = o.x, o.y, o.z
                end
            end
        end
    end
end

-- Nombres de ruta guardados por id (Alt+C). El nombre original de cada línea
-- se conserva para poder volver a él al completar el ciclo.
local raw_renames = vise.storage.get("line_renames")
local renames: { [string]: string } = {}
if type(raw_renames) == "table" then
    for k, v in pairs(raw_renames) do
        if type(k) == "string" and type(v) == "string" then
            renames[k] = v
        end
    end
end
local orig_names: { [string]: string } = {}
for _, l in ipairs(all_lines) do
    orig_names[l.id] = l.name
    local r = renames[l.id]
    if type(r) == "string" and r ~= "" then
        l.name = r
    end
end

-- ---------------------------------------------------------------- estado ---
local phase = "off" -- "off" | "drive" | "dwell"
-- Línea inicial: tu primera ruta propia (así la creación muestra tu lista de
-- paradas desde el principio); si no hubiera, la que indique la configuración.
local line_i = 1
do
    local found = false
    for i, l in ipairs(all_lines) do
        if is_custom(l) then
            line_i = i
            found = true
            break
        end
    end
    if not found then
        line_i = math.max(1, math.min(Routes.selected_line or 1, #all_lines))
    end
end
local stop_i = 1
local dwell_s = 0.0
local words_in = 0.0
local blip: number? = nil
local words_id: number? = nil
local total_pay = 0 -- $ ganados de todos los turnos (persistente)
local turn_pay = 0  -- $ ganados en este turno
local pending_restore = false

-- ------------------------------------------------------- reputación --------
-- Estrellas que suben con puntualidad y propinas y bajan si dejas pasajeros.
-- Persisten en vise.storage ("rating"); session_stats es la hoja de vida del
-- turno actual (se reinicia al empezar turno).
local stored_rating = vise.storage.get("rating")
local reputation = if type(stored_rating) == "number" then stored_rating
    else (if type(Routes.rating_start) == "number" then Routes.rating_start else 3.0)
local current_rank = "Novato"
local current_unlock: any = nil -- tabla `unlocks` del rango actual (event_chance…)
local complained_this_stop = false -- ya se descontó la queja al salir de esta parada
local session_stats = {
    stops_completed = 0,
    passengers_delivered = 0,
    passengers_missed = 0,
    tips_received = 0,
    complaints = 0,
    total_earned = 0,
}

-- Modo creación (HUD): se copia en cada tick porque vise.ui.on_hud corre en el
-- hilo de render y ahí no se pueden llamar a natives (solo se dibuja).
local sel_i = 1 -- parada seleccionada de la línea actual
local hud_on = false
local hud_line = ""
local hud_route_i, hud_route_n = 1, 0
local hud_sel = 1
local hud_rows: { { name: string, x: number, y: number, z: number } } = {}
local hud_px, hud_py, hud_pz = 0.0, 0.0, 0.0
-- Diagnóstico del HUD: on_hud corre en el hilo de render y quizá no pueda
-- escribir el log; estos contadores se leen desde el tick (que sí puede).
local hud_frames = 0 -- veces que on_hud se ha llamado
local hud_drawn = 0  -- veces que ha dibujado de verdad
local hud_probe_a = false
local hud_probe_b = false

-- Ajuste a carretera: se comprueba al ACERCARSE a cada parada, no al empezar el
-- turno. El juego solo tiene cargados los caminos cerca del jugador: comprobar
-- todas las paradas de golpe daba 40/40 llamadas correctas pero todas en falso.
-- Se reintenta en cada umbral de SNAP_AT hasta dar con la carretera.
local snap_tried: { [Stop]: number } = {}
local SNAP_AT = { 300.0, 150.0, 75.0 } -- metros a los que se intenta

-- hashes 64 bits de los autobuses permitidos (vise.mm3_64 no es un native)
local allowed: { [string]: boolean } = {}
for _, m in ipairs(Routes.buses) do
    allowed[string.upper(vise.mm3_64(m))] = true
end

local stored = vise.storage.get("total_pay")
if type(stored) == "number" then
    total_pay = stored
end

-- ------------------------------------------------------------- utilidades ---
local function log(s: string)
    vise.log("[bus] " .. s)
end

local function line(): Line
    return all_lines[line_i]
end

local function stop(): Stop
    return line().stops[stop_i]
end

local function say(text: string)
    if not vise.native.available() then
        return
    end
    if words_id ~= nil then
        pcall(vise.native.call, "VISE::_CLEAR_OBJECTIVE", "u32->b", words_id)
        words_id = nil
    end
    local ok, id = pcall(vise.native.call, "VISE::_SHOW_OBJECTIVE", "str,i32->u32", text, WORDS_MS)
    if ok and type(id) == "number" and id ~= 0 then
        words_id = id
    end
end

local function clear_words()
    if words_id ~= nil and vise.native.available() then
        pcall(vise.native.call, "VISE::_CLEAR_OBJECTIVE", "u32->b", words_id)
    end
    words_id = nil
end

local function rep_enabled(): boolean
    return Routes.reputation_system ~= false
end

local function rep_max(): number
    local m = Routes.rating_max
    return if type(m) == "number" and m > 0 then m else 5.0
end

-- Rango alcanzado con las estrellas actuales: el unlock más alto cumplido de
-- la tabla `unlocks` de bus_routes.luau (Novato · Conductor · Profesional ·
-- Experto · Leyenda).
local function refresh_rank(): string
    local best = "Novato"
    local best_unlock: any = nil
    local best_req = -math.huge
    local unlocks = Routes.unlocks
    if type(unlocks) == "table" then
        for req, data in pairs(unlocks) do
            if type(req) == "number" and type(data) == "table"
                and reputation >= req and req > best_req then
                best_req = req
                best_unlock = data
                if type(data.name) == "string" then
                    best = data.name
                end
            end
        end
    end
    current_rank = best
    current_unlock = best_unlock
    return best
end

-- Bonos de pago del rango: bonus_pay y rider_pay del mejor unlock cumplido.
local function rank_bonuses(): (number, number)
    local pay_b, rider_b = 0, 0
    local unlocks = Routes.unlocks
    if type(unlocks) == "table" then
        for req, data in pairs(unlocks) do
            if type(req) == "number" and type(data) == "table" and reputation >= req then
                if type(data.bonus_pay) == "number" and data.bonus_pay > pay_b then
                    pay_b = data.bonus_pay
                end
                if type(data.rider_pay) == "number" and data.rider_pay > rider_b then
                    rider_b = data.rider_pay
                end
            end
        end
    end
    return pay_b, rider_b
end

-- "★★★☆☆" para los mensajes y el HUD.
local function rep_stars(): string
    local full = math.floor(reputation + 0.5)
    local out: { string } = {}
    for i = 1, math.floor(rep_max()) do
        out[i] = if i <= full then "★" else "☆"
    end
    return table.concat(out)
end

-- Función para actualizar reputación: recorta al rango, guarda, recalcula el
-- rango y devuelve el pago final con los bonos del rango aplicados. Feedback
-- (`say`) solo al cambiar de rango; cada cambio queda en vise.log.
local function updateReputation(change: number, reason: string): (number, number)
    if not rep_enabled() then
        return Routes.pay_per_stop or 75, Routes.rider_pay or 15
    end
    local bonus, bonus_rider = rank_bonuses()
    local final_pay = (Routes.pay_per_stop or 75) + bonus
    local final_rider = (Routes.rider_pay or 15) + bonus_rider
    if change == 0 then
        return final_pay, final_rider
    end
    local rank_before = current_rank
    reputation = math.clamp(reputation + change, 0.0, rep_max())
    vise.storage.set("rating", reputation)
    local rank = refresh_rank()
    bonus, bonus_rider = rank_bonuses()
    final_pay = (Routes.pay_per_stop or 75) + bonus
    final_rider = (Routes.rider_pay or 15) + bonus_rider
    log(string.format("reputación %+.2f → %.2f · %s · %s · %s",
        change, reputation, rep_stars(), rank, reason))
    if rank ~= rank_before then
        say(string.format("⭐ Nuevo rango: %s · %s", rank, rep_stars()))
    end
    return final_pay, final_rider
end

-- Llamada al finalizar parada: estadísticas + reputación + pago con bono.
local function onStopComplete(): (number, number)
    session_stats.stops_completed += 1
    return updateReputation(Routes.rating_gain_punctual or 0.1, "parada_ok")
end

-- Sales de una parada con gente aún subiendo: una queja por parada y
-- decaimiento por cada pasajero que se queda en la acera.
local function complain_if_leaving()
    if not rep_enabled() or complained_this_stop or boarding <= 0 then
        return
    end
    complained_this_stop = true
    session_stats.passengers_missed += boarding
    session_stats.complaints += 1
    updateReputation(-(Routes.rating_loss_complaint or 0.1), "queja")
    local decay = Routes.rating_decay or 0.0
    if decay > 0 then
        updateReputation(-decay * boarding, "pasajeros_dejados")
    end
end

refresh_rank() -- rango inicial con las estrellas cargadas

local function drop_blip()
    if blip == nil then
        return
    end
    if vise.native.available() then
        local b = buffer.create(4)
        buffer.writei32(b, 0, blip :: number)
        pcall(vise.native.call, "MAP::REMOVE_BLIP", "buf->", b)
    end
    blip = nil
end

local function mark(s: Stop)
    drop_blip()
    local ok, id = pcall(vise.native.call, "MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32",
        STYLE_OBJECTIVE, s.x, s.y, s.z)
    if ok and type(id) == "number" and id ~= 0 then
        blip = id
    end
end

local function route_to(s: Stop)
    pcall(vise.native.call, "VISE::_START_GPS_ROUTE", "i32,u32,u32,v3,h->i32",
        Routes.gps_slot or 2, COLOR_OBJECTIVE, 0, s.x, s.y, s.z, NO_ENTITY)
end

local function stop_route()
    if vise.native.available() then
        pcall(vise.native.call, "PATH::_STOP_ROUTE_IN_GPS_SLOT", "i32->", Routes.gps_slot or 2)
    end
end

-- Devuelve el vehículo del jugador, o nil si va a pie o el native falla.
local function my_vehicle(): any
    local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok or not vise.native.handle_valid(ped) then
        return nil
    end
    local ok2, inside = pcall(vise.native.call, "PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false)
    if not ok2 or not inside then
        return nil
    end
    local ok3, veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if not ok3 or not vise.native.handle_valid(veh) then
        return nil
    end
    return veh
end

-- Modelo (hash 64 bits en texto) del vehículo.
local function model_of(veh: any): string?
    local ok, m = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if not ok then
        return nil
    end
    if type(m) == "string" then
        return string.upper(m)
    end
    if type(m) == "number" then
        return string.upper(string.format("0x%016X", math.floor(m)))
    end
    return nil
end

-- Lleva una parada a la carretera más cercana si no está ya sobre una calle.
-- Usa PATH::IS_POINT_ON_ROAD (firma verificada v3->b) con búsqueda en anillos,
-- igual que el ejemplo oficial scripts/examples/ped_companions.luau.
local function snap_stop(s: Stop): boolean
    if Routes.snap_to_road == false then
        return false -- ajuste desactivado: la parada se queda donde la pusiste
    end
    local ok0, on = pcall(vise.native.call, "PATH::IS_POINT_ON_ROAD", "v3->b", s.x, s.y, s.z)
    if ok0 and on then
        return false -- ya está en la calle
    end
    local radii = Routes.road_search_radii or { 10.0, 22.0, 38.0, 60.0, 90.0 }
    local dirs = Routes.road_search_dirs or 8
    local step = (math.pi * 2.0) / dirs
    local tried, ok_calls = 0, 0
    for _, r in ipairs(radii) do
        for i = 0, dirs - 1 do
            local a = i * step
            local cx = s.x + math.cos(a) * r
            local cy = s.y + math.sin(a) * r
            local okh, z = pcall(vise.native.call, "PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", cx, cy)
            local cz = if okh and type(z) == "number" and z > -100.0 and z < 2000.0 then z else s.z
            local okr, is_on = pcall(vise.native.call, "PATH::IS_POINT_ON_ROAD", "v3->b", cx, cy, cz)
            tried += 1
            if okr then
                ok_calls += 1
                if is_on then
                    log(string.format("parada '%s' movida %.0f m a la carretera (%.1f, %.1f, %.1f)",
                        s.name, r, cx, cy, cz))
                    s.x, s.y, s.z = cx, cy, cz
                    return true
                end
            end
        end
    end
    -- Respaldo: punto de navmesh más cercano (devuelve el valor, sin punteros de
    -- salida, así funciona desde Luau). Firma verificada v3,f32,i32->v3.
    local ok_nav, nx, ny, nz = pcall(vise.native.call, "PATH::_FIND_CLOSEST_NAVMESH_POINT",
        "v3,f32,i32->v3", s.x, s.y, s.z, 90.0, 0)
    if ok_nav and type(nx) == "number"
        and (math.abs(nx) > 0.01 or math.abs(ny) > 0.01 or math.abs(nz) > 0.01) then
        log(string.format("parada '%s' movida %.0f m al navmesh (%.1f, %.1f, %.1f)",
            s.name, math.sqrt((nx - s.x) ^ 2 + (ny - s.y) ^ 2), nx, ny, nz))
        s.x, s.y, s.z = nx, ny, nz + 0.5
        return true
    end

    -- Diagnóstico: ¿el native dice "en carretera" en tu propia posición?
    --   en-tu-posición=true  -> la firma va bien; el fallo era tener los caminos
    --                           sin cargar (por eso ahora se comprueba al llegar)
    --   en-tu-posición=false -> la firma/v3 empaquetado está mal
    local here = "n/d"
    local ok_p, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if ok_p and vise.native.handle_valid(ped) then
        local ok_c, hx, hy, hz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
        if ok_c then
            local ok_h, on_h = pcall(vise.native.call, "PATH::IS_POINT_ON_ROAD", "v3->b", hx, hy, hz)
            here = if ok_h then tostring(on_h) else "fallo"
        end
    end
    log(string.format("diagnóstico '%s': en-tu-posición=%s · inicial=%s · anillos %d/%d correctas",
        s.name, here, tostring(ok0 and on), ok_calls, tried))
    log(string.format("parada '%s': sin carretera a menos de %d m; se queda donde estaba",
        s.name, math.floor(radii[#radii])))
    return false
end

-- Busca la parada de autobús real (refugio/cartel) más cerca y la guarda.
-- Las posiciones de las paradas no están en ningún fichero de datos: aquí se
-- encuentran en el juego con OBJECT::GET_CLOSEST_OBJECT_OF_TYPE.
local function capture_stop()
    -- Las paradas van a la ruta seleccionada si es tuya. Si estás en una línea
    -- fija, se salta automáticamente a tu primera ruta (o avisa, si hay turno).
    local l = line()
    if not is_custom(l) then
        if phase ~= "off" then
            say("Estás en una línea fija · no se añaden paradas aquí")
            return
        end
        for i, x in ipairs(all_lines) do
            if is_custom(x) then
                line_i = i
                stop_i = 1
                sel_i = 1
                l = x
                break
            end
        end
        say("Línea fija · paradas a '" .. l.name .. "'")
        log("Alt+G en línea fija · se usa la ruta '" .. l.name .. "'")
    end
    local ok_ped, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_ped or not vise.native.handle_valid(ped) then
        say("No se pudo leer tu posición")
        return
    end
    local ok_c, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_c then
        say("No se pudo leer tu posición")
        return
    end

    local radius = Routes.capture_radius or 60.0
    local found = false
    local best_d = radius
    local bx, by, bz = 0.0, 0.0, 0.0
    -- Diagnóstico: qué vio cada modelo (para saber si el native falla o si el
    -- refugio de la foto es otro modelo).
    local report = {}
    for i, h in ipairs(bus_stop_hashes) do
        local ok, obj = pcall(vise.native.call, "OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,b,b->h",
            px, py, pz, radius, h, false, false)
        if not ok then
            report[#report + 1] = string.format("%d:native falla (%s)", i, tostring(obj))
        elseif not vise.native.handle_valid(obj) then
            report[#report + 1] = string.format("%d:nada", i)
        else
            local oko, ox, oy, oz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", obj, true)
            if oko then
                local dx, dy, dz = ox - px, oy - py, oz - pz
                local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                report[#report + 1] = string.format("%d:objeto a %.0f m", i, d)
                if d < best_d then
                    best_d = d
                    bx, by, bz = ox, oy, oz
                    found = true
                end
            else
                report[#report + 1] = string.format("%d:coords fallan", i)
            end
        end
    end
    log("Alt+G · búsqueda de parada: " .. table.concat(report, " · "))

    local via = "objeto"
    if not found then
        -- Respaldo: tu posición. Si estás parado en una parada real, el punto
        -- donde está el autobús es exactamente donde debe parar la línea
        -- (luego snap_to_road lo lleva al carril).
        bx, by, bz = px, py, pz
        via = "tu posición"
        log(string.format("Alt+G · sin objeto de parada; se guarda tu posición (%.1f, %.1f, %.1f)", bx, by, bz))
    end

    -- ¿Ya estaba capturada en esta ruta? (15 m de tolerancia)
    for i, c in ipairs(l.stops) do
        local dx, dy, dz = c.x - bx, c.y - by, c.z - bz
        if math.sqrt(dx * dx + dy * dy + dz * dz) < 15.0 then
            say(string.format("Esa parada ya está en la ruta (#%d · %s)", i, c.name))
            return
        end
    end

    l.stops[#l.stops + 1] = {
        name = string.format("Parada %d", #l.stops + 1),
        x = bx,
        y = by,
        z = bz,
    }
    save_custom_routes()
    sel_i = #l.stops -- la recién capturada queda seleccionada en el HUD
    say(string.format("Parada #%d en '%s' · %s · (%.1f, %.1f, %.1f)", #l.stops, l.name, via, bx, by, bz))
    log(string.format("capturada parada #%d por %s en (%.1f, %.1f, %.1f) — ruta '%s'",
        #l.stops, via, bx, by, bz, l.name))
end

-- ------------------------------------------------- edición de la ruta -------
-- Nombres asignables a una parada: 1.0.2.1 no expone el teclado en pantalla,
-- así que Alt+E recorre esta lista. El nombre por defecto ("Parada N") cierra
-- el ciclo.
local NAME_PRESETS = {
    "Playa", "Hotel", "Centro", "Mercado", "Aeropuerto", "Estación", "Plaza",
    "Puerto", "Discoteca", "Restaurante", "Hospital", "Universidad", "Muelle",
    "Barrio",
}

-- Parada seleccionada; solo se edita en tus rutas (no en las fijas) y sin turno.
local function edit_target(): (Stop?, string?)
    if phase ~= "off" then
        return nil, "Termina el turno antes de editar paradas (Alt+B)"
    end
    if not is_custom(line()) then
        return nil, "Esta línea es fija · edita tus rutas (Alt+N o Alt+A)"
    end
    local s = line().stops[sel_i]
    if s == nil then
        return nil, "No hay parada seleccionada"
    end
    return s, nil
end

local function delete_selected_stop()
    local s, err = edit_target()
    if s == nil then
        say(err :: string)
        return
    end
    local l = line()
    local removed_i = sel_i
    local removed_name = s.name
    table.remove(l.stops, sel_i)
    -- Los nombres por defecto se renumeran para que no se salten números.
    for i, st in ipairs(l.stops) do
        if string.match(st.name, "^Parada %d+$") then
            st.name = string.format("Parada %d", i)
        end
    end
    sel_i = math.max(1, math.min(sel_i, #l.stops))
    save_custom_routes()
    say(string.format("Borrada '%s' · quedan %d paradas", removed_name, #l.stops))
    log(string.format("borrada parada #%d ('%s') — quedan %d en '%s'",
        removed_i, removed_name, #l.stops, l.name))
end

-- Mueve la parada seleccionada a tu posición (Alt+P). Vale también para las
-- líneas fijas: ahí la corrección se guarda en stop_overrides, porque las
-- líneas del fichero no se tocan en el almacén.
local function move_selected_stop()
    if phase ~= "off" then
        say("Termina el turno antes de mover paradas (Alt+B)")
        return
    end
    local l = line()
    local s = l.stops[sel_i]
    if s == nil then
        say("No hay parada seleccionada")
        return
    end
    local ok_ped, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_ped or not vise.native.handle_valid(ped) then
        say("No se pudo leer tu posición")
        return
    end
    local ok_c, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok_c then
        say("No se pudo leer tu posición")
        return
    end
    local old_x, old_y, old_z = s.x, s.y, s.z
    s.x, s.y, s.z = px, py, pz
    -- Solo la corrige a la calle si el ajuste está activo; si no, se queda tal
    -- cual la has puesto.
    if Routes.snap_to_road ~= false and line().snap_to_road ~= false then
        snap_stop(s)
    end
    if is_custom(l) then
        save_custom_routes()
    else
        local list = stop_overrides[l.id]
        if type(list) ~= "table" then
            list = {}
            stop_overrides[l.id] = list
        end
        local updated = false
        for _, o in ipairs(list) do
            if o.i == sel_i then
                o.x, o.y, o.z = s.x, s.y, s.z
                updated = true
                break
            end
        end
        if not updated then
            list[#list + 1] = { i = sel_i, x = s.x, y = s.y, z = s.z }
        end
        vise.storage.set("stop_overrides", stop_overrides)
    end
    say(string.format("Parada #%d '%s' movida a (%.1f, %.1f, %.1f)", sel_i, s.name, s.x, s.y, s.z))
    log(string.format("parada #%d ('%s') movida de (%.1f, %.1f, %.1f) a (%.1f, %.1f, %.1f) — línea '%s'%s",
        sel_i, s.name, old_x, old_y, old_z, s.x, s.y, s.z, l.name,
        if is_custom(l) then "" else " (corrección guardada)"))
end

local function rename_selected_stop()
    local s, err = edit_target()
    if s == nil then
        say(err :: string)
        return
    end
    local cur = 0 -- 0 = nombre por defecto "Parada N"
    if not string.match(s.name, "^Parada %d+$") then
        for i, p in ipairs(NAME_PRESETS) do
            if s.name == p then
                cur = i
                break
            end
        end
    end
    local nxt = (cur + 1) % (#NAME_PRESETS + 1)
    s.name = if nxt == 0 then string.format("Parada %d", sel_i) else NAME_PRESETS[nxt]
    save_custom_routes()
    say(string.format("Parada #%d · nombre: %s", sel_i, s.name))
    log(string.format("parada #%d renombrada a '%s'", sel_i, s.name))
end

-- Nombres de la RUTA (Alt+C): ciclo de nombres persistidos por id; el nombre
-- original de la línea cierra el ciclo para poder volver a él.
local ROUTE_NAMES = {
    "Costera", "Centro", "Playa", "Aeropuerto", "Comercial", "Nocturna",
    "Turística", "Circuito", "Express", "Local", "Mi línea",
}

local function rename_line()
    local l = line()
    if phase ~= "off" then
        say("Termina el turno antes de renombrar la ruta (Alt+B)")
        return
    end
    local states: { string } = { orig_names[l.id] or l.name }
    for _, n in ipairs(ROUTE_NAMES) do
        states[#states + 1] = n
    end
    local cur = 1
    for i, n in ipairs(states) do
        if l.name == n then
            cur = i
            break
        end
    end
    l.name = states[cur % #states + 1]
    renames[l.id] = l.name
    vise.storage.set("line_renames", renames)
    say("Nombre de ruta: " .. l.name)
    log(string.format("ruta '%s' renombrada a '%s'", l.id, l.name))
end

-- ------------------------------------------------- tus rutas ---------------
-- Alt+A crea una ruta nueva y la selecciona; Alt+Shift+A borra la ruta
-- seleccionada (solo si es tuya y no es la última). Todo se guarda en bloque.
local function create_route()
    if phase ~= "off" then
        say("Termina el turno antes de crear rutas (Alt+B)")
        return
    end
    next_seq += 1
    vise.storage.set("custom_seq", next_seq)
    local r: Line = {
        id = string.format("ruta%d", next_seq),
        name = string.format("Ruta %d", next_seq),
        stops = {},
    }
    custom_routes[#custom_routes + 1] = r
    custom_ids[r.id] = true
    all_lines[#all_lines + 1] = r
    orig_names[r.id] = r.name
    save_custom_routes()
    for i, x in ipairs(all_lines) do
        if x.id == r.id then
            line_i = i
            break
        end
    end
    stop_i = 1
    sel_i = 1
    say("Ruta creada: " .. r.name .. " · Alt+G añade paradas")
    log(string.format("ruta creada: '%s' (%s) — %d rutas tuyas", r.name, r.id, #custom_routes))
end

local function delete_route()
    if phase ~= "off" then
        say("Termina el turno antes de borrar rutas (Alt+B)")
        return
    end
    local l = line()
    if not is_custom(l) then
        say("Esa línea es fija · no se puede borrar")
        return
    end
    if #custom_routes <= 1 then
        say("Siempre debe quedar una ruta tuya")
        return
    end
    local removed_stops = #l.stops
    for i, x in ipairs(all_lines) do
        if x.id == l.id then
            table.remove(all_lines, i)
            if line_i > i then
                line_i -= 1
            end
            break
        end
    end
    for i, x in ipairs(custom_routes) do
        if x.id == l.id then
            table.remove(custom_routes, i)
            break
        end
    end
    custom_ids[l.id] = nil
    renames[l.id] = nil
    vise.storage.set("line_renames", renames)
    save_custom_routes()
    line_i = math.max(1, math.min(line_i, #all_lines))
    stop_i = 1
    sel_i = 1
    say(string.format("Ruta '%s' borrada (%d paradas)", l.name, removed_stops))
    log(string.format("ruta borrada: '%s' (%s) — quedan %d tuyas", l.name, l.id, #custom_routes))
end

-- ---------------------------------------------------------- pasajeros ------
-- Diagnóstico de asientos: una sola vez por sesión, para ver qué asiento
-- ocupa el jugador y si el native miente sobre los asientos.
local seat_probe_done = false

-- ¿Está vacío un asiento? Se mira QUIÉN hay en él, no el "is free": en este
-- build IS_VEHICLE_SEAT_FREE ha devuelto true para el asiento ocupado por el
-- jugador, y el pasajero intentaba subir donde va el conductor → GTA te echaba
-- a ti del autobús.
local function seat_is_free(bus: any, seat: number): boolean
    local ok, occ = pcall(vise.native.call, "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", bus, seat)
    if ok then
        return not vise.native.handle_valid(occ)
    end
    -- Respaldo si la firma no está disponible en este build.
    local ok2, free = pcall(vise.native.call, "VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", bus, seat)
    return ok2 and free == true
end

-- Asiento libre del autobús (0 en adelante; el del conductor queda excluido).
local function free_seat(bus: any): number?
    local okm, maxp = pcall(vise.native.call, "VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS", "h->i32", bus)
    if not okm or type(maxp) ~= "number" or maxp < 1 then
        return nil
    end
    if not seat_probe_done then
        seat_probe_done = true
        local okp, me = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
        local okd, drv = pcall(vise.native.call, "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", bus, -1)
        local ok0, s0 = pcall(vise.native.call, "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", bus, 0)
        local okf, free0 = pcall(vise.native.call, "VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", bus, 0)
        log(string.format(
            "asientos: maxp=%d · conductor(-1)=%s · asiento0=%s · libre0=%s · yo=%s",
            maxp,
            if okd then tostring(drv) else "err",
            if ok0 then tostring(s0) else "err",
            if okf then tostring(free0) else "err",
            if okp then tostring(me) else "err"))
    end
    for seat = 0, math.min(maxp, 20) - 1 do
        if not used_seats[seat] and seat_is_free(bus, seat) then
            return seat
        end
    end
    return nil
end

-- Suelta al pasajero al mundo, pero NUNCA mientras siga dentro de un vehículo:
-- soltarlo ahí es lo que lo ambientaliza y el ped acaba yéndose a por el
-- volante (te saca a ti del autobús). Si aún está dentro, se le vuelve a
-- mandar bajar y se devuelve false para que el llamante espere.
local function release_rider(ped: string): boolean
    local ok_i, in_veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if ok_i and vise.native.handle_valid(in_veh) then
        pcall(vise.native.call, "TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->",
            ped, in_veh, 0, NO_ENTITY, 0, 0)
        return false
    end
    pcall(vise.native.call, "TASK::CLEAR_PED_TASKS", "h,b,b->", ped, false, false)
    pcall(cast.release, cast, ped)
    return true
end

-- Último recurso para un pasajero que no consigue salir: se le saca del
-- autobús a la fuerza (tareas cortadas + 3,5 m al lado del vehículo).
local function force_out(ped: string, veh: any)
    pcall(vise.native.call, "TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
    local ok, ox, oy, oz = pcall(vise.native.call, "ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS",
        "h,f32,f32,f32->v3", veh, 0.0, 3.5, 0.0)
    if ok and type(ox) == "number" and type(oy) == "number" and type(oz) == "number" then
        pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS",
            "h,f32,f32,f32,b,b,b->", ped, ox, oy, oz, false, false, false)
    end
end

-- Los que iban a bordo bajan aquí. OJO: NO se devuelven al mundo en cuanto
-- se bajan: si lo haces con el pasajero aún DENTRO del autobús, el juego lo
-- ambientaliza y el ped va a por el volante → te saca a ti del autobús.
-- Se marcan "bajando" y tick_boarding los suelta cuando estén fuera.
local function disembark_all()
    if cast == nil then
        riders = {}
        boarding = 0
        rider_seats = {}
        rider_retry = {}
        rider_out = {}
        rider_force = {}
        return
    end
    if next(riders) ~= nil then
        local bus = my_vehicle()
        for ped in pairs(riders) do
            if bus ~= nil then
                local ok_l, err_l = pcall(vise.native.call, "TASK::TASK_LEAVE_VEHICLE",
                    "h,h,i32,h,u64,i32->", ped, bus, 0, NO_ENTITY, 0, 0)
                if not ok_l then
                    log(string.format("fallo al bajar al pasajero: %s", tostring(err_l)))
                end
            end
            riders[ped] = "bajando"
            rider_out[ped] = LEAVE_WAIT
            rider_force[ped] = 0
        end
    end
    boarding = 0
    rider_seats = {}
    rider_retry = {}
end

-- En cada parada: bajan los del tramo anterior y esperan unos nuevos para subir.
local function begin_boarding()
    if Routes.passengers == false or cast == nil then
        return
    end
    -- Re-llegada a la MISMA parada (maniobra, te fuiste y volviste…): no saques
    -- a los que ya están subidos ni repitas la cola. Los que están "bajando" no
    -- cuentan: no son gente esperando a subir.
    local hay_cola = false
    for _, st in pairs(riders) do
        if st ~= "bajando" then
            hay_cola = true
            break
        end
    end
    if boarding_stop == stop_i and hay_cola then
        log(string.format("parada '%s': re-llegada · se mantiene la gente a bordo", stop().name))
        return
    end
    boarding_stop = stop_i
    disembark_all()

    local s = stop()
    local bus = my_vehicle()
    if bus == nil then
        return
    end
    local models = Routes.rider_models or { "a_m_y_skater_01" }
    if #models == 0 then
        return
    end
    local lo = math.min(Routes.rider_min or 1, Routes.rider_max or 4)
    local hi = math.max(Routes.rider_min or 1, Routes.rider_max or 4)
    local n = math.random(lo, hi)

    used_seats = {}
    -- Posición del autobús: los que aparecen no deben quedar más lejos de lo
    -- que aguanta la espera (andar 15 m + subir se sale del tiempo de parada).
    local okc, bx, by = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", bus, true)
    local has_pos = okc and type(bx) == "number" and type(by) == "number"
    local max_board = Routes.rider_board_m or 7.0
    local spawned = 0
    for _ = 1, n do
        local seat = free_seat(bus)
        if seat == nil then
            break
        end
        used_seats[seat] = true
        spawned += 1
        boarding += 1
        local ang = math.random() * math.pi * 2.0
        local rad = 3.0 + math.random() * (Routes.rider_spot_m or 8.0)
        local px = s.x + math.cos(ang) * rad
        local py = s.y + math.sin(ang) * rad
        if has_pos then
            -- Más lejos del autobús que rider_board_m: lo acercamos.
            local ddx, ddy = px - bx, py - by
            local d0 = math.sqrt(ddx * ddx + ddy * ddy)
            if d0 > max_board then
                local k = max_board / d0
                px, py = bx + ddx * k, by + ddy * k
            end
        end
        -- Al navmesh: si el punto cae dentro de una valla, un muro o un seto,
        -- el ped sale pegado y NO se mueve ni un metro (le pasaba al asiento 0:
        -- se quedaba clavado a 7 m con el task mandado y sin poder caminar).
        local ok_nav, nx, ny = pcall(vise.native.call, "PATH::_FIND_CLOSEST_NAVMESH_POINT",
            "v3,f32,i32->v3", px, py, s.z, 12.0, 0)
        if ok_nav and type(nx) == "number" and type(ny) == "number"
            and (math.abs(nx) > 0.01 or math.abs(ny) > 0.01) then
            local ndx, ndy = nx - px, ny - py
            if math.sqrt(ndx * ndx + ndy * ndy) <= 12.0 then
                px, py = nx, ny
            end
        end
        local d_bus = 0.0
        if has_pos then
            local ddx, ddy = px - bx, py - by
            d_bus = math.sqrt(ddx * ddx + ddy * ddy)
        end
        local model = models[math.random(#models)]
        cast:spawn_async({
            model = model,
            x = px,
            y = py,
            z = s.z,
            heading = math.random() * 360.0,
            snap_ground = true,
            block_non_temp_events = true, -- que no se asusten y abandonen la cola
            mission_entity = true,
            behavior = "none",            -- esperan de pie en la parada
            timeout_ms = 7000,            -- streaming del modelo: por defecto solo da 3,5 s
            search_radius = 12.0,         -- dónde se busca al ped recién creado
        }, function(ped: string?, err: string?)
            if ped == nil then
                boarding = math.max(0, boarding - 1)
                used_seats[seat] = nil
                log(string.format("pasajero perdido en '%s': %s", s.name, tostring(err)))
                return
            end
            riders[ped] = "subiendo"
            rider_seats[ped] = seat
            rider_retry[ped] = 0
            log(string.format("pasajero aparecido en '%s' (asiento %d · %.0f m al autobús)",
                s.name, seat, d_bus))
            local ok_t, err_t = pcall(vise.native.call, "TASK::TASK_ENTER_VEHICLE",
                "h,h,i32,i32,f32,i32->", ped, bus, BOARD_TIMEOUT, seat, 1.0, 0)
            if not ok_t then
                log(string.format("fallo al mandar TASK_ENTER_VEHICLE en '%s': %s",
                    s.name, tostring(err_t)))
            end
        end)
    end
    if spawned > 0 then
        board_retry = 3.0 -- primer reintento de subida a los 3 s
        log(string.format("parada '%s': %d pasajeros esperan para subir", s.name, spawned))
    end
end

-- Cada 0.5 s: quién ya está dentro (cobra) y quién sigue fuera.
local function tick_boarding(dt: number)
    board_timer -= dt
    if board_timer > 0.0 then
        return
    end
    board_timer = 0.5
    if next(riders) == nil then
        return
    end
    board_retry -= 0.5
    local do_retry = board_retry <= 0.0
    if do_retry then
        board_retry = 3.0
    end
    local bus_now = my_vehicle()
    local _, bonus_rider = rank_bonuses()
    local pay = (Routes.rider_pay or 15) + bonus_rider
    for ped, state in pairs(riders) do
        if state == "subiendo" then
            -- Si el ped desapareció (streaming), lo quitamos de la cuenta.
            local ok_e, exists = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", ped)
            if ok_e and not exists then
                riders[ped] = nil
                rider_seats[ped] = nil
                rider_retry[ped] = nil
                boarding = math.max(0, boarding - 1)
            else
                local ok, in_veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
                if ok and vise.native.handle_valid(in_veh) then
                    if bus_now ~= nil and in_veh ~= bus_now then
                        -- Se ha subido a OTRO vehículo: no es pasajero nuestro.
                        riders[ped] = nil
                        rider_seats[ped] = nil
                        rider_retry[ped] = nil
                        boarding = math.max(0, boarding - 1)
                        log(string.format("pasajero subido a otro vehículo · se descuenta (%s)", tostring(in_veh)))
                    else
                        riders[ped] = "a-bordo"
                        boarding = math.max(0, boarding - 1)
                        turn_pay += pay
                        total_pay += pay
                        session_stats.passengers_delivered += 1
                        session_stats.tips_received += 1
                        session_stats.total_earned += pay
                        vise.storage.set("total_pay", total_pay)
                        updateReputation(Routes.rating_gain_tips or 0.05, "propina")
                        log(string.format("pasajero a bordo · +$%d (turno $%d · %s)",
                            pay, turn_pay, rep_stars()))
                    end
                elseif do_retry and bus_now ~= nil and rider_seats[ped] ~= nil
                    and (rider_retry[ped] or 0) < BOARD_MAX_TRY then
                    -- Nadie lo ha cogido: si lleva rato parado es que el task
                    -- caducó o falló (no llegaba al autobús). Se lo volvemos a
                    -- mandar desde donde esté; si va caminando, lo dejamos en paz.
                    local ok_s, spd = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED", "h->f32", ped)
                    if ok_s and type(spd) == "number" and spd < 0.4 then
                        rider_retry[ped] = (rider_retry[ped] or 0) + 1
                        -- 2 reintentos y ni un paso: está clavado en la
                        -- geometría (valla, seto, escalón). Lo movemos a 3 m
                        -- del autobús (al navmesh) y le volvemos a mandar.
                        if rider_retry[ped] >= 2 then
                            local ok_p0, px0, py0, pz0 = pcall(vise.native.call,
                                "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
                            local ok_b0, bx0, by0, bz0 = pcall(vise.native.call,
                                "ENTITY::GET_ENTITY_COORDS", "h,b->v3", bus_now, true)
                            if ok_p0 and ok_b0 and type(px0) == "number" and type(bx0) == "number"
                                and type(py0) == "number" and type(by0) == "number" then
                                local dx, dy = px0 - bx0, py0 - by0
                                local d0 = math.sqrt(dx * dx + dy * dy)
                                if d0 > 3.0 then
                                    local k = 3.0 / d0
                                    local tx, ty = bx0 + dx * k, by0 + dy * k
                                    local tz = if type(pz0) == "number" then pz0
                                        elseif type(bz0) == "number" then bz0 else 0.0
                                    local ok_nav, nx, ny, nz = pcall(vise.native.call,
                                        "PATH::_FIND_CLOSEST_NAVMESH_POINT",
                                        "v3,f32,i32->v3", tx, ty, tz, 12.0, 0)
                                    if ok_nav and type(nx) == "number" and type(ny) == "number" then
                                        tx, ty = nx, ny
                                        if type(nz) == "number" then
                                            tz = nz
                                        end
                                    end
                                    pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS",
                                        "h,f32,f32,f32,b,b,b->", ped, tx, ty, tz, false, false, false)
                                    log(string.format(
                                        "pasajero clavado · movido a 3 m del autobús (asiento %d)",
                                        rider_seats[ped] or -1))
                                end
                            end
                        end
                        pcall(vise.native.call, "TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->",
                            ped, bus_now, BOARD_TIMEOUT, rider_seats[ped], 1.0, 0)
                        local dd = -1.0
                        local ok_p, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS",
                            "h,b->v3", ped, true)
                        local ok_b, bx2, by2, bz2 = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS",
                            "h,b->v3", bus_now, true)
                        if ok_p and ok_b and type(px) == "number" and type(bx2) == "number"
                            and type(py) == "number" and type(by2) == "number"
                            and type(pz) == "number" and type(bz2) == "number" then
                            dd = math.sqrt((px - bx2) ^ 2 + (py - by2) ^ 2 + (pz - bz2) ^ 2)
                        end
                        log(string.format(
                            "pasajero parado sin subir · asiento %d · reintento %d/%d (%.0f m al autobús)",
                            rider_seats[ped] or -1, rider_retry[ped], BOARD_MAX_TRY, dd))
                    end
                end
            end
        elseif state == "a-bordo" then
            -- Vigila a los que ya están dentro: si se bajan solos, vuelven a subir
            -- (máx. 3 intentos; si no, se libera para no dejar fantasmas).
            local ok2, in2 = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
            if ok2 and vise.native.handle_valid(in2) then
                if bus_now == nil or in2 == bus_now then
                    rider_retry[ped] = 0 -- a bordo de nuestro autobús: todo bien
                else
                    -- Se fue a otro vehículo: fuera de la cuenta. OJO: si aún
                    -- está dentro de uno no se suelta (se manda bajar y se
                    -- espera) hasta que esté en el suelo.
                    rider_seats[ped] = nil
                    rider_retry[ped] = nil
                    if release_rider(ped) then
                        riders[ped] = nil
                        log(string.format("pasajero se fue a otro vehículo · liberado (%s)", tostring(in2)))
                    else
                        riders[ped] = "bajando"
                        rider_out[ped] = LEAVE_WAIT
                        rider_force[ped] = 0
                        log(string.format("pasajero en otro vehículo · se manda bajar (%s)", tostring(in2)))
                    end
                end
            elseif ok2 and bus_now ~= nil then
                -- Está en pie (se bajó solo): lo mandamos a subir otra vez.
                local seat = rider_seats[ped]
                local tries = (rider_retry[ped] or 0) + 1
                rider_retry[ped] = tries
                if seat ~= nil and tries <= 3 then
                    log(string.format("pasajero bajó solo · vuelve a subir %d/3 (asiento %d)",
                        tries, seat))
                    pcall(vise.native.call, "TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->",
                        ped, bus_now, BOARD_TIMEOUT, seat, 1.0, 0)
                else
                    if release_rider(ped) then
                        riders[ped] = nil
                        log("pasajero que no vuelve a subir · liberado")
                    else
                        riders[ped] = "bajando"
                        rider_out[ped] = LEAVE_WAIT
                        rider_force[ped] = 0
                        log("pasajero que no vuelve a subir · aún en un vehículo, se manda bajar")
                    end
                end
            end
        elseif state == "bajando" then
            -- Bajando del autobús: NO se suelta al mundo hasta que esté fuera
            -- del vehículo. Soltarlo aún dentro es lo que lo ambientaliza y lo
            -- manda a por el volante (te saca a ti del autobús).
            local left = (rider_out[ped] or 0.0) - 0.5
            rider_out[ped] = left
            local ok_i, in_veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
            local inside = ok_i and vise.native.handle_valid(in_veh)
            if not inside then
                release_rider(ped)
                riders[ped] = nil
                rider_out[ped] = nil
                rider_force[ped] = nil
                rider_seats[ped] = nil
                rider_retry[ped] = nil
                log("pasajero bajado · liberado")
            elseif left <= 0.0 then
                -- Tarda en salir: se le vuelve a mandar bajar (máx. 3 veces)
                -- y, si no consigue salir, fuera a la fuerza del autobús.
                local tries = (rider_force[ped] or 0) + 1
                rider_force[ped] = tries
                if tries <= 3 then
                    rider_out[ped] = LEAVE_WAIT
                    pcall(vise.native.call, "TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->",
                        ped, in_veh, 0, NO_ENTITY, 0, 0)
                    log(string.format("pasajero tarda en bajar · reintento %d/3", tries))
                else
                    force_out(ped, in_veh)
                    local ok2, in2 = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
                    if ok2 and vise.native.handle_valid(in2) then
                        rider_force[ped] = 0
                        rider_out[ped] = LEAVE_WAIT
                        log("pasajero sigue dentro del autobús · se sigue esperando")
                    else
                        release_rider(ped)
                        riders[ped] = nil
                        rider_out[ped] = nil
                        rider_force[ped] = nil
                        rider_seats[ped] = nil
                        rider_retry[ped] = nil
                        log("pasajero bajado a la fuerza · liberado")
                    end
                end
            end
        end
    end
end

-- Diagnóstico de modelos: ¿existen en el juego? (se comprueba una vez)
local model_check_done = false
local function check_rider_models()
    if model_check_done then
        return
    end
    model_check_done = true
    for _, m in ipairs(Routes.rider_models or {}) do
        local hash = if string.match(m, "^0x%x+$") ~= nil then m
            else string.upper(vise.mm3_64(string.lower(m)))
        local okv, valid = pcall(vise.native.call, "STREAMING::IS_MODEL_VALID", "u64->b", hash)
        local okp, isped = pcall(vise.native.call, "STREAMING::IS_MODEL_A_PED", "u64->b", hash)
        log(string.format("modelo %s: existe=%s · es_ped=%s", m,
            if okv then tostring(valid) else "error",
            if okp then tostring(isped) else "error"))
    end
end

local function finish(reason: string)
    if reason ~= nil and reason ~= "" then
        log("fin de turno · " .. reason) -- por qué se cortó (bajarte, cancelar…)
    end
    snap_tried = {}
    disembark_all()
    if cast ~= nil then
        -- Los que aún están bajando NO se sueltan aquí: se esperan a que salgan
        -- del autobús (lo hace tick_boarding) y solo entonces se limpia el
        -- director. Soltarlos ahora, dentro, es lo que los ambientaliza.
        if next(riders) ~= nil then
            drain_cast = cast
        else
            pcall(cast.cleanup, cast, "release")
        end
    end
    stop_route()
    drop_blip()
    clear_words()
    -- Reputación: cerrar el turno con pasajeros perdidos cuesta estrellas.
    if session_stats.passengers_missed > 0 then
        updateReputation(-(Routes.rating_loss_missed_stop or 0.2), "turno_con_perdidos")
        session_stats.passengers_missed = 0
    end
    phase = "off"
    if reason ~= nil and reason ~= "" then
        local text = reason
        if rep_enabled() then
            text = string.format("%s · ⭐ %s · %s", text, current_rank, rep_stars())
        end
        say(text)
    end
end

-- ----------------------------------------------------------- turno nuevo ---
local function mark_and_route()
    local s = stop()
    mark(s)
    route_to(s)
    say(string.format("%s · %s %s · parada %d/%d: %s",
        line().name, rep_stars(), current_rank, stop_i, #line().stops, s.name))
end

local function start_shift()
    local l = line()
    if l == nil or #l.stops == 0 then
        say("Esta línea no tiene paradas")
        return
    end
    local veh = my_vehicle()
    if veh == nil then
        say("Sube a un autobús para empezar el turno (Alt+B)")
        return
    end
    if Routes.require_bus then
        local m = model_of(veh)
        if m == nil or not allowed[m] then
            say("Este no es un autobús de la línea")
            return
        end
    end
    stop_i = 1
    dwell_s = 0.0
    words_in = 0.0
    turn_pay = 0
    complained_this_stop = false
    boarding_stop = -1
    session_stats = {
        stops_completed = 0,
        passengers_delivered = 0,
        passengers_missed = 0,
        tips_received = 0,
        complaints = 0,
        total_earned = 0,
    }
    phase = "drive"
    snap_tried = {}
    -- Pasajeros: crea el director de peds (una vez) y limpia restos del turno anterior.
    if Routes.passengers ~= false and ok_director then
        check_rider_models()
        if cast == nil then
            cast = NpcDirector.Director.new()
        else
            pcall(cast.cleanup, cast, "delete")
        end
        riders = {}
        boarding = 0
        used_seats = {}
        rider_seats = {}
        rider_retry = {}
    end
    mark_and_route()
    log(string.format("turno empezado: %s (%d paradas)", l.name, #l.stops))
end

-- Una parada hecha: pago, y a la siguiente o fin de línea.
local function arrive()
    local l = line()
    local s = stop()
    complain_if_leaving() -- si aún quedaba gente subiendo al salir
    local pay = onStopComplete() -- parada hecha: stats + reputación + bono de rango
    local ok, balance = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", WALLET, pay)
    if ok and type(balance) == "number" and balance >= 0 then
        turn_pay += pay
        total_pay += pay
        session_stats.total_earned += pay
        vise.storage.set("total_pay", total_pay)
        say(string.format("%s · +$%d (turno $%d, total $%d)", s.name, pay, turn_pay, total_pay))
    else
        say(s.name .. " · parada hecha (no se pudo acreditar)")
    end
    log(string.format("parada %d/%d hecha: %s · $%d con bono de rango", stop_i, #l.stops, s.name, pay))

    -- Evento de rango (unlock.event_chance, p. ej. Leyenda 0.25): propina extra
    -- aleatoria al completar la parada. Va en efectivo, igual que el pago normal.
    local ev = if type(current_unlock) == "table" and type(current_unlock.event_chance) == "number"
        then current_unlock.event_chance else 0.0
    if rep_enabled() and ev > 0 and math.random() < ev then
        local extra = pay
        local oko, bal = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", WALLET, extra)
        if oko and type(bal) == "number" and bal >= 0 then
            turn_pay += extra
            total_pay += extra
            session_stats.total_earned += extra
            session_stats.tips_received += 1
            vise.storage.set("total_pay", total_pay)
            say(string.format("🎉 ¡Evento! %s · propina extra +$%d (turno $%d)",
                s.name, extra, turn_pay))
            log(string.format("evento de rango (chance %.2f): +$%d en '%s'", ev, extra, s.name))
        end
    end

    if stop_i >= #l.stops then
        finish(string.format("Fin de línea · %s · $%d · %d paradas · %d pax",
            l.name, turn_pay, session_stats.stops_completed, session_stats.passengers_delivered))
        log(string.format("turno terminado: $%d", turn_pay))
        return
    end
    stop_i += 1
    dwell_s = 0.0
    words_in = 0.0
    phase = "drive"
    local next_stop = stop()
    mark(next_stop)
    route_to(next_stop)
    say(string.format("Parada %d/%d: %s", stop_i, #l.stops, next_stop.name))
end

-- ------------------------------------------------------------------ tick ----
-- Refresca los datos que dibuja el HUD de creación (solo Lua: nombres,
-- coordenadas y posición del jugador cacheada aquí, porque on_hud no puede
-- llamar a natives).
local function refresh_hud()
    hud_on = phase == "off" -- visible en toda la creación; se oculta al conducir
    if not hud_probe_a then
        hud_probe_a = true
        log(string.format("HUD: disponible=%s · creación=%s", tostring(vise.ui.available()), tostring(hud_on)))
    end
    if not hud_on then
        return
    end
    local l = line()
    if l == nil then
        hud_line = ""
        hud_rows = {}
        return
    end
    hud_line = l.name
    hud_route_i = line_i
    hud_route_n = #all_lines
    sel_i = math.max(1, math.min(sel_i, math.max(1, #l.stops)))
    if hud_frames > 0 and not hud_probe_b then
        hud_probe_b = true
        log(string.format("HUD: on_hud se ejecuta · frames=%d · dibujados=%d", hud_frames, hud_drawn))
    end
    hud_sel = sel_i
    local rows: { { name: string, x: number, y: number, z: number } } = {}
    for i, s in ipairs(l.stops) do
        rows[i] = { name = s.name, x = s.x, y = s.y, z = s.z }
    end
    hud_rows = rows
    if vise.native.available() then
        local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
        if ok and vise.native.handle_valid(ped) then
            local okc, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
            if okc then
                hud_px, hud_py, hud_pz = x, y, z
            end
        end
    end
end

vise.on_tick(function(dt: number)
    refresh_hud()
    if pending_restore then
        pending_restore = false
        if phase ~= "off" then
            finish("Turno cancelado")
        end
    end

    if key_line() and phase == "off" and #all_lines > 0 then
        line_i = line_i % #all_lines + 1
        stop_i = 1
        sel_i = 1
        say("Línea elegida: " .. line().name)
        log(string.format("línea elegida: %s (%d/%d)", line().name, line_i, #all_lines))
        return
    end

    if key_shift() then
        if phase == "off" then
            if vise.native.available() then
                start_shift()
            end
        else
            finish(string.format("Turno terminado · $%d (total $%d) · %d paradas · %d pax",
                turn_pay, total_pay, session_stats.stops_completed,
                session_stats.passengers_delivered))
            log(string.format("turno terminado: $%d", turn_pay))
        end
        return
    end

    if not vise.native.available() then
        return
    end

    -- Pasajeros: procesa los spawns pendientes y comprueba quién ya ha subido.
    if cast ~= nil then
        cast:tick(dt)
        tick_boarding(dt)
    end
    -- Fin de turno: cuando acaben de bajar, se suelta al director viejo.
    if drain_cast ~= nil and next(riders) == nil then
        pcall(drain_cast.cleanup, drain_cast, "release")
        if cast == drain_cast then
            cast = nil
        end
        drain_cast = nil
        log("pasajeros fuera del autobús · limpieza completada")
    end

    -- Alt+G: guarda la parada de autobús real que tengas más cerca.
    if key_capture() then
        capture_stop()
        return
    end

    -- Edición de la ruta (modo creación): elegir, borrar y renombrar paradas.
    local sel_down = key_sel_down()
    local sel_up = key_sel_up()
    if sel_down or sel_up then
        local n = #line().stops
        if n > 0 then
            sel_i = math.max(1, math.min(sel_i + (if sel_down then 1 else -1), n))
        end
        return
    end
    if key_delete() then
        delete_selected_stop()
        return
    end
    if key_move() then
        move_selected_stop()
        return
    end
    if key_rename() then
        rename_selected_stop()
        return
    end
    if key_line_name() then
        rename_line()
        return
    end
    if key_del_route() then
        delete_route()
        return
    end
    if key_new_route() then
        create_route()
        return
    end

    -- Marcas de depuración de las paradas de la línea elegida.
    if Routes.show_debug_marks and #all_lines > 0 then
        for _, s in ipairs(line().stops) do
            Debug.sphere(s, 3.0)
            Debug.text(s, s.name, { lift = 2.0 })
        end
    end

    if phase == "off" then
        return
    end

    local veh = my_vehicle()
    if veh == nil then
        finish("Te bajaste del autobús · turno terminado")
        return
    end

    local ok_pos, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh, true)
    if not ok_pos then
        return
    end
    local s = stop()
    local dx, dy, dz = x - s.x, y - s.y, z - s.z
    local dist = math.sqrt(dx * dx + dy * dy + dz * dz)

    -- Ajuste a carretera: se comprueba al acercarse (los caminos lejanos no están
    -- cargados en el juego). Si la parada se mueve, se re-manda el GPS ahí.
    if Routes.snap_to_road ~= false and line().snap_to_road ~= false and phase == "drive" then
        local tries = snap_tried[s] or 0
        if tries < #SNAP_AT and dist < SNAP_AT[tries + 1] then
            snap_tried[s] = tries + 1
            if snap_stop(s) then
                mark(s)
                route_to(s)
                dx, dy, dz = x - s.x, y - s.y, z - s.z
                dist = math.sqrt(dx * dx + dy * dy + dz * dz)
                say(string.format("Parada ajustada a la calle · %d m", math.floor(dist)))
            end
        end
    end

    local ok_sp, speed = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED", "h->f32", veh)
    local spd = if ok_sp and type(speed) == "number" then speed else 99.0

    words_in -= dt
    if words_in <= 0 then
        words_in = WORDS_EVERY
        local rep = if rep_enabled() then " · " .. rep_stars() .. " " .. current_rank else ""
        if phase == "drive" then
            say(string.format("Parada %d/%d · %s · %d m%s",
                stop_i, #line().stops, s.name, math.floor(dist), rep))
        else
            say(string.format("Parada %d/%d · %s · parado %.0fs%s", stop_i, #line().stops, s.name,
                math.max(0, (Routes.dwell_seconds or 4.0) - dwell_s), rep))
        end
    end

    if phase == "drive" then
        if dist <= (Routes.stop_radius or 14.0) and spd <= (Routes.max_speed or 2.0) then
            phase = "dwell"
            dwell_s = 0.0
            complained_this_stop = false
            say(string.format("Parada %d/%d · %s · esperando pasajeros", stop_i, #line().stops, s.name))
            begin_boarding()
        end
        return
    end

    -- phase == "dwell": despierta si el autobús se aleja o arranca.
    if dist > (Routes.stop_radius or 14.0) * 1.5 or spd > (Routes.max_speed or 2.0) * 2 then
        complain_if_leaving() -- te vas sin esperar a los que iban subiendo
        phase = "drive"
        dwell_s = 0.0
        return
    end
    dwell_s += dt
    -- Se va cuando cumple la espera normal; si aún quedan subiendo, se espera
    -- como máximo board_wait_extra segundos más.
    local base_dwell = Routes.dwell_seconds or 4.0
    local extra = if boarding > 0 then (Routes.board_wait_extra or 6.0) else 0.0
    if dwell_s >= base_dwell and (boarding == 0 or dwell_s >= base_dwell + extra) then
        arrive()
    end
end)

-- --------------------------------------------------- HUD de creación --------
-- Se muestra en TODA la creación (sin turno) y solo se oculta al empezar a
-- conducir. Corre en el hilo de render: aquí NO se llaman natives, solo se
-- dibuja lo cacheado en refresh_hud().
vise.ui.on_hud(function()
    hud_frames += 1
    if not hud_on or not vise.ui.available() then
        return
    end
    hud_drawn += 1
    local empty = #hud_rows == 0
    local shown = math.min(#hud_rows, 14)
    local overflow = #hud_rows - shown
    local rows_h = (if empty then 1 else shown) * 17
    local w = 360
    local h = 46 + rows_h + (if overflow > 0 then 16 else 0) + 70
    local vw = vise.ui.viewport_size()
    local x = math.max(24, vw - w - 24)
    local y = 96

    vise.ui.draw_rect(x, y, w, h, 0.05, 0.08, 0.13, 0.85, 8.0)
    vise.ui.draw_rect(x, y, 4, h, 0.30, 0.78, 0.98, 0.95, 2.0)
    vise.ui.draw_text(x + 14, y + 8, "CREAR RUTA · " .. hud_line, 0.38, 0.86, 1.0, 1.0)
    local rep = if rep_enabled() then string.format(" · %s %s", rep_stars(), current_rank) else ""
    vise.ui.draw_text(x + 14, y + 26,
        string.format("ruta %d/%d · %d paradas · elegida #%d%s",
            hud_route_i, hud_route_n, #hud_rows, hud_sel, rep),
        0.85, 0.90, 0.96, 1.0)
    if empty then
        vise.ui.draw_text(x + 14, y + 46, "(sin paradas todavía · Alt+G las añade)",
            0.60, 0.66, 0.74, 1.0)
    end

    for i = 1, shown do
        local r = hud_rows[i]
        local row_y = y + 46 + (i - 1) * 17
        local marker = if i == hud_sel then ">" else " "
        local dx, dy, dz = r.x - hud_px, r.y - hud_py, r.z - hud_pz
        local d = math.floor(math.sqrt(dx * dx + dy * dy + dz * dz))
        local text = string.format("%s#%-2d %-15s %5d m", marker, i, r.name, d)
        if i == hud_sel then
            vise.ui.draw_text(x + 12, row_y, text, 1.0, 0.85, 0.35, 1.0)
        else
            vise.ui.draw_text(x + 12, row_y, text, 0.88, 0.92, 0.98, 1.0)
        end
    end

    local hint_y = y + 46 + rows_h
    if overflow > 0 then
        vise.ui.draw_text(x + 14, hint_y, string.format("+%d paradas más", overflow),
            0.60, 0.66, 0.74, 1.0)
        hint_y += 16
    end
    vise.ui.draw_text(x + 14, hint_y + 4,
        "Alt+G parada · Alt+P mueve aquí · Alt+X borra",
        0.96, 0.80, 0.44, 1.0)
    vise.ui.draw_text(x + 14, hint_y + 20,
        "Alt+E nombre · Alt+C ruta · Alt+flechas elige",
        0.96, 0.80, 0.44, 1.0)
    vise.ui.draw_text(x + 14, hint_y + 36,
        "Alt+A ruta nueva · Alt+N cambia de ruta",
        0.96, 0.80, 0.44, 1.0)
    vise.ui.draw_text(x + 14, hint_y + 52,
        "Alt+Shift+A borra la ruta seleccionada",
        0.96, 0.80, 0.44, 1.0)
end)

-- ------------------------------------------------------------ limpieza ------
vise.events.on("vise.mods.restore_all", function()
    pending_restore = true
end)

vise.on_unload(function(reason: string)
    if reason == "shutdown" then
        return -- el juego se cierra: los natives ya no existen
    end
    if drain_cast ~= nil and drain_cast ~= cast then
        pcall(drain_cast.cleanup, drain_cast, "delete")
    end
    drain_cast = nil
    if cast ~= nil then
        pcall(cast.cleanup, cast, "delete") -- borra los peds que quedaron
        cast = nil
    end
    stop_route()
    drop_blip()
    clear_words()
end)

local first = all_lines[line_i]
log("cargado · línea: " .. (first ~= nil and first.name or "(ninguna)") .. " · Alt+B empieza el turno")
