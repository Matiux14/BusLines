--!strict
-- ============================================================================
--  Rutas de autobús — datos de las líneas
--  Edita este archivo para crear tus propias líneas y paradas.
--
--  Coordenadas de ejemplo: catálogo de POIs de VISE (world_poi_catalog.hpp,
--  origen: shyncf-source/gta6-runtime-hashes). Son puntos con nombre del mapa;
--  si una parada cae dentro de un edificio, mueve la coordenada a la calle.
--
--  Cómo conseguir tus propias coordenadas: en el juego abre la consola de VISE
--  con la tecla `~` (o `vise-console.asi`), sitúate en la parada y escribe `pos`.
-- ============================================================================

return {
    -- ---------- Ajustes generales ----------
    pay_per_stop = 75,          -- $ que pagas por parada completada
    stop_radius = 14.0,         -- metros de la parada para contar como llegada
    max_speed = 2.0,            -- m/s máximos al detenerte en la parada (~7 km/h)
    dwell_seconds = 4.0,        -- segundos detenido en la parada (suben/bajan)
    require_bus = true,         -- false = acepta cualquier vehículo (para probar)
    show_debug_marks = true,    -- dibuja las paradas (para ajustar coordenadas)
    gps_slot = 2,               -- 0 = waypoint del jugador, 1 = misiones. No los uses.
    selected_line = 1,          -- línea elegida al empezar (Alt+N la cambia)

    -- ---------- Reputación ----------
    reputation_system = true,
    rating_max = 5,               -- estrellas máximas
    rating_start = 3.0,           -- empiezas con 3 estrellas
    rating_decay = 0.05,          -- baja si dejas pasajeros
    rating_gain_punctual = 0.1,   -- sube si llegas a tiempo
    rating_gain_tips = 0.05,      -- sube por propinas
    rating_loss_missed_stop = 0.2,
    rating_loss_complaint = 0.1,

    -- Desbloqueables por reputación
    unlocks = {
        [1.0] = { name = "Novato", bonus = 0 },
        [2.0] = { name = "Conductor", bonus = 0 },
        [3.0] = { name = "Profesional", bonus_pay = 5 },
        [4.0] = { name = "Experto", bonus_pay = 10, rider_pay = 3 },
        [5.0] = { name = "Leyenda", bonus_pay = 20, rider_pay = 5, event_chance = 0.25 },
    },

    -- Ajuste a carretera: si está en true, las paradas que no caen sobre una
    -- calle se mueven solas a la carretera más cercana (también al colocarlas
    -- con Alt+P). Desactivado: la parada se queda EXACTAMENTE donde la pones.
    snap_to_road = false,
    road_search_radii = { 10.0, 22.0, 38.0, 60.0, 90.0 }, -- metros, de menor a mayor
    road_search_dirs = 8,       -- direcciones probadas en cada anillo

    -- Paradas REALES del juego: con Alt+G guardas la parada de autobús (refugio o
    -- cartel) que tengas más cerca. Se acumulan en la línea "capturadas" y puedes
    -- usarlas como cualquier otra línea. Así tus rutas salen de paradas de verdad.
    capture_radius = 60.0,      -- metros máximos para dar con una parada
    captured_line_name = "Mis paradas · Alt+G",

    -- Pasajeros: en cada parada esperan unos cuantos, suben al autobús y bajan
    -- en la parada siguiente. Usa la librería oficial npc_director de VISE
    -- (ya instalada en el juego). Si falta esa librería, no pasa nada: sin peds.
    passengers = true,          -- false = sin pasajeros
    -- Civiles REALES de GTA VI (hashes de 64 bits del catálogo oficial de peds
    -- de VISE: 2.530 modelos). Ojo: los nombres de GTA V (a_m_y_skater_01)
    -- ya no existen y el juego no los carga ("model streaming timed out").
    rider_models = {
        "0x13BB5F7616899F6D", -- vise-validate: model-hash · a_m_y_aa_genpop_casual_mixed_mid_00
        "0x9A3A5AAAEE35D3E4", -- vise-validate: model-hash · a_f_y_aa_genpop_casual_mixed_mid_00
        "0x2A183FEB65E84A8C", -- vise-validate: model-hash · a_m_y_aa_hiphop_casual_mixed_mid_00
        "0x09BA59DF13C72376", -- vise-validate: model-hash · a_f_y_aa_hiphop_casual_mixed_mid_00
        "0xFD8BE3600D59CC8B", -- vise-validate: model-hash · a_m_m_aa_touristhigh_mixed_mixed_high_00
        "0xC6ED32E34FA2199E", -- vise-validate: model-hash · a_f_y_aa_touristgeneral_mixed_mixed_mid_00
        "0xF1B508C8730603AF", -- vise-validate: model-hash · a_m_y_aa_skatewear_casual_mixed_mid_00
        "0xDA38B803052ADE88", -- vise-validate: model-hash · a_f_y_aa_streetwear_casual_mixed_mid_00
    },
    rider_min = 1,              -- pasajeros mínimos por parada
    rider_max = 4,              -- pasajeros máximos por parada
    rider_spot_m = 8.0,         -- radio alrededor de la parada donde aparecen
    rider_board_m = 7.0,        -- máx. metros del autobús a los que aparecen
                                -- (si no, andar hasta el autobús se pasa del tiempo)
    rider_pay = 15,             -- $ por pasajero que consigue subir
    board_wait_extra = 12.0,    -- segundos extra esperando a que suban todos

    -- Modelos de autobús aceptados (nombres de modelo de GTA VI 1.0.2.1).
    -- "bus2" = Whiffler Bus · "coach" = Whiffler Dashound ·
    -- "rentalbus" = Brute Rental Bus · "airbus" = Whiffler Airport Bus
    buses = { "bus2", "coach", "rentalbus", "airbus" },

    -- ---------- Líneas ----------
    lines = {
        {
            id = "ocean-beach",
            name = "Línea 1 · Ocean Beach",
            stops = {
                { name = "Annabelle Hotel",   x = 1772.4,  y = -201.4, z = 8.7 },
                { name = "Boardwalk Hotel",   x = 1915.8,  y = 574.8,  z = 3.5 },
                { name = "Charleston Hotel",  x = 1951.6,  y = 862.1,  z = 5.0 },
                { name = "Beach Rose Apts",   x = 1304.3,  y = 908.4,  z = 8.9 },
                { name = "Ocean Beach",       x = 1419.7,  y = 1321.0, z = 7.6 },
                { name = "Vice Beach",        x = 1352.7,  y = 2245.7, z = 6.0 },
            },
        },
        {
            id = "vice-norte",
            name = "Línea 2 · Vice Beach Norte",
            stops = {
                { name = "Blessed Market",    x = -1091.9, y = 1203.9, z = 5.5 },
                { name = "Fire Station 9",    x = -800.8,  y = 1746.1, z = 5.9 },
                { name = "Bayside Lofts",     x = -383.7,  y = 1343.2, z = 5.4 },
                { name = "Alpha Tower",       x = 12.2,    y = 2336.5, z = 3.7 },
                { name = "Leaf Links Golf",   x = 763.9,   y = 2308.8, z = 8.5 },
                { name = "Vice Beach",        x = 1352.7,  y = 2245.7, z = 6.0 },
            },
        },
        {
            id = "aeropuerto",
            name = "Línea 3 · Aeropuerto VCIA",
            stops = {
                { name = "VCIA S. Terminal",        x = -2280.1, y = -871.8, z = 10.1 },
                { name = "VCIA Central Terminal",   x = -2337.4, y = -763.5, z = 10.1 },
                { name = "VCIA N. Terminal",        x = -2260.0, y = -654.2, z = 10.1 },
                { name = "VCIA N. Terminal D3",     x = -2380.8, y = -509.3, z = 10.1 },
                { name = "VCIA N. Terminal D6",     x = -2493.5, y = -508.4, z = 10.1 },
                { name = "Vice City Airport Central", x = -2208.1, y = 149.9, z = 15.1 },
            },
        },
        {
            id = "capri-shuttle",
            name = "RUTA CS (CAPRI SHUTTLE)",
            snap_to_road = false,
            stops = {
                {
                    name = "South Cunningham Dr - A",
                    x = -6886.21337890625, y = 64.41439056396484, z = 9.533164978027344,
                },
                {
                    name = "Vela Rota Dr - A",
                    x = -7089.95166015625, y = 208.95977783203125, z = 6.403740406036377,
                },
                {
                    name = "Vela Rota Dr - B",
                    x = -7099.47314453125, y = 575.1207885742188, z = 6.277338981628418,
                },
                {
                    name = "Fortuna St",
                    x = -6850.56201171875, y = 408.003662109375, z = 9.408849716186523,
                },
                {
                    name = "Sweetbay Rd - A",
                    x = -6421.58935546875, y = 458.8321533203125, z = 8.007866859436035,
                },
                {
                    name = "Sweetbay Rd - B",
                    x = -6463.23291015625, y = 165.35598754882812, z = 9.398042678833008,
                },
                {
                    name = "South Cunningham Dr - B",
                    x = -6723.3544921875, y = -128.61036682128906, z = 7.171555995941162,
                },
            },
        },
        -- Añade más líneas copiando un bloque { id, name, stops = { ... } }.
    },
}
