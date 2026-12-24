class_name GameData
extends RefCounted
## Catálogo central de reglas, constantes de balance, arquetipos, regiones,
## clanes socios, rutas comerciales, flota y construcciones.
## Mantener todas las tablas aquí permite ajustar reglas sin modificar las escenas de UI.

# ---------------------------------------------------------------------------
# Paleta Estilo 2 — Cómic Oscuro / Grabado
# ---------------------------------------------------------------------------
const COLOR_BG := Color("#161311")
const COLOR_PANEL := Color("#231E1B")
const COLOR_SURFACE := Color("#2F2823")
const COLOR_SURFACE_HOVER := Color("#3B332D")
const COLOR_PARCHMENT := Color("#E6DAC3")
const COLOR_PARCHMENT_DARK := Color("#3A3129")
const COLOR_MUTED := Color("#B7A992")
const COLOR_INK := Color("#110E0C")

const COLOR_SPECTRAL := Color("#5BA6A0") # Maná / Vínculo / Clan propio
const COLOR_ALLY := Color("#8C9E5E")     # Clanes socios comerciales
const COLOR_SEA := Color("#4B7C8A")      # Rutas marítimas / Muelles / Barcos
const COLOR_VOID := Color("#8E63C4")     # Esencia / Legendaria / Afinidad
const COLOR_BLOOD := Color("#B23F3F")    # Combate / Hostil / Flanco / Cortes
const COLOR_AMBER := Color("#CFA046")    # Clan / Comercio / Oro / Alerta / Ciclo
const COLOR_STONE := Color("#7A8288")    # Piedra / Defensas / Tregua
const COLOR_FOOD := Color("#6F995B")     # Alimento / Sustento / Victoria
const COLOR_WOOD := Color("#9A6B3F")     # Madera / Carretas / Barcos

# ---------------------------------------------------------------------------
# Identificadores de líneas tácticas, recursos y facciones
# ---------------------------------------------------------------------------
const LINES: Array[String] = ["front", "ranged", "flank"]

const LINE_NAMES: Dictionary = {
	"front": "Frente (Vanguardia)",
	"ranged": "Media (Distancia)",
	"flank": "Flanco (Emboscada)",
}

const LINE_SHORT_NAMES: Dictionary = {
	"front": "Frente",
	"ranged": "Distancia",
	"flank": "Flanco",
}

const RESOURCE_NAMES: Dictionary = {
	"food": "Alimento",
	"stone": "Piedra",
	"wood": "Madera",
	"gold": "Oro",
	"essence": "Esencia",
}

const OWNER_PLAYER := "player"
const OWNER_ALLY := "ally"
const OWNER_NEUTRAL := "neutral"
const OWNER_RIVAL := "rival"

const OWNER_NAMES: Dictionary = {
	"player": "Tu Clan (Círculo de Ceniza)",
	"ally": "Clan Socio",
	"neutral": "Guarnición Errante",
	"rival": "Clan Rival (Legión de Hollín)",
}

# Registro base de clanes/facciones (extensible en tiempo de ejecución para nuevos clanes/temporadas)
const DEFAULT_CLAN_VISUALS: Dictionary = {
	"clan_circulo_ceniza": {
		"id": "clan_circulo_ceniza",
		"name": "Círculo de Ceniza",
		"short_tag": "CC",
		"relation": "player",
		"color": Color("#5BA6A0"),
	},
	"pacto_trigo": {
		"id": "pacto_trigo",
		"name": "Pacto del Trigo",
		"short_tag": "PT",
		"relation": "ally",
		"color": Color("#8C9E5E"),
	},
	"liga_bruma": {
		"id": "liga_bruma",
		"name": "Liga de Bruma",
		"short_tag": "LB",
		"relation": "ally",
		"color": Color("#759A7E"),
	},
	"legion_hollin": {
		"id": "legion_hollin",
		"name": "Legión de Hollín",
		"short_tag": "LH",
		"relation": "rival",
		"color": Color("#B23F3F"),
	},
	"hermandad_sangre": {
		"id": "hermandad_sangre",
		"name": "Hermandad de la Sangre",
		"short_tag": "HS",
		"relation": "rival",
		"color": Color("#9E3D52"),
	},
	"neutral": {
		"id": "neutral",
		"name": "Guarnición Errante",
		"short_tag": "NE",
		"relation": "neutral",
		"color": Color("#63574C"),
	},
}

# Paletas sobrias deterministas (Estilo 2) para cualquier clan adicional añadido dinámicamente
const DYNAMIC_ALLY_PALETTE: Array[Color] = [
	Color("#8C9E5E"),
	Color("#759A7E"),
	Color("#9BA36A"),
	Color("#6D8F8A"),
	Color("#A69658"),
]

const DYNAMIC_RIVAL_PALETTE: Array[Color] = [
	Color("#B23F3F"),
	Color("#9E4A5C"),
	Color("#A8573B"),
	Color("#864968"),
	Color("#9C3F4B"),
]

# ---------------------------------------------------------------------------
# Constantes de ciclo, combate, base del clan, comercio y flota
# ---------------------------------------------------------------------------
const SEASON_LENGTH_CYCLES := 30
const SIEGE_TRUCE_CYCLES := 2
const FRONTIER_TRUCE_CYCLES := 2
const SIEGE_BANNER_WIN_GAIN := 25.0
const SIEGE_BANNER_DEFENSE_LOSS := 15.0
const SIEGE_BANNER_IDLE_DECAY := 5.0
const SIEGE_BANNER_LOST_BORDER_DECAY := 10.0
const SIEGE_BANNER_CAPTURE_THRESHOLD := 100.0
const MAX_ACTION_POINTS_PER_CYCLE := 3
const AP_COST_SCOUT := 1
const AP_COST_ASSAULT := 1
const AP_COST_INCURSION := 1
const INTEL_DURATION_CYCLES := 3
const OFF_LINE_PENALTY := 0.80 # -20% si una unidad no legendaria se coloca fuera de su línea óptima
const GARRISON_REPLENISH_RATE := 0.35

# Base del Clan: asedio por etapas, reparación con Piedra y refundación tras exilio
const INITIAL_CLAN_BASE_REGION_ID := "bastion_ceniza"
const SANCTUARY_REGION_ID := "isla_santuario"
const BASE_MAX_INTEGRITY := 100
const BASE_REINFORCE_STONE_COST := 14
const BASE_REINFORCE_INTEGRITY_GAIN := 35
const BASE_REFOUND_STONE_COST := 18
const BASE_REFOUND_WOOD_COST := 16
const BASE_SETTLEMENT_CYCLES := 2
const BASE_SETTLEMENT_START_INTEGRITY := 60

# Alimento: desgaste gradual por sobrecarga de invocaciones (no destruye todo de golpe)
const FOOD_OVERLOAD_BASE_ATTRITION := 0.22
const FOOD_OVERLOAD_EXTRA_PER_SLOT := 0.05
const FOOD_OVERLOAD_MAX_ATTRITION := 0.36

# ---------------------------------------------------------------------------
# Incursiones / Expediciones del Invocador (riesgo-recompensa)
# ---------------------------------------------------------------------------
const INCURSIONS: Dictionary = {
	"grieta_ceniza": {
		"id": "grieta_ceniza",
		"name": "Grieta de Ceniza",
		"risk_label": "Riesgo Bajo",
		"cycles": 1,
		"mana_cost": 25,
		"essence_cost": 0,
		"bond_req": 2,
		"recommended_power": 50,
		"base_attrition": 0.14,
		"rewards": {"essence": 14, "food": 10, "wood": 10, "stone": 0, "gold": 6, "bond": 0},
		"relic": {
			"id": "amuleto_brasas",
			"name": "Amuleto de Brasas",
			"combat_bonus": 0.10,
			"duration": 2,
			"summary": "+10% poder táctico en combate (2 ciclos).",
		},
	},
	"ruinas_velo": {
		"id": "ruinas_velo",
		"name": "Ruinas del Velo",
		"risk_label": "Riesgo Medio",
		"cycles": 2,
		"mana_cost": 36,
		"essence_cost": 6,
		"bond_req": 3,
		"recommended_power": 78,
		"base_attrition": 0.28,
		"rewards": {"essence": 26, "food": 6, "wood": 8, "stone": 18, "gold": 14, "bond": 0},
		"relic": {
			"id": "sello_espectral",
			"name": "Sello Espectral",
			"combat_bonus": 0.16,
			"duration": 3,
			"summary": "+16% poder táctico en combate (3 ciclos).",
		},
	},
	"abismo_nexo": {
		"id": "abismo_nexo",
		"name": "Abismo del Nexo",
		"risk_label": "Riesgo Alto",
		"cycles": 2,
		"mana_cost": 48,
		"essence_cost": 14,
		"bond_req": 4,
		"recommended_power": 110,
		"base_attrition": 0.42,
		"rewards": {"essence": 45, "food": 12, "wood": 20, "stone": 24, "gold": 24, "bond": 1},
		"relic": {
			"id": "corona_ceniza",
			"name": "Corona de Ceniza",
			"combat_bonus": 0.24,
			"duration": 3,
			"summary": "+24% poder táctico en combate y +1 Vínculo (3 ciclos).",
		},
	},
}

const INCURSION_ORDER: Array[String] = ["grieta_ceniza", "ruinas_velo", "abismo_nexo"]

# ---------------------------------------------------------------------------
# Rituales Globales (Alta Magia)
# ---------------------------------------------------------------------------
const GLOBAL_RITUALS: Dictionary = {
	"manto_basalto": {
		"id": "manto_basalto",
		"name": "Manto de Basalto",
		"tag": "Defensa / Asedio",
		"essence_cost": 18,
		"clan_cost": {"stone": 12, "wood": 0, "gold": 0},
		"duration": 3,
		"cooldown": 4,
		"effect_summary": "+25% defensa en tus regiones y -30% daño de asedio sobre la Base del Clan.",
	},
	"eclipse_hollin": {
		"id": "eclipse_hollin",
		"name": "Eclipse de Hollín",
		"tag": "Sabotaje / Ofensiva",
		"essence_cost": 24,
		"clan_cost": {"stone": 0, "wood": 0, "gold": 10},
		"duration": 2,
		"cooldown": 5,
		"effect_summary": "-20% poder defensivo en guarniciones rivales/neutrales y frena asedios rivales a la Base.",
	},
	"flujo_cinerum": {
		"id": "flujo_cinerum",
		"name": "Flujo de Cinerum",
		"tag": "Economía / Nodos",
		"essence_cost": 20,
		"clan_cost": {"stone": 0, "wood": 12, "gold": 0},
		"duration": 3,
		"cooldown": 4,
		"effect_summary": "+25% producción en tus regiones y -50% riesgo de interceptación en rutas comerciales.",
	},
}

const RITUAL_ORDER: Array[String] = ["manto_basalto", "eclipse_hollin", "flujo_cinerum"]

# ---------------------------------------------------------------------------
# Categorías del Foro del Clan (base de coordinación multijugador por temporadas)
# ---------------------------------------------------------------------------
const FORUM_CATEGORIES: Dictionary = {
	"objective": "Objetivo Temporada",
	"diplomacy": "Diplomacia",
	"combat": "Alerta Combate",
	"trade": "Comercio / Flota",
}

const FORUM_CATEGORY_ORDER: Array[String] = ["objective", "diplomacy", "combat", "trade"]

# Bonificaciones y prioridades por longitud de ruta (penaliza comercio trivial pegado)
const TRADE_DISTANCE_MULTIPLIERS: Dictionary = {
	1: 0.85, # Ruta corta adyacente (clanes pegados)
	2: 1.30, # Ruta intermedia (2 tramos)
	3: 1.60, # Ruta larga terrestre (3+ tramos conectados)
}
const SEA_ROUTE_MULTIPLIER := 1.75 # Ruta marítima larga entre muelles/puertos

# Vehículos automáticos, limitados y destruibles (costes y mantenimiento en Madera)
const VEHICLE_CONFIGS: Dictionary = {
	"cart": {
		"type": "cart",
		"label": "Carreta",
		"mode": "land",
		"build_wood": 14,
		"repair_wood": 6,
		"upkeep_wood": 1,
		"max_hp": 100,
	},
	"ship": {
		"type": "ship",
		"label": "Barco",
		"mode": "sea",
		"build_wood": 22,
		"repair_wood": 10,
		"upkeep_wood": 2,
		"max_hp": 100,
	},
}

# Contras tácticas entre roles: [rol_atacante][rol_defensor] -> multiplicador
const ROLE_COUNTERS: Dictionary = {
	"base": {
		"flank": 1.35,
		"ranged": 0.80,
	},
	"ranged": {
		"base": 1.35,
		"flank": 0.75,
	},
	"flank": {
		"ranged": 1.40,
		"base": 0.80,
	},
	"legendary": {
		"base": 1.15,
		"ranged": 1.15,
		"flank": 1.15,
		"legendary": 1.05,
	},
}

# ---------------------------------------------------------------------------
# Afinidades secundarias del Invocador
# ---------------------------------------------------------------------------
const AFFINITIES: Dictionary = {
	"ash": {
		"id": "ash",
		"name": "Ceniza (Frente +15%)",
		"line_bonus": "front",
		"multiplier": 1.15,
		"description": "Endurece las líneas frontales durante choques directos.",
	},
	"spectral": {
		"id": "spectral",
		"name": "Espectral (Distancia +15%)",
		"line_bonus": "ranged",
		"multiplier": 1.15,
		"description": "Amplifica el fuego arcano sobre vanguardias densas.",
	},
	"void": {
		"id": "void",
		"name": "Vacío (Flanco +15%)",
		"line_bonus": "flank",
		"multiplier": 1.15,
		"description": "Agudiza las emboscadas contra tiradores y retaguardia.",
	},
}

# ---------------------------------------------------------------------------
# Arquetipos jugables del Invocador (identidad real en economía, líneas, rituales y combate)
# ---------------------------------------------------------------------------
const INVOCATOR_PROFILES: Dictionary = {
	"ash_necromancer": {
		"id": "ash_necromancer",
		"name": "Nigromante de Ceniza",
		"short_label": "Nigromante / Ceniza",
		"avatar_portrait": "res://art/portraits/archetype_ash_necromancer_avatar.png",
		"full_portrait": "res://art/portraits/archetype_ash_necromancer_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_ash_necromancer.png",
		"accent_color": COLOR_SPECTRAL,
		"default_affinity": "ash",
		"max_mana_bonus": 0,
		"mana_regen_bonus": 0,
		"essence_regen_bonus": 4,
		"food_cap_bonus": 0,
		"line_bonuses": {"front": 0.10, "ranged": 0.04, "flank": 0.0},
		"mana_cost_mult_by_role": {"base": 0.85, "legendary": 0.88},
		"essence_cost_mult_by_role": {},
		"favored_ritual": "eclipse_hollin",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.15,
		"essence_per_fallen": 4,
		"incursion_attrition_mult": 1.0,
		"incursion_loot_mult": {"essence": 1.15, "food": 1.0, "wood": 1.0, "stone": 1.0},
		"relic_power_mult": 1.0,
		"player_def_bonus": 0.0,
		"base_siege_reduction": 0.0,
		"trait_name": "Cosecha de Ceniza",
		"summary": "+4 Esencia/ciclo · Frente +10% · -15% Maná en Base/Legendaria · Afinidad Eclipse de Hollín (-25% Esencia, +1c) · +4 Esencia por baja y -15% desgaste.",
	},
	"briar_druid": {
		"id": "briar_druid",
		"name": "Druida de Brezo",
		"short_label": "Druida / Brezo",
		"avatar_portrait": "res://art/portraits/archetype_briar_druid_avatar.png",
		"full_portrait": "res://art/portraits/archetype_briar_druid_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_briar_druid.png",
		"accent_color": COLOR_FOOD,
		"default_affinity": "void",
		"max_mana_bonus": 20,
		"mana_regen_bonus": 12,
		"essence_regen_bonus": 0,
		"food_cap_bonus": 1,
		"line_bonuses": {"front": 0.0, "ranged": 0.0, "flank": 0.18},
		"mana_cost_mult_by_role": {"flank": 0.80, "base": 0.95},
		"essence_cost_mult_by_role": {},
		"favored_ritual": "flujo_cinerum",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.05,
		"essence_per_fallen": 0,
		"incursion_attrition_mult": 0.75,
		"incursion_loot_mult": {"essence": 1.0, "food": 1.25, "wood": 1.25, "stone": 1.0},
		"relic_power_mult": 1.0,
		"player_def_bonus": 0.0,
		"base_siege_reduction": 0.0,
		"trait_name": "Senda Viva",
		"summary": "+20 Maná máx, +12 Maná/ciclo, +1 límite Alimento · Flanco +18% (-20% Maná) · Afinidad Flujo de Cinerum (-25% Esencia, +1c) · -25% desgaste y +25% Alim/Madera en incursiones.",
	},
	"basalt_alchemist": {
		"id": "basalt_alchemist",
		"name": "Alquimista de Basalto",
		"short_label": "Alquimista / Basalto",
		"avatar_portrait": "res://art/portraits/archetype_basalt_alchemist_avatar.png",
		"full_portrait": "res://art/portraits/archetype_basalt_alchemist_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_basalt_alchemist.png",
		"accent_color": COLOR_AMBER,
		"default_affinity": "spectral",
		"max_mana_bonus": 10,
		"mana_regen_bonus": 4,
		"essence_regen_bonus": 2,
		"food_cap_bonus": 0,
		"line_bonuses": {"front": 0.0, "ranged": 0.18, "flank": 0.0},
		"mana_cost_mult_by_role": {},
		"essence_cost_mult_by_role": {"ranged": 0.75, "legendary": 0.80},
		"favored_ritual": "manto_basalto",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.0,
		"essence_per_fallen": 0,
		"incursion_attrition_mult": 0.95,
		"incursion_loot_mult": {"essence": 1.20, "food": 1.0, "wood": 1.0, "stone": 1.20},
		"relic_power_mult": 1.25,
		"player_def_bonus": 0.10,
		"base_siege_reduction": 0.12,
		"trait_name": "Crisol de Basalto",
		"summary": "Distancia +18% (-25% Esencia en Distancia/Legendaria) · +10% defensa y -12% asedio a Base · Afinidad Manto de Basalto (-25% Esencia, +1c) · +25% poder de reliquias y +20% Esencia/Piedra en incursiones.",
	},
	"forge_engineer": {
		"id": "forge_engineer",
		"name": "Ingeniera de Forja",
		"short_label": "Ingeniera / Forja",
		"avatar_portrait": "res://art/portraits/archetype_forge_engineer_avatar.png",
		"full_portrait": "res://art/portraits/archetype_forge_engineer_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_forge_engineer.png",
		"accent_color": Color("#C98D3B"),
		"default_affinity": "spectral",
		"max_mana_bonus": 5,
		"mana_regen_bonus": 4,
		"essence_regen_bonus": 0,
		"food_cap_bonus": 0,
		"line_bonuses": {"front": 0.08, "ranged": 0.10, "flank": -0.06},
		"mana_cost_mult_by_role": {"base": 0.88, "ranged": 0.88},
		"essence_cost_mult_by_role": {},
		"favored_ritual": "manto_basalto",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.08,
		"essence_per_fallen": 0,
		"incursion_attrition_mult": 0.95,
		"incursion_loot_mult": {"essence": 1.0, "food": 1.0, "wood": 1.20, "stone": 1.25},
		"relic_power_mult": 1.05,
		"player_def_bonus": 0.12,
		"base_siege_reduction": 0.16,
		"trait_name": "Autómatas de Latón",
		"summary": "Frente +8% y Distancia +10% (Flanco -6%) · +12% defensa y -16% asedio a Base · Afinidad Manto de Basalto · +25% Piedra / +20% Madera en incursiones.",
	},
	"dawn_celestial": {
		"id": "dawn_celestial",
		"name": "Celestial del Alba",
		"short_label": "Celestial / Alba",
		"avatar_portrait": "res://art/portraits/archetype_dawn_celestial_avatar.png",
		"full_portrait": "res://art/portraits/archetype_dawn_celestial_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_dawn_celestial.png",
		"accent_color": COLOR_PARCHMENT,
		"default_affinity": "spectral",
		"max_mana_bonus": 10,
		"mana_regen_bonus": 6,
		"essence_regen_bonus": 0,
		"food_cap_bonus": 1,
		"line_bonuses": {"front": 0.12, "ranged": 0.0, "flank": -0.05},
		"mana_cost_mult_by_role": {"base": 0.90},
		"essence_cost_mult_by_role": {"legendary": 1.10},
		"favored_ritual": "flujo_cinerum",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.16,
		"essence_per_fallen": 0,
		"incursion_attrition_mult": 0.90,
		"incursion_loot_mult": {"essence": 1.0, "food": 1.15, "wood": 1.0, "stone": 1.0},
		"relic_power_mult": 1.10,
		"player_def_bonus": 0.10,
		"base_siege_reduction": 0.12,
		"trait_name": "Égida del Alba",
		"summary": "+10 Maná máx, +1 cupo · Frente +12% (Flanco -5%, +10% Esencia en Legendaria) · -16% bajas, +10% defensa y -12% asedio a Base.",
	},
	"abyss_damned": {
		"id": "abyss_damned",
		"name": "Condenado del Abismo",
		"short_label": "Condenado / Abismo",
		"avatar_portrait": "res://art/portraits/archetype_abyss_damned_avatar.png",
		"full_portrait": "res://art/portraits/archetype_abyss_damned_full.jpg",
		"emblem_path": "res://art/ui/emblems/emblem_abyss_damned.png",
		"accent_color": Color("#CC5858"),
		"default_affinity": "ash",
		"max_mana_bonus": 0,
		"mana_regen_bonus": 4,
		"essence_regen_bonus": 6,
		"food_cap_bonus": 0,
		"line_bonuses": {"front": 0.08, "ranged": 0.0, "flank": 0.14},
		"mana_cost_mult_by_role": {"flank": 0.85},
		"essence_cost_mult_by_role": {"legendary": 0.82},
		"favored_ritual": "eclipse_hollin",
		"ritual_essence_discount": 0.25,
		"ritual_extra_cycles": 1,
		"casualty_reduction": 0.0,
		"essence_per_fallen": 5,
		"incursion_attrition_mult": 1.10,
		"incursion_loot_mult": {"essence": 1.30, "food": 1.0, "wood": 1.0, "stone": 1.0},
		"relic_power_mult": 1.05,
		"player_def_bonus": -0.05,
		"base_siege_reduction": 0.0,
		"trait_name": "Cadenas de Brasa",
		"summary": "+6 Esencia/ciclo · Frente +8% y Flanco +14% (-5% defensa, +10% desgaste incursión) · -18% Esencia en Legendaria y +5 Esencia por baja.",
	},
}

const INVOCATOR_PROFILE_ORDER: Array[String] = [
	"ash_necromancer",
	"briar_druid",
	"basalt_alchemist",
	"forge_engineer",
	"dawn_celestial",
	"abyss_damned",
]

# ---------------------------------------------------------------------------
# Eventos de Era y presión periódica de temporada
# ---------------------------------------------------------------------------
const ERA_EVENT_INTERVAL_CYCLES := 3

const ERA_EVENTS: Dictionary = {
	"sequia_ceniza": {
		"id": "sequia_ceniza",
		"name": "Sequía de Ceniza",
		"severity": "warning",
		"duration": 2,
		"food_yield_mult": 0.75,
		"sea_yield_mult": 1.0,
		"sea_risk_bonus": 0.0,
		"land_risk_delta": 0.0,
		"gold_trade_mult": 1.0,
		"enemy_def_bonus": 0.0,
		"incursion_essence_mult": 1.0,
		"marks_frontier_dispute": false,
		"summary": "Escasez en campos: -25% producción territorial de Alimento en todos los nodos.",
	},
	"mareas_altas": {
		"id": "mareas_altas",
		"name": "Mareas Altas del Sur",
		"severity": "warning",
		"duration": 2,
		"food_yield_mult": 1.0,
		"sea_yield_mult": 1.30,
		"sea_risk_bonus": 0.20,
		"land_risk_delta": 0.0,
		"gold_trade_mult": 1.0,
		"enemy_def_bonus": 0.0,
		"incursion_essence_mult": 1.0,
		"marks_frontier_dispute": false,
		"summary": "Corrientes rápidas: +30% carga en rutas marítimas de Barcos, pero +20% riesgo de interceptación naval.",
	},
	"incursion_ceniza": {
		"id": "incursion_ceniza",
		"name": "Incursión de Ceniza",
		"severity": "danger",
		"duration": 2,
		"food_yield_mult": 1.0,
		"sea_yield_mult": 1.0,
		"sea_risk_bonus": 0.0,
		"land_risk_delta": 0.12,
		"gold_trade_mult": 1.0,
		"enemy_def_bonus": 0.15,
		"incursion_essence_mult": 1.25,
		"marks_frontier_dispute": true,
		"summary": "Oleada hostil: aviva disputas fronterizas, +15% guarniciones hostiles y +25% Esencia en incursiones.",
	},
	"vientos_ambar": {
		"id": "vientos_ambar",
		"name": "Vientos de Ámbar",
		"severity": "success",
		"duration": 2,
		"food_yield_mult": 1.0,
		"sea_yield_mult": 1.0,
		"sea_risk_bonus": 0.0,
		"land_risk_delta": -0.15,
		"gold_trade_mult": 1.25,
		"enemy_def_bonus": 0.0,
		"incursion_essence_mult": 1.0,
		"marks_frontier_dispute": false,
		"summary": "Bonanza comercial: +25% Oro en rutas espejo y -15% riesgo de emboscada terrestre.",
	},
}

const ERA_EVENT_ORDER: Array[String] = ["sequia_ceniza", "mareas_altas", "incursion_ceniza", "vientos_ambar"]

# ---------------------------------------------------------------------------
# Arquetipos de criaturas invocables
# ---------------------------------------------------------------------------
const CREATURE_ARCHETYPES: Dictionary = {
	"base": {
		"id": "base",
		"name": "Centinela de Ceniza",
		"role": "base",
		"role_label": "Base / Vanguardia",
		"tier": "base",
		"tier_num": 1,
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"power": 14,
		"speed": 4,
		"defense": 6,
		"evasion": 2,
		"mitigation": 0.20,
		"initiative": 3,
		"mana_cost": 18,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"counter_hint": "Fuerte vs Flanco (+35%) · Débil vs Distancia (-20%)",
		"portrait": "res://art/portraits/role_vanguard.svg",
		"avatar_path": "res://art/portraits/role_vanguard.svg",
	},
	"ranged": {
		"id": "ranged",
		"name": "Arcanista de Tinta",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"tier_num": 2,
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"power": 18,
		"speed": 5,
		"defense": 3,
		"evasion": 5,
		"mitigation": 0.05,
		"initiative": 5,
		"mana_cost": 22,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"counter_hint": "Fuerte vs Vanguardia (+35%) · Débil vs Flanco (-25%)",
		"portrait": "res://art/portraits/role_ranged.svg",
		"avatar_path": "res://art/portraits/role_ranged.svg",
	},
	"flank": {
		"id": "flank",
		"name": "Acechador del Velo",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"tier_num": 2,
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"power": 17,
		"speed": 8,
		"defense": 2,
		"evasion": 7,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 20,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"counter_hint": "Fuerte vs Distancia (+40%) · Débil vs Vanguardia (-20%)",
		"portrait": "res://art/portraits/role_flank.svg",
		"avatar_path": "res://art/portraits/role_flank.svg",
	},
	"legendary": {
		"id": "legendary",
		"name": "Coloso del Nexo",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"tier_num": 3,
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"power": 38,
		"speed": 4,
		"defense": 8,
		"evasion": 3,
		"mitigation": 0.30,
		"initiative": 5,
		"mana_cost": 40,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"counter_hint": "Opera en cualquier línea sin penalización y aporta +20% aura de ruptura.",
		"portrait": "res://art/portraits/role_legendary.svg",
		"avatar_path": "res://art/portraits/role_legendary.svg",
	},
}

const ARCHETYPE_ORDER: Array[String] = ["base", "ranged", "flank", "legendary"]

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones del Nigromante (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const NECROMANCER_TROOP_ORDER: Array[String] = [
	"osario_de_hueso",
	"espirales_de_umbria",
	"espectros_de_paso",
	"golem_de_tumulo",
	"enjambre_de_cuervos",
	"catapulta_de_calaveras",
	"liche_portador",
	"senor_del_sudario",
]

const NECROMANCER_TROOPS: Dictionary = {
	"osario_de_hueso": {
		"id": "osario_de_hueso",
		"profile_id": "ash_necromancer",
		"name": "Osario de Hueso",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 6,
		"power": 6,
		"combat_power": 18,
		"evasion": 2,
		"mitigation": 0.25,
		"initiative": 3,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/necromancer/osario_de_hueso.png",
		"portrait": "res://art/ui/troops/necromancer/osario_de_hueso.png",
		"counter_hint": "Frente resistente · +25% mitigación ante Especial/Legendaria.",
		"description": "Infantería ósea de vanguardia que sostiene la línea y amortigua golpes de élites.",
	},
	"espirales_de_umbria": {
		"id": "espirales_de_umbria",
		"profile_id": "ash_necromancer",
		"name": "Espirales de Umbría",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 5,
		"defense": 3,
		"power": 7,
		"combat_power": 21,
		"evasion": 5,
		"mitigation": 0.05,
		"initiative": 5,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/necromancer/espirales_de_umbria.png",
		"portrait": "res://art/ui/troops/necromancer/espirales_de_umbria.png",
		"counter_hint": "Distancia (+35% vs Frente) · Castiga bloques lentos.",
		"description": "Espectros lanzadores de dardos umbríos que perforan la vanguardia enemiga.",
	},
	"espectros_de_paso": {
		"id": "espectros_de_paso",
		"profile_id": "ash_necromancer",
		"name": "Espectros de Paso",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 2,
		"power": 6,
		"combat_power": 18,
		"evasion": 7,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/necromancer/espectros_de_paso.png",
		"portrait": "res://art/ui/troops/necromancer/espectros_de_paso.png",
		"counter_hint": "Flanco (+40% vs Distancia) · Alta velocidad e iniciativa.",
		"description": "Apariciones rápidas que desbordan tiradores y dominan los desempates.",
	},
	"golem_de_tumulo": {
		"id": "golem_de_tumulo",
		"profile_id": "ash_necromancer",
		"name": "Gólem de Túmulo",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 9,
		"power": 6,
		"combat_power": 18,
		"evasion": 1,
		"mitigation": 0.35,
		"initiative": 1,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/necromancer/golem_de_tumulo.png",
		"portrait": "res://art/ui/troops/necromancer/golem_de_tumulo.png",
		"counter_hint": "Acorazada (DEF 9 · MIT 35%) · Muro contra Especiales/Legendarias.",
		"description": "Coloso funerario de piedra rúnica capaz de absorber impactos devastadores.",
	},
	"enjambre_de_cuervos": {
		"id": "enjambre_de_cuervos",
		"profile_id": "ash_necromancer",
		"name": "Enjambre de Cuervos",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 7,
		"defense": 3,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.05,
		"initiative": 6,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/necromancer/enjambre_de_cuervos.png",
		"portrait": "res://art/ui/troops/necromancer/enjambre_de_cuervos.png",
		"counter_hint": "Hostigadores (EVA 8 · SPD 7) · Esquiva descargas con facilidad.",
		"description": "Bandada carroñera evasiva que hostiga tiradores y fuerza fallos rivales.",
	},
	"catapulta_de_calaveras": {
		"id": "catapulta_de_calaveras",
		"profile_id": "ash_necromancer",
		"name": "Catapulta de Calaveras",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 4,
		"power": 9,
		"combat_power": 27,
		"evasion": 1,
		"mitigation": 0.10,
		"initiative": 2,
		"mana_cost": 26,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/necromancer/catapulta_de_calaveras.png",
		"portrait": "res://art/ui/troops/necromancer/catapulta_de_calaveras.png",
		"counter_hint": "Artillería (PWR 8) · Demoledora contra Frente y fortificaciones.",
		"description": "Ingenio de asedio lento pero letal que lanza calaveras de fuego espectral.",
	},
	"liche_portador": {
		"id": "liche_portador",
		"profile_id": "ash_necromancer",
		"name": "Liche Portador",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 5,
		"defense": 6,
		"power": 9,
		"combat_power": 29,
		"evasion": 4,
		"mitigation": 0.20,
		"initiative": 6,
		"mana_cost": 32,
		"essence_cost": 16,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/necromancer/liche_portador.png",
		"portrait": "res://art/ui/troops/necromancer/liche_portador.png",
		"counter_hint": "Especial (Ventana R2-R4) · Alta iniciativa y presión espectral.",
		"description": "Archimago no-muerto portador de linterna; ideal para quebrar el pulso en R2-R4.",
	},
	"senor_del_sudario": {
		"id": "senor_del_sudario",
		"profile_id": "ash_necromancer",
		"name": "Señor del Sudario",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 4,
		"defense": 8,
		"power": 11,
		"combat_power": 40,
		"evasion": 3,
		"mitigation": 0.30,
		"initiative": 5,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/necromancer/senor_del_sudario.png",
		"portrait": "res://art/ui/troops/necromancer/senor_del_sudario.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 10, DEF 8 y aura de ruptura +20%.",
		"description": "Soberano del sudario con guadaña espectral; devastador cerrando rondas R3-R4.",
	},
}

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones del Druida (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const DRUID_TROOP_ORDER: Array[String] = [
	"oso_de_corteza",
	"espinas_de_brezo",
	"acechadores_de_maleza",
	"anciano_de_roble",
	"lobos_de_brezo",
	"lanzadores_de_savia",
	"guardian_de_arboleda",
	"coloso_del_bosque",
]

const DRUID_TROOPS: Dictionary = {
	"oso_de_corteza": {
		"id": "oso_de_corteza",
		"profile_id": "briar_druid",
		"name": "Oso de Corteza",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 7,
		"power": 6,
		"combat_power": 18,
		"evasion": 2,
		"mitigation": 0.25,
		"initiative": 3,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/druid/oso_de_corteza.png",
		"portrait": "res://art/ui/troops/druid/oso_de_corteza.png",
		"counter_hint": "Frente coriáceo (DEF 7 · MIT 25%) · Amortigua Especiales en bosque/humedad.",
		"description": "Bestia acorazada en corteza viva que ancla la vanguardia y amortigua golpes de élites.",
	},
	"espinas_de_brezo": {
		"id": "espinas_de_brezo",
		"profile_id": "briar_druid",
		"name": "Espinas de Brezo",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 5,
		"defense": 3,
		"power": 7,
		"combat_power": 21,
		"evasion": 5,
		"mitigation": 0.10,
		"initiative": 5,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/druid/espinas_de_brezo.png",
		"portrait": "res://art/ui/troops/druid/espinas_de_brezo.png",
		"counter_hint": "Distancia (+35% vs Frente) · Dardos vegetales de alta cadencia.",
		"description": "Dríadas de zarza que desatan descargas de espinas contra vanguardias pesadas.",
	},
	"acechadores_de_maleza": {
		"id": "acechadores_de_maleza",
		"profile_id": "briar_druid",
		"name": "Acechadores de Maleza",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 3,
		"power": 6,
		"combat_power": 18,
		"evasion": 7,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/druid/acechadores_de_maleza.png",
		"portrait": "res://art/ui/troops/druid/acechadores_de_maleza.png",
		"counter_hint": "Flanco (+40% vs Distancia) · Velocidad 8 e Iniciativa 7.",
		"description": "Depredadores miméticos que emboscan tiradores desde la espesura.",
	},
	"anciano_de_roble": {
		"id": "anciano_de_roble",
		"profile_id": "briar_druid",
		"name": "Anciano de Roble",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 9,
		"power": 6,
		"combat_power": 18,
		"evasion": 1,
		"mitigation": 0.35,
		"initiative": 2,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/druid/anciano_de_roble.png",
		"portrait": "res://art/ui/troops/druid/anciano_de_roble.png",
		"counter_hint": "Acorazada (DEF 9 · MIT 35%) · Baluarte natural ante Especiales/Legendarias.",
		"description": "Ent milenario de madera petrificada que absorbe los choques más brutales.",
	},
	"lobos_de_brezo": {
		"id": "lobos_de_brezo",
		"profile_id": "briar_druid",
		"name": "Lobos de Brezo",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 7,
		"defense": 3,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.05,
		"initiative": 6,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/druid/lobos_de_brezo.png",
		"portrait": "res://art/ui/troops/druid/lobos_de_brezo.png",
		"counter_hint": "Hostigadores (EVA 8 · SPD 7) · Manada esquiva de hostigamiento continuo.",
		"description": "Manada salvaje de brezo que esquiva proyectiles y desgasta la retaguardia.",
	},
	"lanzadores_de_savia": {
		"id": "lanzadores_de_savia",
		"profile_id": "briar_druid",
		"name": "Lanzadores de Savia",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 4,
		"power": 9,
		"combat_power": 27,
		"evasion": 1,
		"mitigation": 0.10,
		"initiative": 2,
		"mana_cost": 26,
		"essence_cost": 10,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/druid/lanzadores_de_savia.png",
		"portrait": "res://art/ui/troops/druid/lanzadores_de_savia.png",
		"counter_hint": "Artillería (PWR 8) · Proyectiles de savia incendiaria contra muros.",
		"description": "Cañones orgánicos de tronco y resina ardiente que quiebran fortificaciones.",
	},
	"guardian_de_arboleda": {
		"id": "guardian_de_arboleda",
		"profile_id": "briar_druid",
		"name": "Guardián de Arboleda",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 6,
		"defense": 6,
		"power": 8,
		"combat_power": 28,
		"evasion": 5,
		"mitigation": 0.25,
		"initiative": 6,
		"mana_cost": 32,
		"essence_cost": 18,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/druid/guardian_de_arboleda.png",
		"portrait": "res://art/ui/troops/druid/guardian_de_arboleda.png",
		"counter_hint": "Especial (Ventana R2-R4) · Equilibrio ágil con MIT 25% e INI 6.",
		"description": "Ciervo espiritual de cornamenta rúnica que domina el pulso intermedio en R2-R4.",
	},
	"coloso_del_bosque": {
		"id": "coloso_del_bosque",
		"profile_id": "briar_druid",
		"name": "Coloso del Bosque",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 3,
		"defense": 9,
		"power": 11,
		"combat_power": 40,
		"evasion": 2,
		"mitigation": 0.30,
		"initiative": 4,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/druid/coloso_del_bosque.png",
		"portrait": "res://art/ui/troops/druid/coloso_del_bosque.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 11, DEF 9 y aura de ruptura +20%.",
		"description": "Titán primigenio de roca y fronda; fuerza imparable para cerrar rondas R3-R4.",
	},
}

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones del Alquimista (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const ALQUIMISTA_TROOP_ORDER: Array[String] = [
	"destilado_viviente",
	"escupidores_de_azufre",
	"saboteadores_de_vial",
	"caparazon_de_bismuto",
	"lanzadores_de_bruma",
	"alambique_de_plaga",
	"maestro_de_crisol",
	"quimera_de_mercurio",
]

const LEGACY_UNIT_ID_ALIASES: Dictionary = {
	"automata_de_plomo": "caparazon_de_bismuto",
	"mortero_de_fosforo": "alambique_de_plaga",
}

const ALQUIMISTA_TROOPS: Dictionary = {
	"destilado_viviente": {
		"id": "destilado_viviente",
		"profile_id": "basalt_alchemist",
		"name": "Destilado Viviente",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 6,
		"power": 6,
		"combat_power": 18,
		"evasion": 3,
		"mitigation": 0.25,
		"initiative": 3,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/alchemist/destilado_viviente.png",
		"portrait": "res://art/ui/troops/alchemist/destilado_viviente.png",
		"counter_hint": "Frente viscoso (DEF 6 · MIT 25%) · Absorbe impacto de Especiales.",
		"description": "Masa alquímica corrosiva que retiene la vanguardia y amortigua golpes de élite.",
	},
	"escupidores_de_azufre": {
		"id": "escupidores_de_azufre",
		"profile_id": "basalt_alchemist",
		"name": "Escupidores de Azufre",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 5,
		"defense": 3,
		"power": 7,
		"combat_power": 21,
		"evasion": 4,
		"mitigation": 0.10,
		"initiative": 5,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/alchemist/escupidores_de_azufre.png",
		"portrait": "res://art/ui/troops/alchemist/escupidores_de_azufre.png",
		"counter_hint": "Distancia (PWR 7 · +35% vs Frente) · Llamaradas sulfurosas.",
		"description": "Salamandras de basalto que escupen chorros incendiarios sobre bloques frontales.",
	},
	"saboteadores_de_vial": {
		"id": "saboteadores_de_vial",
		"profile_id": "basalt_alchemist",
		"name": "Saboteadores de Vial",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 2,
		"power": 6,
		"combat_power": 18,
		"evasion": 7,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/alchemist/saboteadores_de_vial.png",
		"portrait": "res://art/ui/troops/alchemist/saboteadores_de_vial.png",
		"counter_hint": "Flanco (SPD 8 · INI 7 · +40% vs Distancia) · Emboscada ácida.",
		"description": "Homúnculos veloces cargados de frascos volátiles que rompen la retaguardia.",
	},
	"caparazon_de_bismuto": {
		"id": "caparazon_de_bismuto",
		"profile_id": "basalt_alchemist",
		"name": "Caparazón de Bismuto",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 9,
		"power": 6,
		"combat_power": 18,
		"evasion": 1,
		"mitigation": 0.35,
		"initiative": 1,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/alchemist/caparazon_de_bismuto.png",
		"portrait": "res://art/ui/troops/alchemist/caparazon_de_bismuto.png",
		"counter_hint": "Acorazada (DEF 9 · MIT 35%) · Coraza cristalina contra élites.",
		"description": "Gólem cristalino de bismuto iridiscente que refracta y absorbe impactos de élite.",
	},
	"lanzadores_de_bruma": {
		"id": "lanzadores_de_bruma",
		"profile_id": "basalt_alchemist",
		"name": "Lanzadores de Bruma",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 7,
		"defense": 3,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.10,
		"initiative": 6,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/alchemist/lanzadores_de_bruma.png",
		"portrait": "res://art/ui/troops/alchemist/lanzadores_de_bruma.png",
		"counter_hint": "Hostigadores (EVA 8 · SPD 7) · Vapor cáustico y esquiva constante.",
		"description": "Entidades gaseosas tóxicas que esquivan descargas y desordenan líneas.",
	},
	"alambique_de_plaga": {
		"id": "alambique_de_plaga",
		"profile_id": "basalt_alchemist",
		"name": "Alambique de Plaga",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 4,
		"power": 9,
		"combat_power": 27,
		"evasion": 1,
		"mitigation": 0.10,
		"initiative": 2,
		"mana_cost": 26,
		"essence_cost": 10,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/alchemist/alambique_de_plaga.png",
		"portrait": "res://art/ui/troops/alchemist/alambique_de_plaga.png",
		"counter_hint": "Artillería (PWR 9) · Ráfagas alquímicas corrosivas contra muros.",
		"description": "Carro destilador presurizado que proyecta nubes corrosivas sobre fortificaciones.",
	},
	"maestro_de_crisol": {
		"id": "maestro_de_crisol",
		"profile_id": "basalt_alchemist",
		"name": "Maestro de Crisol",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 5,
		"defense": 6,
		"power": 9,
		"combat_power": 29,
		"evasion": 4,
		"mitigation": 0.25,
		"initiative": 5,
		"mana_cost": 32,
		"essence_cost": 16,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/alchemist/maestro_de_crisol.png",
		"portrait": "res://art/ui/troops/alchemist/maestro_de_crisol.png",
		"counter_hint": "Especial (Ventana R2-R4) · Crisol reactivo con MIT 25% y PWR 8.",
		"description": "Caldero rúnico en ebullición que desborda el pulso táctico en R2-R4.",
	},
	"quimera_de_mercurio": {
		"id": "quimera_de_mercurio",
		"profile_id": "basalt_alchemist",
		"name": "Quimera de Mercurio",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 6,
		"defense": 8,
		"power": 11,
		"combat_power": 40,
		"evasion": 5,
		"mitigation": 0.30,
		"initiative": 7,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/alchemist/quimera_de_mercurio.png",
		"portrait": "res://art/ui/troops/alchemist/quimera_de_mercurio.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 11, INI 7, SPD 6 y aura +20%.",
		"description": "Hidra de azogue líquido de altísima iniciativa; letal cerrando rondas R3-R4.",
	},
}

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones de Celestial del Alba (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const CELESTIAL_TROOP_ORDER: Array[String] = [
	"serafin_de_luz",
	"lanzas_de_prisma",
	"centellas_aladas",
	"guardian_astral",
	"destellos_de_alba",
	"farol_de_aurora",
	"trono_de_prisma",
	"solaris_del_cenit",
]

const CELESTIAL_TROOPS: Dictionary = {
	"serafin_de_luz": {
		"id": "serafin_de_luz",
		"profile_id": "dawn_celestial",
		"name": "Serafín de Luz",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 5,
		"defense": 6,
		"power": 6,
		"combat_power": 18,
		"evasion": 4,
		"mitigation": 0.25,
		"initiative": 5,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/celestial/serafin_de_luz.png",
		"portrait": "res://art/ui/troops/celestial/serafin_de_luz.png",
		"counter_hint": "Frente luminoso (DEF 6 · MIT 25% · INI 5) · Sostiene el choque inicial.",
		"description": "Entidad alada radiante que protege la vanguardia y amortigua golpes de élite.",
	},
	"lanzas_de_prisma": {
		"id": "lanzas_de_prisma",
		"profile_id": "dawn_celestial",
		"name": "Lanzas de Prisma",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 6,
		"defense": 3,
		"power": 7,
		"combat_power": 21,
		"evasion": 5,
		"mitigation": 0.10,
		"initiative": 6,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/celestial/lanzas_de_prisma.png",
		"portrait": "res://art/ui/troops/celestial/lanzas_de_prisma.png",
		"counter_hint": "Distancia (PWR 8 · INI 6 · +35% vs Frente) · Haces prismáticos.",
		"description": "Cristal flotante que dispara descargas refractadas de alta precisión.",
	},
	"centellas_aladas": {
		"id": "centellas_aladas",
		"profile_id": "dawn_celestial",
		"name": "Centellas Aladas",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 2,
		"power": 6,
		"combat_power": 18,
		"evasion": 8,
		"mitigation": 0.10,
		"initiative": 8,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/celestial/centellas_aladas.png",
		"portrait": "res://art/ui/troops/celestial/centellas_aladas.png",
		"counter_hint": "Flanco (SPD 8 · EVA 8 · INI 8 · +40% vs Distancia) · Asalto fulgurante.",
		"description": "Aves de fuego solar que desbordan tiradores y dominan todo desempate.",
	},
	"guardian_astral": {
		"id": "guardian_astral",
		"profile_id": "dawn_celestial",
		"name": "Guardián Astral",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 3,
		"defense": 9,
		"power": 6,
		"combat_power": 18,
		"evasion": 2,
		"mitigation": 0.35,
		"initiative": 3,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/celestial/guardian_astral.png",
		"portrait": "res://art/ui/troops/celestial/guardian_astral.png",
		"counter_hint": "Acorazada (DEF 9 · MIT 35%) · Égida astral contra Especiales y Legendarias.",
		"description": "Centinela solar en armadura de oro rúnico que frena impactos devastadores.",
	},
	"destellos_de_alba": {
		"id": "destellos_de_alba",
		"profile_id": "dawn_celestial",
		"name": "Destellos de Alba",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 3,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/celestial/destellos_de_alba.png",
		"portrait": "res://art/ui/troops/celestial/destellos_de_alba.png",
		"counter_hint": "Hostigadores (SPD 8 · EVA 8 · INI 7) · Bandada radiante casi intocable.",
		"description": "Halcones de luz matutina que esquivan proyectiles y hostigan la retaguardia.",
	},
	"farol_de_aurora": {
		"id": "farol_de_aurora",
		"profile_id": "dawn_celestial",
		"name": "Farol de Aurora",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 3,
		"defense": 4,
		"power": 9,
		"combat_power": 27,
		"evasion": 2,
		"mitigation": 0.15,
		"initiative": 3,
		"mana_cost": 26,
		"essence_cost": 10,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/celestial/farol_de_aurora.png",
		"portrait": "res://art/ui/troops/celestial/farol_de_aurora.png",
		"counter_hint": "Artillería (PWR 9 · MIT 15%) · Haz concentrado contra fortificaciones.",
		"description": "Cañón heliocéntrico de anillos dorados que calcina defensas y bloques lentos.",
	},
	"trono_de_prisma": {
		"id": "trono_de_prisma",
		"profile_id": "dawn_celestial",
		"name": "Trono de Prisma",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 5,
		"defense": 7,
		"power": 8,
		"combat_power": 28,
		"evasion": 4,
		"mitigation": 0.25,
		"initiative": 6,
		"mana_cost": 32,
		"essence_cost": 18,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/celestial/trono_de_prisma.png",
		"portrait": "res://art/ui/troops/celestial/trono_de_prisma.png",
		"counter_hint": "Especial (Ventana R2-R4) · PWR 9, DEF 7, MIT 25% e INI 6.",
		"description": "Anillos celestiales en órbita que estabilizan y dominan el pulso en R2-R4.",
	},
	"solaris_del_cenit": {
		"id": "solaris_del_cenit",
		"profile_id": "dawn_celestial",
		"name": "Solaris del Cenit",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 6,
		"defense": 8,
		"power": 10,
		"combat_power": 40,
		"evasion": 4,
		"mitigation": 0.35,
		"initiative": 7,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/celestial/solaris_del_cenit.png",
		"portrait": "res://art/ui/troops/celestial/solaris_del_cenit.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 11, DEF 9, MIT 35%, INI 7 y aura +20%.",
		"description": "Dragón solar soberano del mediodía; incomparable cerrando rondas R3-R4.",
	},
}

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones del Condenado del Abismo (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const ABYSS_TROOP_ORDER: Array[String] = [
	"fauces_de_ceniza",
	"brasa_errante",
	"acechadores_de_fosa",
	"titan_de_escoria",
	"chispas_de_abismo",
	"horno_de_azufre",
	"arconte_de_ceniza",
	"leviatan_del_abismo",
]

const ABYSS_TROOPS: Dictionary = {
	"fauces_de_ceniza": {
		"id": "fauces_de_ceniza",
		"profile_id": "abyss_damned",
		"name": "Fauces de Ceniza",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 7,
		"power": 6,
		"combat_power": 18,
		"evasion": 3,
		"mitigation": 0.25,
		"initiative": 4,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/abyss/fauces_de_ceniza.png",
		"portrait": "res://art/ui/troops/abyss/fauces_de_ceniza.png",
		"counter_hint": "Frente abrasador (DEF 7 · PWR 7 · MIT 25%) · Rompe y retiene vanguardia.",
		"description": "Bestia volcánica de escamas de basalto que muerde la primera línea y amortigua élites.",
	},
	"brasa_errante": {
		"id": "brasa_errante",
		"profile_id": "abyss_damned",
		"name": "Brasa Errante",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 6,
		"defense": 3,
		"power": 7,
		"combat_power": 21,
		"evasion": 5,
		"mitigation": 0.10,
		"initiative": 6,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/abyss/brasa_errante.png",
		"portrait": "res://art/ui/troops/abyss/brasa_errante.png",
		"counter_hint": "Distancia (PWR 8 · INI 6 · +35% vs Frente) · Orbes ígneos continuos.",
		"description": "Espectro de fuego vivo que lanza proyectiles de magma sobre bloques frontales.",
	},
	"acechadores_de_fosa": {
		"id": "acechadores_de_fosa",
		"profile_id": "abyss_damned",
		"name": "Acechadores de Fosa",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 3,
		"power": 6,
		"combat_power": 18,
		"evasion": 7,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/abyss/acechadores_de_fosa.png",
		"portrait": "res://art/ui/troops/abyss/acechadores_de_fosa.png",
		"counter_hint": "Flanco (SPD 8 · PWR 7 · INI 7 · +40% vs Distancia) · Cacería implacable.",
		"description": "Sabuesos infernales veloces que despedazan tiradores y artillería rival.",
	},
	"titan_de_escoria": {
		"id": "titan_de_escoria",
		"profile_id": "abyss_damned",
		"name": "Titán de Escoria",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 9,
		"power": 6,
		"combat_power": 18,
		"evasion": 1,
		"mitigation": 0.35,
		"initiative": 2,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/abyss/titan_de_escoria.png",
		"portrait": "res://art/ui/troops/abyss/titan_de_escoria.png",
		"counter_hint": "Acorazada (DEF 9 · PWR 8 · MIT 35%) · Yunque magmático contra élites.",
		"description": "Coloso de hierro fundido y magma que absorbe castigo extremo de Especiales.",
	},
	"chispas_de_abismo": {
		"id": "chispas_de_abismo",
		"profile_id": "abyss_damned",
		"name": "Chispas de Abismo",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 2,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.10,
		"initiative": 7,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/abyss/chispas_de_abismo.png",
		"portrait": "res://art/ui/troops/abyss/chispas_de_abismo.png",
		"counter_hint": "Hostigadores (SPD 8 · EVA 8 · INI 7) · Enjambre demoníaco evasivo.",
		"description": "Diablillos alados de brasa que esquivan descargas y acosan la retaguardia.",
	},
	"horno_de_azufre": {
		"id": "horno_de_azufre",
		"profile_id": "abyss_damned",
		"name": "Horno de Azufre",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 4,
		"power": 9,
		"combat_power": 27,
		"evasion": 1,
		"mitigation": 0.15,
		"initiative": 2,
		"mana_cost": 26,
		"essence_cost": 10,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/abyss/horno_de_azufre.png",
		"portrait": "res://art/ui/troops/abyss/horno_de_azufre.png",
		"counter_hint": "Artillería (PWR 10 · MIT 15%) · Bombarda infernal demoledora.",
		"description": "Cañón de caldera magmática con el mayor poder bruto de artillería base.",
	},
	"arconte_de_ceniza": {
		"id": "arconte_de_ceniza",
		"profile_id": "abyss_damned",
		"name": "Arconte de Ceniza",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 5,
		"defense": 7,
		"power": 8,
		"combat_power": 28,
		"evasion": 4,
		"mitigation": 0.25,
		"initiative": 6,
		"mana_cost": 32,
		"essence_cost": 18,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/abyss/arconte_de_ceniza.png",
		"portrait": "res://art/ui/troops/abyss/arconte_de_ceniza.png",
		"counter_hint": "Especial (Ventana R2-R4) · PWR 9, DEF 7, MIT 25% e INI 6.",
		"description": "Señor demoníaco de guadaña ardiente que quiebra la resistencia en R2-R4.",
	},
	"leviatan_del_abismo": {
		"id": "leviatan_del_abismo",
		"profile_id": "abyss_damned",
		"name": "Leviatán del Abismo",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 5,
		"defense": 8,
		"power": 11,
		"combat_power": 40,
		"evasion": 3,
		"mitigation": 0.35,
		"initiative": 6,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/abyss/leviatan_del_abismo.png",
		"portrait": "res://art/ui/troops/abyss/leviatan_del_abismo.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 12, DEF 9, MIT 35% y aura +20%.",
		"description": "Dragón volcánico del abismo profundo; fuerza destructiva suprema en R3-R4.",
	},
}

# ---------------------------------------------------------------------------
# Catálogo de 8 Invocaciones de la Ingeniera de Forja (6 Bases + 1 Especial + 1 Legendaria)
# Jugables en R1-R4; preferred_window es orientativa.
# ---------------------------------------------------------------------------
const ENGINEER_TROOP_ORDER: Array[String] = [
	"bastion_mecanico",
	"balista_de_laton",
	"rotores_de_asalto",
	"coloso_de_yunque",
	"ingenios_de_chatarra",
	"canon_de_forja",
	"forjador_automata",
	"titan_de_vapor",
]

const ENGINEER_TROOPS: Dictionary = {
	"bastion_mecanico": {
		"id": "bastion_mecanico",
		"profile_id": "forge_engineer",
		"name": "Bastión Mecánico",
		"role": "base",
		"role_label": "Frente",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 7,
		"power": 6,
		"combat_power": 18,
		"evasion": 2,
		"mitigation": 0.30,
		"initiative": 3,
		"mana_cost": 16,
		"essence_cost": 0,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/engineer/bastion_mecanico.png",
		"portrait": "res://art/ui/troops/engineer/bastion_mecanico.png",
		"counter_hint": "Frente blindado (DEF 7 · MIT 30%) · Oruga con escudo remachado.",
		"description": "Autómata oruga de vanguardia que ancla la línea y amortigua golpes de élites.",
	},
	"balista_de_laton": {
		"id": "balista_de_laton",
		"profile_id": "forge_engineer",
		"name": "Balista de Latón",
		"role": "ranged",
		"role_label": "Distancia",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 4,
		"defense": 4,
		"power": 7,
		"combat_power": 21,
		"evasion": 3,
		"mitigation": 0.10,
		"initiative": 4,
		"mana_cost": 20,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/engineer/balista_de_laton.png",
		"portrait": "res://art/ui/troops/engineer/balista_de_laton.png",
		"counter_hint": "Distancia (PWR 8 · +35% vs Frente) · Virotes de latón en ráfaga.",
		"description": "Plataforma cuadrúpeda de precisión que atraviesa vanguardias pesadas.",
	},
	"rotores_de_asalto": {
		"id": "rotores_de_asalto",
		"profile_id": "forge_engineer",
		"name": "Rotores de Asalto",
		"role": "flank",
		"role_label": "Flanco",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 8,
		"defense": 3,
		"power": 6,
		"combat_power": 18,
		"evasion": 7,
		"mitigation": 0.15,
		"initiative": 7,
		"mana_cost": 18,
		"essence_cost": 6,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/engineer/rotores_de_asalto.png",
		"portrait": "res://art/ui/troops/engineer/rotores_de_asalto.png",
		"counter_hint": "Flanco (SPD 8 · INI 7 · MIT 15% · +40% vs Distancia) · Interceptor aéreo.",
		"description": "Ornito-rotores de relojería que caen en picado sobre tiradores y artillería.",
	},
	"coloso_de_yunque": {
		"id": "coloso_de_yunque",
		"profile_id": "forge_engineer",
		"name": "Coloso de Yunque",
		"role": "base",
		"role_label": "Acorazada",
		"tier": "base",
		"preferred_line": "front",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 10,
		"power": 6,
		"combat_power": 18,
		"evasion": 1,
		"mitigation": 0.40,
		"initiative": 1,
		"mana_cost": 24,
		"essence_cost": 8,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/engineer/coloso_de_yunque.png",
		"portrait": "res://art/ui/troops/engineer/coloso_de_yunque.png",
		"counter_hint": "Acorazada (DEF 10 · MIT 40%) · El mayor blindaje contra Especiales/Legendarias.",
		"description": "Acorazado de caldera y martillo pilón diseñado para resistir lo imposible.",
	},
	"ingenios_de_chatarra": {
		"id": "ingenios_de_chatarra",
		"profile_id": "forge_engineer",
		"name": "Ingenios de Chatarra",
		"role": "flank",
		"role_label": "Hostigadores",
		"tier": "base",
		"preferred_line": "flank",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 7,
		"defense": 3,
		"power": 5,
		"combat_power": 15,
		"evasion": 8,
		"mitigation": 0.10,
		"initiative": 6,
		"mana_cost": 16,
		"essence_cost": 4,
		"food_slots": 1,
		"bond_req": 1,
		"avatar_path": "res://art/ui/troops/engineer/ingenios_de_chatarra.png",
		"portrait": "res://art/ui/troops/engineer/ingenios_de_chatarra.png",
		"counter_hint": "Hostigadores (EVA 8 · SPD 7) · Enjambre de drones mecánicos.",
		"description": "Drones alados y arañas de sierra que esquivan descargas y saturan el flanco.",
	},
	"canon_de_forja": {
		"id": "canon_de_forja",
		"profile_id": "forge_engineer",
		"name": "Cañón de Forja",
		"role": "ranged",
		"role_label": "Artillería",
		"tier": "base",
		"preferred_line": "ranged",
		"preferred_window": "R1-R4",
		"preferred_rounds": [1, 2, 3, 4],
		"speed": 2,
		"defense": 5,
		"power": 9,
		"combat_power": 27,
		"evasion": 1,
		"mitigation": 0.15,
		"initiative": 2,
		"mana_cost": 26,
		"essence_cost": 10,
		"food_slots": 1,
		"bond_req": 2,
		"avatar_path": "res://art/ui/troops/engineer/canon_de_forja.png",
		"portrait": "res://art/ui/troops/engineer/canon_de_forja.png",
		"counter_hint": "Artillería (PWR 10 · DEF 5 · MIT 15%) · Obús de hierro fundido.",
		"description": "Pieza de sitio blindada de alto calibre capaz de demoler muros y bloques.",
	},
	"forjador_automata": {
		"id": "forjador_automata",
		"profile_id": "forge_engineer",
		"name": "Forjador Autómata",
		"role": "special",
		"role_label": "Especial",
		"tier": "special",
		"preferred_line": "any",
		"preferred_window": "R2-R4",
		"preferred_rounds": [2, 3, 4],
		"speed": 5,
		"defense": 7,
		"power": 8,
		"combat_power": 28,
		"evasion": 4,
		"mitigation": 0.25,
		"initiative": 6,
		"mana_cost": 32,
		"essence_cost": 18,
		"food_slots": 2,
		"bond_req": 3,
		"avatar_path": "res://art/ui/troops/engineer/forjador_automata.png",
		"portrait": "res://art/ui/troops/engineer/forjador_automata.png",
		"counter_hint": "Especial (Ventana R2-R4) · DEF 7, PWR 8, MIT 25% e INI 6.",
		"description": "Maestro herrero de latón y vapor que sostiene y potencia el pulso en R2-R4.",
	},
	"titan_de_vapor": {
		"id": "titan_de_vapor",
		"profile_id": "forge_engineer",
		"name": "Titán de Vapor",
		"role": "legendary",
		"role_label": "Legendaria",
		"tier": "legendary",
		"preferred_line": "any",
		"preferred_window": "R3-R4",
		"preferred_rounds": [3, 4],
		"speed": 3,
		"defense": 9,
		"power": 11,
		"combat_power": 40,
		"evasion": 2,
		"mitigation": 0.35,
		"initiative": 4,
		"mana_cost": 42,
		"essence_cost": 28,
		"food_slots": 2,
		"bond_req": 4,
		"avatar_path": "res://art/ui/troops/engineer/titan_de_vapor.png",
		"portrait": "res://art/ui/troops/engineer/titan_de_vapor.png",
		"counter_hint": "Legendaria (Ventana R3-R4) · PWR 11, DEF 9, MIT 35% y aura +20%.",
		"description": "Coloso supremo de calderas presurizadas; demoledor cerrando rondas R3-R4.",
	},
}

static var runtime_essence_overrides: Dictionary = {} # troop_id -> int
static var runtime_weather_overrides: Dictionary = {} # "profile_id|weather_id" -> float
static var runtime_troop_stat_overrides: Dictionary = {} # troop_id -> {stat: val}


static func set_essence_override(troop_id: String, new_cost: int) -> bool:
	var cid := normalize_unit_id(troop_id)
	if _get_base_unit_def(cid).is_empty():
		return false
	runtime_essence_overrides[cid] = clampi(new_cost, 0, 200)
	return true


static func set_weather_mod_override(profile_id: String, weather_id: String, new_mod: float) -> bool:
	if not INVOCATOR_PROFILES.has(profile_id) or not WEATHER_NAMES.has(weather_id):
		return false
	runtime_weather_overrides["%s|%s" % [profile_id, weather_id]] = clampf(new_mod, -0.35, 0.35)
	return true


static func set_troop_stat_override(troop_id: String, stat_key: String, val: Variant) -> bool:
	var cid := normalize_unit_id(troop_id)
	if _get_base_unit_def(cid).is_empty():
		return false
	if not ["power", "combat_power", "defense", "speed", "evasion", "mitigation", "initiative", "essence_cost"].has(stat_key):
		return false
	if not runtime_troop_stat_overrides.has(cid):
		runtime_troop_stat_overrides[cid] = {}
	(runtime_troop_stat_overrides[cid] as Dictionary)[stat_key] = val
	return true


static func clear_runtime_overrides() -> void:
	runtime_essence_overrides.clear()
	runtime_weather_overrides.clear()
	runtime_troop_stat_overrides.clear()


static func export_runtime_overrides() -> Dictionary:
	return {
		"essence": runtime_essence_overrides.duplicate(true),
		"weather": runtime_weather_overrides.duplicate(true),
		"troop_stats": runtime_troop_stat_overrides.duplicate(true),
	}


static func import_runtime_overrides(data: Dictionary) -> void:
	clear_runtime_overrides()
	if data.is_empty():
		return
	var ess: Variant = data.get("essence", {})
	if ess is Dictionary:
		for k in (ess as Dictionary).keys():
			set_essence_override(str(k), int((ess as Dictionary)[k]))
	var weath: Variant = data.get("weather", {})
	if weath is Dictionary:
		for k in (weath as Dictionary).keys():
			var parts := str(k).split("|")
			if parts.size() == 2:
				set_weather_mod_override(parts[0], parts[1], float((weath as Dictionary)[k]))
	var ts: Variant = data.get("troop_stats", {})
	if ts is Dictionary:
		for tid in (ts as Dictionary).keys():
			var sd: Variant = (ts as Dictionary)[tid]
			if sd is Dictionary:
				for sk in (sd as Dictionary).keys():
					set_troop_stat_override(str(tid), str(sk), (sd as Dictionary)[sk])


static func normalize_unit_id(unit_id: String) -> String:
	return str(LEGACY_UNIT_ID_ALIASES.get(unit_id, unit_id))


static func _get_base_unit_def(cid: String) -> Dictionary:
	if NECROMANCER_TROOPS.has(cid):
		return NECROMANCER_TROOPS[cid]
	if DRUID_TROOPS.has(cid):
		return DRUID_TROOPS[cid]
	if ALQUIMISTA_TROOPS.has(cid):
		return ALQUIMISTA_TROOPS[cid]
	if ENGINEER_TROOPS.has(cid):
		return ENGINEER_TROOPS[cid]
	if CELESTIAL_TROOPS.has(cid):
		return CELESTIAL_TROOPS[cid]
	if ABYSS_TROOPS.has(cid):
		return ABYSS_TROOPS[cid]
	if CREATURE_ARCHETYPES.has(cid):
		return CREATURE_ARCHETYPES[cid]
	return {}


static func compute_unit_evasion_pct(td: Dictionary) -> float:
	## Calcula la probabilidad base de Evasión (EVA, 0%..18%) con trade-off inverso frente a MIT:
	## - Hostigadores/Flanco (rápidos/ligeros): mayor EVA (14%..18%) y menor MIT.
	## - Acorazada/Artillería (lentos/pesados): EVA mínima o 0% (0%..2%) y mayor MIT.
	if td.is_empty():
		return 0.04
	if td.has("evasion_pct"):
		return snappedf(clampf(float(td["evasion_pct"]), 0.0, 0.18), 0.01)
	if td.has("eva"):
		return snappedf(clampf(float(td["eva"]) / 100.0, 0.0, 0.18), 0.01)

	var role := str(td.get("role", "front")).to_lower()
	var role_lbl := str(td.get("role_label", "")).to_lower()
	var eva_stat := float(td.get("evasion", 3))
	var spd := float(td.get("speed", 4))
	var mit := float(td.get("mitigation", 0.0))

	var pct := 0.04
	if role_lbl.contains("acoraz") or role_lbl.contains("artiller") or role == "armored" or role == "artillery":
		pct = 0.0 if eva_stat <= 1.0 else 0.02
	elif role_lbl.contains("hostig") or role == "skirmisher":
		pct = clampf(eva_stat * 0.021 + maxf(0.0, spd - 7.0) * 0.01, 0.14, 0.18)
	elif role_lbl.contains("flanco") or role == "flank":
		pct = clampf(eva_stat * 0.02 + maxf(0.0, spd - 7.0) * 0.01, 0.12, 0.16)
	elif role_lbl.contains("distanc") or role == "ranged":
		pct = clampf(eva_stat * 0.018, 0.05, 0.11)
	elif role_lbl.contains("especial") or role == "special":
		pct = clampf(eva_stat * 0.018, 0.05, 0.10)
	elif role_lbl.contains("legend") or role == "legendary":
		pct = clampf((eva_stat - 1.0) * 0.015, 0.02, 0.06)
	else:
		# Frente / base
		pct = clampf((eva_stat - 1.0) * 0.02, 0.02, 0.06)

	# Contraste inverso estricto frente a Mitigación alta
	if mit >= 0.35:
		pct = minf(pct, 0.02)
	elif mit >= 0.30:
		pct = minf(pct, 0.06)
	return snappedf(clampf(pct, 0.0, 0.18), 0.01)


static func get_unit_def(unit_id: String) -> Dictionary:
	var cid := normalize_unit_id(unit_id)
	var base := _get_base_unit_def(cid)
	if base.is_empty():
		return {}
	var has_ess := runtime_essence_overrides.has(cid)
	var has_stat := runtime_troop_stat_overrides.has(cid)
	var merged := base.duplicate()
	if has_stat:
		var sd: Dictionary = runtime_troop_stat_overrides[cid]
		for k in sd.keys():
			merged[k] = sd[k]
	if has_ess:
		merged["essence_cost"] = int(runtime_essence_overrides[cid])
	var eva_pct := compute_unit_evasion_pct(merged)
	merged["evasion_pct"] = eva_pct
	merged["eva"] = int(round(eva_pct * 100.0))
	return merged


static func get_profile_troop_order(profile_id: String) -> Array[String]:
	if profile_id == "ash_necromancer":
		return NECROMANCER_TROOP_ORDER
	if profile_id == "briar_druid":
		return DRUID_TROOP_ORDER
	if profile_id == "basalt_alchemist":
		return ALQUIMISTA_TROOP_ORDER
	if profile_id == "forge_engineer":
		return ENGINEER_TROOP_ORDER
	if profile_id == "dawn_celestial":
		return CELESTIAL_TROOP_ORDER
	if profile_id == "abyss_damned":
		return ABYSS_TROOP_ORDER
	return ARCHETYPE_ORDER


static func get_profile_troops(profile_id: String) -> Dictionary:
	if profile_id == "ash_necromancer":
		return NECROMANCER_TROOPS
	if profile_id == "briar_druid":
		return DRUID_TROOPS
	if profile_id == "basalt_alchemist":
		return ALQUIMISTA_TROOPS
	if profile_id == "forge_engineer":
		return ENGINEER_TROOPS
	if profile_id == "dawn_celestial":
		return CELESTIAL_TROOPS
	if profile_id == "abyss_damned":
		return ABYSS_TROOPS
	return CREATURE_ARCHETYPES

# ---------------------------------------------------------------------------
# Construcciones de la Base del Clan
# ---------------------------------------------------------------------------
const CLAN_BUILDINGS: Dictionary = {
	"granary": {
		"id": "granary",
		"name": "Granero de Ceniza",
		"resource": "food",
		"max_level": 5,
		"base_cost": {"food": 25, "stone": 10, "wood": 10},
		"effect_summary": "+3 límite base de invocaciones y +6 Alimento/ciclo por nivel.",
	},
	"bastion": {
		"id": "bastion",
		"name": "Bastión de Basalto",
		"resource": "stone",
		"max_level": 5,
		"base_cost": {"food": 10, "stone": 28, "wood": 12},
		"effect_summary": "+8% defensa global en todas tus regiones y +1 Vínculo máximo por nivel.",
	},
	"caravan": {
		"id": "caravan",
		"name": "Caravana de Brezo",
		"resource": "wood",
		"max_level": 5,
		"base_cost": {"food": 10, "stone": 12, "wood": 26},
		"effect_summary": "+1 Carreta máx., +15% rendimiento terrestre y -6% riesgo de emboscada por nivel.",
	},
	"dock": {
		"id": "dock",
		"name": "Muelle de Ceniza",
		"resource": "wood",
		"max_level": 5,
		"base_cost": {"food": 8, "stone": 16, "wood": 28},
		"effect_summary": "Habilita rutas marítimas, +1 Barco máx. y -8% riesgo marítimo por nivel.",
	},
}

const BUILDING_ORDER: Array[String] = ["granary", "bastion", "caravan", "dock"]

# ---------------------------------------------------------------------------
# Estandartes de Clan personalizables, requisitos de fundación y validadores
# ---------------------------------------------------------------------------
const CLAN_FOUNDING_MIN_CYCLE := 1
const CLAN_FOUNDING_MIN_REGIONS := 1
const CLAN_FOUNDING_MIN_GOLD := 20
const CLAN_FOUNDING_MIN_BOND := 2

const BANNER_SHAPE_ORDER: Array[String] = ["shield", "pennant", "diamond", "crest", "hexagon"]
const BANNER_SHAPES: Dictionary = {
	"shield": "Escudo Clásico",
	"pennant": "Pendón de Guerra",
	"diamond": "Rombo Rúnico",
	"crest": "Blasón Curvo",
	"hexagon": "Sello Hexagonal",
}

const CLAN_BANNER_ORDER: Array[String] = [
	"banner_nexus",
	"banner_base",
	"banner_necromancer",
	"banner_druid",
	"banner_alchemist",
	"banner_engineer",
	"banner_celestial",
	"banner_abyss",
]

const CLAN_BANNERS: Dictionary = {
	"banner_nexus": {"id": "banner_nexus", "name": "Sello del Nexo", "icon_path": "res://art/ui/icon_nexus.svg"},
	"banner_base": {"id": "banner_base", "name": "Torre del Bastión", "icon_path": "res://art/ui/icon_base.svg"},
	"banner_necromancer": {"id": "banner_necromancer", "name": "Linterna de Ceniza", "icon_path": "res://art/ui/emblems/emblem_ash_necromancer.png"},
	"banner_druid": {"id": "banner_druid", "name": "Raíces de Brezo", "icon_path": "res://art/ui/emblems/emblem_briar_druid.png"},
	"banner_alchemist": {"id": "banner_alchemist", "name": "Crisol de Basalto", "icon_path": "res://art/ui/emblems/emblem_basalt_alchemist.png"},
	"banner_engineer": {"id": "banner_engineer", "name": "Yunque de Forja", "icon_path": "res://art/ui/emblems/emblem_forge_engineer.png"},
	"banner_celestial": {"id": "banner_celestial", "name": "Estrella del Alba", "icon_path": "res://art/ui/emblems/emblem_dawn_celestial.png"},
	"banner_abyss": {"id": "banner_abyss", "name": "Corona del Abismo", "icon_path": "res://art/ui/emblems/emblem_abyss_damned.png"},
}

const BANNER_COLOR_PRESETS: Array[Dictionary] = [
	{"name": "Carbón", "hex": "#2A2420"},
	{"name": "Sangre", "hex": "#6E2323"},
	{"name": "Espectral", "hex": "#234C52"},
	{"name": "Brezo", "hex": "#2F4A2D"},
	{"name": "Ámbar", "hex": "#7D5324"},
	{"name": "Vacío", "hex": "#4A2E5E"},
	{"name": "Oro Grabado", "hex": "#C99A3B"},
	{"name": "Pergamino", "hex": "#DDD2BD"},
]


static func get_clan_banner(banner_id: String) -> Dictionary:
	if CLAN_BANNERS.has(banner_id):
		return CLAN_BANNERS[banner_id]
	return CLAN_BANNERS["banner_nexus"]


static func normalize_banner_config(raw: Dictionary) -> Dictionary:
	var shape := str(raw.get("banner_shape", "shield"))
	if not BANNER_SHAPES.has(shape):
		shape = "shield"
	var sym := str(raw.get("banner_symbol", "banner_nexus"))
	if not CLAN_BANNERS.has(sym):
		sym = "banner_nexus"
	var p_hex := str(raw.get("primary_color", "#234C52")).strip_edges()
	if not Color.html_is_valid(p_hex):
		p_hex = "#234C52"
	var s_hex := str(raw.get("secondary_color", "#C99A3B")).strip_edges()
	if not Color.html_is_valid(s_hex):
		s_hex = "#C99A3B"
	return {
		"banner_shape": shape,
		"banner_symbol": sym,
		"primary_color": p_hex,
		"secondary_color": s_hex,
	}


static func generate_player_id_from_alias(alias: String) -> String:
	var low := alias.strip_edges().to_lower()
	var rx := RegEx.new()
	rx.compile("[^a-z0-9_\\-]")
	var slug := rx.sub(low.replace(" ", "_"), "", true)
	while slug.contains("__"):
		slug = slug.replace("__", "_")
	slug = slug.trim_prefix("_").trim_suffix("_")
	if slug.length() < 2:
		slug = "invocador_01"
	if slug.length() > 20:
		slug = slug.substr(0, 20)
	return slug


static func validate_player_id(raw_id: String) -> Dictionary:
	var pid := raw_id.strip_edges()
	if pid.length() < 2 or pid.length() > 24:
		return {"ok": false, "value": pid, "reason": "El player_id debe tener entre 2 y 24 caracteres."}
	var rx := RegEx.new()
	rx.compile("^[A-Za-z0-9_\\-]+$")
	if rx.search(pid) == null:
		return {"ok": false, "value": pid, "reason": "El player_id solo admite letras, números, '_' y '-'."}
	return {"ok": true, "value": pid, "reason": ""}


static func validate_clan_name(raw_name: String) -> Dictionary:
	var cname := raw_name.strip_edges()
	if cname.length() < 3 or cname.length() > 28:
		return {"ok": false, "value": cname, "reason": "El nombre del clan debe tener entre 3 y 28 caracteres."}
	return {"ok": true, "value": cname, "reason": ""}


static func validate_clan_tag(raw_tag: String) -> Dictionary:
	var tag := raw_tag.strip_edges().to_upper()
	if tag.length() < 2 or tag.length() > 3:
		return {"ok": false, "value": tag, "reason": "Las siglas del clan deben tener exactamente 2 o 3 letras (A-Z)."}
	var rx := RegEx.new()
	rx.compile("^[A-Z]{2,3}$")
	if rx.search(tag) == null:
		return {"ok": false, "value": tag, "reason": "Las siglas del clan solo admiten 2 o 3 letras alfabéticas (A-Z)."}
	return {"ok": true, "value": tag, "reason": ""}

# ---------------------------------------------------------------------------
# Clanes Socios (comercio espejo: sus reservas NO disminuyen al enviarte recursos)
# ---------------------------------------------------------------------------
static func create_initial_partner_clans() -> Dictionary:
	return {
		"pacto_trigo": {
			"id": "pacto_trigo",
			"name": "Pacto del Trigo",
			"reserve": {"food": 120, "stone": 45, "wood": 40, "gold": 60},
			"mirrored_sent": {"food": 0, "stone": 0, "wood": 0, "gold": 0},
		},
		"liga_bruma": {
			"id": "liga_bruma",
			"name": "Liga de Bruma",
			"reserve": {"food": 75, "stone": 140, "wood": 115, "gold": 95},
			"mirrored_sent": {"food": 0, "stone": 0, "wood": 0, "gold": 0},
		},
	}


# ---------------------------------------------------------------------------
# Rutas comerciales de clan (vinculadas a región productora del clan socio)
# ---------------------------------------------------------------------------
static func create_initial_trade_routes() -> Array[Dictionary]:
	return [
		{
			"id": "route_salobre_mar",
			"name": "Travesía de Bruma (Marítima)",
			"partner_clan_id": "liga_bruma",
			"producer_region_id": "puerto_salobre",
			"player_hub_id": "bastion_ceniza",
			"mode": "sea",
			"resource": "wood",
			"base_amount": 9,
			"base_gold": 10,
			"sea_exposure_regions": ["bosque_tinta", "puente_caravana"],
			"enabled": true,
			"last_producer_active": true,
		},
		{
			"id": "route_ocre_larga",
			"name": "Ruta del Ocre (Larga Terrestre)",
			"partner_clan_id": "liga_bruma",
			"producer_region_id": "minas_ocre",
			"player_hub_id": "bastion_ceniza",
			"mode": "land",
			"resource": "stone",
			"base_amount": 9,
			"base_gold": 8,
			"sea_exposure_regions": [],
			"enabled": true,
			"last_producer_active": true,
		},
		{
			"id": "route_trigo_corta",
			"name": "Senda del Trigo (Corta Adyacente)",
			"partner_clan_id": "pacto_trigo",
			"producer_region_id": "valles_trigo",
			"player_hub_id": "campos_pavesa",
			"mode": "land",
			"resource": "food",
			"base_amount": 10,
			"base_gold": 4,
			"sea_exposure_regions": [],
			"enabled": true,
			"last_producer_active": true,
		},
	]


# ---------------------------------------------------------------------------
# Biomas canónicos (6), Clima dinámico, Ciclo Día/Noche y Afinidades por Invocador
# ---------------------------------------------------------------------------
const CANONICAL_BIOME_ORDER: Array[String] = [
	"forest",
	"plains",
	"mountain",
	"desert",
	"coast",
	"marsh",
	"snow",
	"tundra",
	"volcano",
	"ash",
]

const BIOME_CONFIGS: Dictionary = {
	"forest": {
		"id": "forest",
		"name": "Bosque",
		"fill": Color("#283024"),
		"shade": Color("#1D241B"),
		"relief": "forest",
		"allows_port": false,
		"primary_resources": "Madera + Alimento",
	},
	"plains": {
		"id": "plains",
		"name": "Llanura",
		"fill": Color("#383127"),
		"shade": Color("#2A241C"),
		"relief": "plains",
		"allows_port": false,
		"gold_yield_bonus": 2,
		"primary_resources": "Alimento + Oro",
	},
	"mountain": {
		"id": "mountain",
		"name": "Montaña",
		"fill": Color("#342C29"),
		"shade": Color("#251F1D"),
		"relief": "mountain",
		"allows_port": false,
		"crystal_yield_bonus": 2,
		"primary_resources": "Piedra + Cristal menor",
	},
	"desert": {
		"id": "desert",
		"name": "Desierto",
		"fill": Color("#4C3A24"),
		"shade": Color("#362818"),
		"relief": "desert",
		"allows_port": false,
		"crystal_yield_bonus": 6,
		"primary_resources": "Cristal alto + Piedra/Oro",
	},
	"coast": {
		"id": "coast",
		"name": "Costa",
		"fill": Color("#24393B"),
		"shade": Color("#19292B"),
		"relief": "coast",
		"allows_port": true,
		"allows_naval_landing": true,
		"trade_bonus": 0.15,
		"primary_resources": "Alimento + Madera + Comercio/Naval",
	},
	"marsh": {
		"id": "marsh",
		"name": "Pantano",
		"fill": Color("#223029"),
		"shade": Color("#17221D"),
		"relief": "marsh",
		"allows_port": false,
		"eva_def_bonus": 0.04,
		"march_penalty": true,
		"primary_resources": "Esencia + Alimento (Emboscada +EVA)",
	},
	"snow": {
		"id": "snow",
		"name": "Nieve",
		"fill": Color("#4D5B66"),
		"shade": Color("#35414A"),
		"relief": "snow_peaks",
		"allows_port": false,
		"fixed_snow": true,
		"crystal_yield_bonus": 3,
		"siege_attrition_bonus": 0.08,
		"primary_resources": "Cristal/Esencia glaciar (Desgaste asedio)",
	},
	"tundra": {
		"id": "tundra",
		"name": "Tundra",
		"fill": Color("#3B454B"),
		"shade": Color("#2A3237"),
		"relief": "tundra",
		"allows_port": false,
		"primary_resources": "Piedra + Alimento (Transición fría)",
	},
	"volcano": {
		"id": "volcano",
		"name": "Volcán",
		"fill": Color("#3E2320"),
		"shade": Color("#2A1715"),
		"relief": "volcano",
		"allows_port": false,
		"crystal_yield_bonus": 3,
		"thermal_hazard": true,
		"siege_attrition_bonus": 0.06,
		"primary_resources": "Piedra/Obsidiana + Esencia alta (Peligro térmico)",
	},
	"ash": {
		"id": "ash",
		"name": "Ceniza",
		"fill": Color("#352F33"),
		"shade": Color("#252024"),
		"relief": "ash",
		"allows_port": false,
		"gold_yield_bonus": 4,
		"mit_bonus": 0.05,
		"ring_attrition": 0.04,
		"primary_resources": "Piedra + Oro/Minerales (Anillo +MIT)",
	},
	# Alias retrocompatibles con snapshots JSON v4 anteriores (no son biomas separados)
	"ash_plains": {
		"id": "plains",
		"name": "Llanura",
		"fill": Color("#383127"),
		"shade": Color("#2A241C"),
		"relief": "plains",
		"allows_port": false,
	},
	"coast_marsh": {
		"id": "coast",
		"name": "Costa",
		"fill": Color("#24393B"),
		"shade": Color("#19292B"),
		"relief": "coast",
		"allows_port": true,
		"allows_naval_landing": true,
		"trade_bonus": 0.15,
	},
	"snow_tundra": {
		"id": "snow",
		"name": "Nieve",
		"fill": Color("#4D5B66"),
		"shade": Color("#35414A"),
		"relief": "snow_peaks",
		"allows_port": false,
		"fixed_snow": true,
		"crystal_yield_bonus": 3,
		"siege_attrition_bonus": 0.08,
	},
	"ruins_ash": {
		"id": "ash",
		"name": "Ceniza",
		"fill": Color("#352F33"),
		"shade": Color("#252024"),
		"relief": "ash",
		"allows_port": false,
		"gold_yield_bonus": 4,
		"mit_bonus": 0.05,
		"ring_attrition": 0.04,
	},
	"rift": {
		"id": "ash",
		"name": "Ceniza",
		"fill": Color("#352F33"),
		"shade": Color("#252024"),
		"relief": "ash",
		"allows_port": false,
	},
	"badlands": {
		"id": "ash",
		"name": "Ceniza",
		"fill": Color("#352F33"),
		"shade": Color("#252024"),
		"relief": "ash",
		"allows_port": false,
	},
}

const FIXED_SNOW_PEAK_REGION_IDS: Array[String] = [
	"paso_huesos",
	"pico_ceniza",
	"montes_dolor",
]

const WEATHER_ORDER: Array[String] = ["sun", "rain", "cloudy", "snow"]
const WEATHER_NAMES: Dictionary = {
	"sun": "Sol",
	"rain": "Lluvia",
	"cloudy": "Nublado",
	"snow": "Nieve",
}

const TIME_OF_DAY_ORDER: Array[String] = ["day", "night"]
const TIME_OF_DAY_NAMES: Dictionary = {
	"day": "Día",
	"night": "Noche",
}

# Modificadores de afinidad de terreno por invocador (+3% / -2% / 0%) sobre los 10 biomas independientes
const INVOCATOR_TERRAIN_AFFINITIES: Dictionary = {
	"ash_necromancer": {
		"forest": -0.02,
		"plains": 0.0,
		"mountain": 0.0,
		"desert": -0.02,
		"coast": 0.0,
		"marsh": 0.01,
		"snow": 0.03,
		"tundra": 0.02,
		"volcano": -0.02,
		"ash": 0.01,
	},
	"briar_druid": {
		"forest": 0.03,
		"plains": 0.0,
		"mountain": -0.02,
		"desert": -0.02,
		"coast": 0.0,
		"marsh": 0.02,
		"snow": -0.02,
		"tundra": -0.01,
		"volcano": -0.02,
		"ash": 0.0,
	},
	"basalt_alchemist": {
		"forest": 0.0,
		"plains": 0.0,
		"mountain": -0.02,
		"desert": 0.03,
		"coast": 0.03,
		"marsh": 0.03,
		"snow": 0.0,
		"tundra": 0.0,
		"volcano": -0.02,
		"ash": -0.02,
	},
	"forge_engineer": {
		"forest": 0.0,
		"plains": 0.0,
		"mountain": 0.0,
		"desert": 0.02,
		"coast": -0.02,
		"marsh": -0.02,
		"snow": -0.02,
		"tundra": -0.01,
		"volcano": 0.02,
		"ash": 0.03,
	},
	"dawn_celestial": {
		"forest": 0.0,
		"plains": 0.03,
		"mountain": -0.02,
		"desert": 0.03,
		"coast": 0.01,
		"marsh": -0.01,
		"snow": -0.02,
		"tundra": -0.01,
		"volcano": -0.01,
		"ash": 0.0,
	},
	"abyss_damned": {
		"forest": 0.0,
		"plains": -0.02,
		"mountain": 0.03,
		"desert": 0.02,
		"coast": -0.02,
		"marsh": -0.02,
		"snow": 0.0,
		"tundra": 0.01,
		"volcano": 0.03,
		"ash": 0.01,
	},
}

# Modificadores climáticos por invocador (solo fuerza del choque y desgaste de tropas)
const INVOCATOR_WEATHER_AFFINITIES: Dictionary = {
	"ash_necromancer": {"sun": -0.10, "rain": -0.05, "cloudy": 0.0, "snow": 0.10},
	"briar_druid": {"sun": -0.05, "rain": 0.10, "cloudy": 0.0, "snow": -0.10},
	"basalt_alchemist": {"sun": 0.0, "rain": -0.05, "cloudy": -0.10, "snow": 0.10},
	"forge_engineer": {"sun": 0.10, "rain": -0.05, "cloudy": 0.0, "snow": -0.10},
	"dawn_celestial": {"sun": 0.10, "rain": 0.0, "cloudy": -0.05, "snow": -0.10},
	"abyss_damned": {"sun": -0.10, "rain": -0.05, "cloudy": 0.10, "snow": 0.0},
}

# Reparto multi-luna equilibrado (2 Noche / 2 Día / 2 Neutros) y reacción a Eclipses Erráticos
const INVOCATOR_LUNAR_ALIGNMENT: Dictionary = {
	"ash_necromancer": {
		"group": "night",
		"label": "Noche",
		"day": -0.02,
		"night": 0.04,
		"convergence": 0.02,
		"eclipse": 0.08,
	},
	"abyss_damned": {
		"group": "night",
		"label": "Noche",
		"day": -0.02,
		"night": 0.04,
		"convergence": 0.02,
		"eclipse": 0.08,
	},
	"dawn_celestial": {
		"group": "day",
		"label": "Día",
		"day": 0.04,
		"night": -0.02,
		"convergence": 0.01,
		"eclipse": -0.04,
	},
	"briar_druid": {
		"group": "day",
		"label": "Día",
		"day": 0.04,
		"night": -0.02,
		"convergence": 0.01,
		"eclipse": -0.04,
	},
	"basalt_alchemist": {
		"group": "neutral",
		"label": "Neutro",
		"day": 0.0,
		"night": 0.0,
		"convergence": 0.03,
		"eclipse": 0.03,
	},
	"forge_engineer": {
		"group": "neutral",
		"label": "Neutro",
		"day": 0.0,
		"night": 0.0,
		"convergence": 0.03,
		"eclipse": 0.03,
	},
}


static func get_lunar_alignment_info(profile_id: String) -> Dictionary:
	return INVOCATOR_LUNAR_ALIGNMENT.get(profile_id, {
		"group": "neutral",
		"label": "Neutro",
		"day": 0.0,
		"night": 0.0,
		"convergence": 0.0,
		"eclipse": 0.0,
	})


static func get_lunar_affinity_mod(profile_id: String, time_of_day: String = "day", lunar_state: String = "") -> float:
	var info := get_lunar_alignment_info(profile_id)
	var key := lunar_state.strip_edges().to_lower()
	if key == "" or not info.has(key):
		key = "night" if time_of_day == "night" else "day"
	return float(info.get(key, 0.0))


static func normalize_biome_id(raw_biome: String) -> String:
	match raw_biome:
		"forest":
			return "forest"
		"plains", "ash_plains":
			return "plains"
		"mountain":
			return "mountain"
		"desert", "dunes":
			return "desert"
		"coast", "coast_marsh":
			return "coast"
		"marsh":
			return "marsh"
		"snow", "snow_tundra":
			return "snow"
		"tundra":
			return "tundra"
		"volcano":
			return "volcano"
		"ash", "ruins_ash", "rift", "badlands", "ruins":
			return "ash"
		_:
			return "plains"


static func get_biome_crystal_yield(raw_biome: String) -> int:
	var cid := normalize_biome_id(raw_biome)
	if cid == "desert":
		return 6
	if cid == "snow" or cid == "volcano":
		return 3
	if cid == "mountain" or cid == "ash":
		return 2
	return 1


static func get_biome_gold_yield(raw_biome: String) -> int:
	var cid := normalize_biome_id(raw_biome)
	var cfg: Dictionary = BIOME_CONFIGS.get(cid, {})
	return int(cfg.get("gold_yield_bonus", 0))


static func is_biome_port_allowed(raw_biome: String) -> bool:
	var cid := normalize_biome_id(raw_biome)
	return cid == "coast"


static func get_biome_display_name(raw_biome: String) -> String:
	var cid := normalize_biome_id(raw_biome)
	return str((BIOME_CONFIGS.get(cid, BIOME_CONFIGS["plains"]) as Dictionary)["name"])


static func get_terrain_affinity_mod(profile_id: String, raw_biome: String) -> float:
	var cid := normalize_biome_id(raw_biome)
	var table: Dictionary = INVOCATOR_TERRAIN_AFFINITIES.get(profile_id, {})
	return float(table.get(cid, 0.0))


static func get_weather_affinity_mod(profile_id: String, weather_id: String) -> float:
	var ov_key := "%s|%s" % [profile_id, weather_id]
	if runtime_weather_overrides.has(ov_key):
		return float(runtime_weather_overrides[ov_key])
	var table: Dictionary = INVOCATOR_WEATHER_AFFINITIES.get(profile_id, {})
	return float(table.get(weather_id, 0.0))


const MACRO_ZONES: Dictionary = {
	"bosques_tinta": {"id": "bosques_tinta", "name": "Bosques de Tinta", "biome": "forest"},
	"cuenca_ceniza": {"id": "cuenca_ceniza", "name": "Cuenca de Ceniza", "biome": "plains"},
	"marismas_golfo": {"id": "marismas_golfo", "name": "Golfo y Costas de Bruma", "biome": "coast"},
	"cienagas_bruma": {"id": "cienagas_bruma", "name": "Pantanos del Estuario", "biome": "marsh"},
	"sierra_agonia": {"id": "sierra_agonia", "name": "Sierra de Basalto", "biome": "mountain"},
	"cumbres_heladas": {"id": "cumbres_heladas", "name": "Cumbres Heladas · Picos del Norte", "biome": "snow"},
	"estepa_tundra": {"id": "estepa_tundra", "name": "Tundra del Norte", "biome": "tundra"},
	"caldera_volcan": {"id": "caldera_volcan", "name": "Caldera del Volcán", "biome": "volcano"},
	"falla_vacio": {"id": "falla_vacio", "name": "Anillo de Ceniza", "biome": "ash"},
	"paramos_caravana": {"id": "paramos_caravana", "name": "Desierto de Cristal", "biome": "desert"},
}

# ---------------------------------------------------------------------------
# 16 Macro-Regiones y 48 Subzonas Tácticas (Control Parcial vs Control Completo)
# ---------------------------------------------------------------------------
static func _make_macro_region(
	mr_id: String,
	mr_name: String,
	biome_id: String,
	region_ids: Array[String],
	sub_specs: Array[Dictionary],
	bonus: Dictionary
) -> Dictionary:
	var subzones: Dictionary = {}
	var owners_seen: Dictionary = {}
	for sp in sub_specs:
		var sk := str(sp["key"])
		var s_owner := str(sp.get("owner", "neutral"))
		owners_seen[s_owner] = true
		subzones[sk] = {
			"key": sk,
			"name": str(sp["name"]),
			"region_id": str(sp["region_id"]),
			"owner": s_owner,
			"base_resource": str(sp.get("base_resource", "stone")),
			"amount": int(sp.get("amount", 1)),
			"siege_banners": {},
		}
	var is_full := (owners_seen.size() == 1 and not owners_seen.has("neutral"))
	var dom_clan := str(owners_seen.keys()[0]) if is_full else "neutral"
	return {
		"id": mr_id,
		"name": mr_name,
		"biome": biome_id,
		"region_ids": region_ids,
		"subzones": subzones,
		"full_control": is_full,
		"dominant_clan_id": dom_clan,
		"full_control_bonus": bonus,
	}


static func create_initial_macro_regions() -> Array[Dictionary]:
	## 16 Macro-Regiones y 48 subzonas tácticas escaladas por valor estratégico:
	## - Periferia (1-2 subzonas): control rápido y bono modesto (+1/+2 Maná, +4/+6 Esencia).
	## - Anillo intermedio (3 subzonas): bono sólido (+3 Maná, +10 Esencia, +20% Def).
	## - Corazón Central (4 subzonas): más difícil de unificar, MEJORES bonos (+4/+5 Maná, +14..+18 Esencia, +25..30% Def).
	return [
		# --- PERIFERIA OESTE (2 subzonas · Bono modesto) ---
		_make_macro_region(
			"mr_bastion_ceniza", "Bastión de Ceniza", "plains", ["bastion_ceniza"],
			[
				{"key": "subzone_a", "name": "Ciudadela de Ceniza", "region_id": "bastion_ceniza", "owner": "clan_circulo_ceniza", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Muelles de Tinta", "region_id": "bastion_ceniza", "owner": "clan_circulo_ceniza", "base_resource": "wood", "amount": 1},
			],
			{"mana": 2, "essence": 6, "extra_resource": "stone", "extra_amount": 1, "defense_bonus": 0.15, "prod_bonus": 0.05, "label": "+2 Maná, +1 Piedra, +6 Esencia, +15% Def"}
		),
		# --- ANILLO INTERMEDIO OESTE (3 subzonas · Bono alto) ---
		_make_macro_region(
			"mr_llanuras_pavesa", "Llanuras de Pavesa", "plains", ["campos_pavesa"],
			[
				{"key": "subzone_a", "name": "Campos Altos", "region_id": "campos_pavesa", "owner": "clan_circulo_ceniza", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Vega de Pavesa", "region_id": "campos_pavesa", "owner": "clan_circulo_ceniza", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Linde del Brezo", "region_id": "campos_pavesa", "owner": "clan_circulo_ceniza", "base_resource": "wood", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "wood", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Madera, +10 Esencia, +20% Def"}
		),
		_make_macro_region(
			"mr_bosques_tinta", "Bosques de Tinta", "forest", ["bosque_tinta", "espesura_oscura"],
			[
				{"key": "subzone_a", "name": "Espesura Costera", "region_id": "bosque_tinta", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Claro del Carbón", "region_id": "bosque_tinta", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Bosque Profundo", "region_id": "espesura_oscura", "owner": "neutral", "base_resource": "wood", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "wood", "extra_amount": 2, "defense_bonus": 0.25, "prod_bonus": 0.10, "label": "+3 Maná, +2 Madera, +10 Esencia, +25% Def"}
		),
		# --- PERIFERIA NOROESTE (2 subzonas · Bono modesto) ---
		_make_macro_region(
			"mr_cabo_norte", "Cabo y Valles del Trigo", "forest", ["cabo_ceniza", "valles_trigo"],
			[
				{"key": "subzone_a", "name": "Puerto del Cabo", "region_id": "cabo_ceniza", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Heras del Trigo", "region_id": "valles_trigo", "owner": "pacto_trigo", "base_resource": "food", "amount": 1},
			],
			{"mana": 2, "essence": 6, "extra_resource": "wood", "extra_amount": 1, "defense_bonus": 0.15, "prod_bonus": 0.05, "label": "+2 Maná, +1 Madera, +6 Esencia, +15% Def"}
		),
		# --- ANILLO INTERMEDIO NOROESTE Y SUROESTE (3 subzonas · Bono alto) ---
		_make_macro_region(
			"mr_graneros_brezo", "Tierras del Brezo", "forest", ["aldea_brezo", "molinos_bruma"],
			[
				{"key": "subzone_a", "name": "Aserradero del Brezo", "region_id": "aldea_brezo", "owner": "pacto_trigo", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Vega de Molinos", "region_id": "molinos_bruma", "owner": "pacto_trigo", "base_resource": "food", "amount": 1},
				{"key": "subzone_c", "name": "Pinar de Escarcha", "region_id": "molinos_bruma", "owner": "pacto_trigo", "base_resource": "wood", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "wood", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Madera, +10 Esencia, +20% Def"}
		),
		_make_macro_region(
			"mr_marismas_golfo", "Marismas del Lamento", "marsh", ["ensenada_gris", "marismas_lamento"],
			[
				{"key": "subzone_a", "name": "Ensenada Gris", "region_id": "ensenada_gris", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Ciénaga Oscura", "region_id": "marismas_lamento", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Estuario Sur", "region_id": "marismas_lamento", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "wood", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Madera, +10 Esencia, +20% Def"}
		),
		# --- CORAZÓN CENTRAL DE ZORA (Macro-Regiones × 4 subzonas · MEJORES BONOS) ---
		_make_macro_region(
			"mr_valles_bruma", "Valles de las Brumas", "marsh", ["valle_brumas", "cuenca_olvido"],
			[
				{"key": "subzone_a", "name": "Valle Nebuloso", "region_id": "valle_brumas", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Colinas de Ceniza", "region_id": "valle_brumas", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Cuenca Hundida", "region_id": "cuenca_olvido", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_d", "name": "Ribera del Olvido", "region_id": "cuenca_olvido", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 4, "essence": 15, "extra_resource": "wood", "extra_amount": 3, "defense_bonus": 0.25, "prod_bonus": 0.15, "label": "+4 Maná, +3 Madera, +15 Esencia, +25% Def, +15% Prod"}
		),
		_make_macro_region(
			"mr_cruce_caravana", "Cruce de Caravanas", "plains", ["puente_caravana", "puente_osario"],
			[
				{"key": "subzone_a", "name": "Puente de Caravana", "region_id": "puente_caravana", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Peaje Fluvial", "region_id": "puente_caravana", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Puente del Osario", "region_id": "puente_osario", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_d", "name": "Paso del Mercader", "region_id": "puente_osario", "owner": "neutral", "base_resource": "wood", "amount": 1},
			],
			{"mana": 5, "essence": 16, "extra_resource": "wood", "extra_amount": 3, "defense_bonus": 0.25, "prod_bonus": 0.15, "label": "+5 Maná, +3 Madera, +16 Esencia, +25% Def, +15% Prod"}
		),
		_make_macro_region(
			"mr_vados_basalto", "Vados de Basalto", "tundra", ["vado_norte", "cantera_basalto"],
			[
				{"key": "subzone_a", "name": "Vado del Norte", "region_id": "vado_norte", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Hoya Helada", "region_id": "vado_norte", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Riscos de Basalto", "region_id": "cantera_basalto", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_d", "name": "Tajo de la Cantera", "region_id": "cantera_basalto", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
			],
			{"mana": 4, "essence": 15, "extra_resource": "stone", "extra_amount": 3, "defense_bonus": 0.25, "prod_bonus": 0.15, "label": "+4 Maná, +3 Piedra, +15 Esencia, +25% Def"}
		),
		_make_macro_region(
			"mr_sierra_hierro", "Sierra de Hierro", "volcano", ["bastion_hierro", "ciudadela_hollin"],
			[
				{"key": "subzone_a", "name": "Torreón de Hierro", "region_id": "bastion_hierro", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Ladera de Basalto", "region_id": "bastion_hierro", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Ciudadela de Hollín", "region_id": "ciudadela_hollin", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_d", "name": "Fortín del Cráter", "region_id": "ciudadela_hollin", "owner": "legion_hollin", "base_resource": "wood", "amount": 1},
			],
			{"mana": 5, "essence": 16, "extra_resource": "stone", "extra_amount": 3, "defense_bonus": 0.30, "prod_bonus": 0.15, "label": "+5 Maná, +3 Piedra, +16 Esencia, +30% Def"}
		),
		_make_macro_region(
			"mr_ruinas_falla", "Ruinas de la Falla", "ash", ["paso_espectral", "santuario_falla", "grieta_amatista"],
			[
				{"key": "subzone_a", "name": "Paso Espectral", "region_id": "paso_espectral", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Altar de Ceniza", "region_id": "paso_espectral", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Santuario de la Falla", "region_id": "santuario_falla", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_d", "name": "Grieta Amatista", "region_id": "grieta_amatista", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 5, "essence": 18, "extra_resource": "stone", "extra_amount": 3, "defense_bonus": 0.30, "prod_bonus": 0.15, "label": "+5 Maná, +3 Piedra, +18 Esencia, +30% Def"}
		),
		_make_macro_region(
			"mr_vado_minas_ocre", "Vado y Minas del Ocre", "ash", ["vado_ocre", "minas_ocre"],
			[
				{"key": "subzone_a", "name": "Vado del Ocre", "region_id": "vado_ocre", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Cañón de Ceniza", "region_id": "vado_ocre", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Minas de Ocre", "region_id": "minas_ocre", "owner": "liga_bruma", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 12, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +12 Esencia, +20% Def"}
		),
		# --- NORTE NEVADO: 3 REGIONES DE 2-3 PIEZAS (Conquistar todas las piezas para el bono) ---
		_make_macro_region(
			"mr_picos_huesos", "Picos del Norte · Paso de los Huesos", "snow", ["paso_huesos"],
			[
				{"key": "subzone_a", "name": "Banquisa Oeste", "region_id": "paso_huesos", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Desfiladero Helado", "region_id": "paso_huesos", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Cresta de los Huesos", "region_id": "paso_huesos", "owner": "legion_hollin", "base_resource": "wood", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.25, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +10 Esencia, +25% Def"}
		),
		_make_macro_region(
			"mr_pico_ceniza", "Picos del Norte · Pico de Ceniza", "snow", ["pico_ceniza"],
			[
				{"key": "subzone_a", "name": "Cumbre de Ceniza", "region_id": "pico_ceniza", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Arista Glacial", "region_id": "pico_ceniza", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Collar de Nieve", "region_id": "pico_ceniza", "owner": "legion_hollin", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.25, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +10 Esencia, +25% Def"}
		),
		_make_macro_region(
			"mr_montes_dolor", "Picos del Norte · Montes del Dolor", "snow", ["montes_dolor"],
			[
				{"key": "subzone_a", "name": "Cima del Dolor", "region_id": "montes_dolor", "owner": "hermandad_sangre", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Acantilado de Escarcha", "region_id": "montes_dolor", "owner": "hermandad_sangre", "base_resource": "stone", "amount": 1},
			],
			{"mana": 2, "essence": 6, "extra_resource": "stone", "extra_amount": 1, "defense_bonus": 0.15, "prod_bonus": 0.05, "label": "+2 Maná, +1 Piedra, +6 Esencia, +15% Def"}
		),
		# --- COSTA Y FORJAS DEL ESTE (3 subzonas · Bono alto) ---
		_make_macro_region(
			"mr_costa_forjas", "Golfo y Forjas del Este", "coast", ["puerto_salobre", "selva_zarzas", "forja_oscura"],
			[
				{"key": "subzone_a", "name": "Puerto Salobre", "region_id": "puerto_salobre", "owner": "liga_bruma", "base_resource": "wood", "amount": 1},
				{"key": "subzone_b", "name": "Selva de Zarzas", "region_id": "selva_zarzas", "owner": "neutral", "base_resource": "wood", "amount": 1},
				{"key": "subzone_c", "name": "Forja Oscura", "region_id": "forja_oscura", "owner": "hermandad_sangre", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 10, "extra_resource": "wood", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Madera, +10 Esencia, +20% Def"}
		),
		# --- DESIERTO DE CRISTAL (SUR): 4 REGIONES DE 2-3 PIEZAS (Conquistar todas las piezas para el bono) ---
		_make_macro_region(
			"mr_dunas_suroeste", "Dunas del Suroeste", "desert", ["caleta_bruma"],
			[
				{"key": "subzone_a", "name": "Dunas del Ocaso", "region_id": "caleta_bruma", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Arenales del Sur", "region_id": "caleta_bruma", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 2, "essence": 8, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.15, "prod_bonus": 0.10, "label": "+2 Maná, +2 Piedra, +8 Esencia, +15% Def"}
		),
		_make_macro_region(
			"mr_paramos_ocre", "Páramos de Ceniza", "desert", ["paramos_ceniza"],
			[
				{"key": "subzone_a", "name": "Erg de Ceniza", "region_id": "paramos_ceniza", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Páramos de Ceniza", "region_id": "paramos_ceniza", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_c", "name": "Valle de Cuarzo", "region_id": "paramos_ceniza", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 12, "extra_resource": "stone", "extra_amount": 3, "defense_bonus": 0.20, "prod_bonus": 0.15, "label": "+3 Maná, +3 Piedra, +12 Esencia, +20% Def, +15% Prod"}
		),
		_make_macro_region(
			"mr_oasis_cristal", "Oasis de Cristal", "desert", ["oasis_cristal"],
			[
				{"key": "subzone_a", "name": "Salar del Sur", "region_id": "oasis_cristal", "owner": "neutral", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Oasis de Cristal", "region_id": "oasis_cristal", "owner": "neutral", "base_resource": "food", "amount": 1},
				{"key": "subzone_c", "name": "Dunas Salinas", "region_id": "oasis_cristal", "owner": "neutral", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 12, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +12 Esencia, +20% Def"}
		),
		_make_macro_region(
			"mr_bahia_salina", "Mesetas de Bahía Salina", "desert", ["bahia_salina"],
			[
				{"key": "subzone_a", "name": "Desfiladero de Dunas", "region_id": "bahia_salina", "owner": "liga_bruma", "base_resource": "stone", "amount": 1},
				{"key": "subzone_b", "name": "Bahía Salina", "region_id": "bahia_salina", "owner": "liga_bruma", "base_resource": "food", "amount": 1},
				{"key": "subzone_c", "name": "Meseta de Cristal", "region_id": "bahia_salina", "owner": "liga_bruma", "base_resource": "stone", "amount": 1},
			],
			{"mana": 3, "essence": 12, "extra_resource": "stone", "extra_amount": 2, "defense_bonus": 0.20, "prod_bonus": 0.10, "label": "+3 Maná, +2 Piedra, +12 Esencia, +20% Def"}
		),
	]

const RIVER_PATHS: Array[Dictionary] = [
	{
		"id": "rio_almas",
		"name": "Río de las Almas",
		"width": 5.5,
		"points": [
			Vector2(0.39, 0.05),
			Vector2(0.41, 0.19),
			Vector2(0.43, 0.36),
			Vector2(0.45, 0.52),
			Vector2(0.47, 0.67),
			Vector2(0.51, 0.80),
			Vector2(0.55, 0.94),
		],
		"crossings": ["vado_norte", "paso_espectral", "puente_caravana"],
	},
	{
		"id": "cauce_ocre",
		"name": "Cauce del Ocre",
		"width": 3.8,
		"points": [
			Vector2(0.67, 0.12),
			Vector2(0.69, 0.29),
			Vector2(0.69, 0.46),
			Vector2(0.68, 0.64),
			Vector2(0.67, 0.80),
			Vector2(0.66, 0.94),
		],
		"crossings": ["puente_osario", "vado_ocre", "paramos_ceniza"],
	},
]


# ---------------------------------------------------------------------------
# Regiones iniciales de Zora (33 regiones en 10 biomas independientes)
# Mapeo híbrido sobre zora_base_map.jpg conservando todos los IDs originales (JSON v4).
# Conteo: coast(5), marsh(3), forest(4), plains(3), tundra(3), snow(3),
#         mountain(3), volcano(3), ash(3), desert(3).
# ---------------------------------------------------------------------------
static func create_initial_regions() -> Array[Dictionary]:
	return [
		# --- ISLA SANTUARIO (COSTA · REFUGIO INCONQUISTABLE EN ISLA OESTE · x=0.12, y=0.56) ---
		{
			"id": "isla_santuario",
			"name": "Isla Santuario",
			"macro_zone": "marismas_golfo",
			"biome": "coast",
			"terrain": "Isla de los Invocadores",
			"terrain_def_bonus": 0.50,
			"pos": Vector2(0.12, 0.56),
			"neighbors": ["cabo_ceniza", "bastion_ceniza"],
			"owner": OWNER_NEUTRAL,
			"clan_id": "sanctuary",
			"is_port": true,
			"is_sanctuary": true,
			"conquerable": false,
			"is_sea": false,
			"fortification": 4,
			"yields": {"food": 4, "stone": 4, "wood": 6, "gold": 2, "essence": 4, "crystal": 2},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		# --- COSTA OESTE Y PUERTOS DE DESEMBARCO (ÚNICO TERRENO CON PUERTOS) ---
		{
			"id": "cabo_ceniza",
			"name": "Cabo de Ceniza",
			"macro_zone": "marismas_golfo",
			"biome": "coast",
			"terrain": "Puerto Costero Norte",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.30, 0.40),
			"neighbors": ["molinos_bruma", "valles_trigo", "aldea_brezo", "espesura_oscura"],
			"owner": OWNER_NEUTRAL,
			"is_port": true,
			"yields": {"food": 12, "stone": 4, "wood": 14, "gold": 4, "essence": 4, "crystal": 1},
			"garrison": {"front": 1, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "espesura_oscura",
			"name": "Espesura Oscura",
			"macro_zone": "bosques_tinta",
			"biome": "forest",
			"terrain": "Bosque Costero Oeste",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.35, 0.48),
			"neighbors": ["cabo_ceniza", "aldea_brezo", "campos_pavesa", "bastion_ceniza"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 12, "stone": 4, "wood": 16, "essence": 5, "crystal": 1},
			"garrison": {"front": 1, "ranged": 1, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 1, "flank": 2, "legendary": 0},
		},
		{
			"id": "bastion_ceniza",
			"name": "Bastión de Ceniza",
			"macro_zone": "marismas_golfo",
			"biome": "coast",
			"terrain": "Ciudadela Portuaria",
			"terrain_def_bonus": 0.15,
			"pos": Vector2(0.30, 0.61),
			"neighbors": ["espesura_oscura", "campos_pavesa", "bosque_tinta", "ensenada_gris"],
			"owner": OWNER_PLAYER,
			"is_port": true,
			"fortification": 2,
			"yields": {"food": 14, "stone": 10, "wood": 12, "gold": 4, "essence": 4, "crystal": 2},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "ensenada_gris",
			"name": "Ensenada Gris",
			"macro_zone": "marismas_golfo",
			"biome": "coast",
			"terrain": "Puerto del Estuario",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.32, 0.74),
			"neighbors": ["bastion_ceniza", "bosque_tinta", "marismas_lamento"],
			"owner": OWNER_NEUTRAL,
			"is_port": true,
			"yields": {"food": 12, "stone": 4, "wood": 12, "gold": 4, "essence": 4, "crystal": 1},
			"garrison": {"front": 1, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 1, "flank": 1, "legendary": 0},
		},

		# --- OESTE-CENTRO: LLANURAS, BOSQUES Y PANTANOS FLUVIALES ---
		{
			"id": "valles_trigo",
			"name": "Valles del Trigo",
			"macro_zone": "cuenca_ceniza",
			"biome": "plains",
			"terrain": "Praderas del Trigo Aliadas",
			"terrain_def_bonus": 0.06,
			"pos": Vector2(0.40, 0.34),
			"neighbors": ["cabo_ceniza", "aldea_brezo", "molinos_bruma", "campos_pavesa"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "pacto_trigo",
			"original_partner_clan_id": "pacto_trigo",
			"produces_trade_resource": "food",
			"fortification": 1,
			"yields": {"food": 18, "stone": 6, "wood": 6, "gold": 4, "essence": 3, "crystal": 1},
			"garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "aldea_brezo",
			"name": "Aldea del Brezo",
			"macro_zone": "bosques_tinta",
			"biome": "forest",
			"terrain": "Aserradero Aliado",
			"terrain_def_bonus": 0.08,
			"pos": Vector2(0.43, 0.42),
			"neighbors": ["cabo_ceniza", "espesura_oscura", "valles_trigo", "campos_pavesa", "valle_brumas"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "pacto_trigo",
			"original_partner_clan_id": "pacto_trigo",
			"produces_trade_resource": "wood",
			"fortification": 1,
			"yields": {"food": 10, "stone": 4, "wood": 18, "essence": 3, "crystal": 1},
			"garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "campos_pavesa",
			"name": "Campos de Pavesa",
			"macro_zone": "cuenca_ceniza",
			"biome": "plains",
			"terrain": "Llanura Fértil Abierta",
			"terrain_def_bonus": 0.04,
			"pos": Vector2(0.39, 0.56),
			"neighbors": ["espesura_oscura", "bastion_ceniza", "valles_trigo", "aldea_brezo", "bosque_tinta", "valle_brumas", "cuenca_olvido"],
			"owner": OWNER_PLAYER,
			"fortification": 1,
			"yields": {"food": 18, "stone": 4, "wood": 8, "gold": 4, "essence": 3, "crystal": 1},
			"garrison": {"front": 1, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "bosque_tinta",
			"name": "Bosque de Tinta",
			"macro_zone": "bosques_tinta",
			"biome": "forest",
			"terrain": "Espesura Fluvial",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.41, 0.66),
			"neighbors": ["bastion_ceniza", "ensenada_gris", "campos_pavesa", "cuenca_olvido", "marismas_lamento", "puente_caravana"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 10, "stone": 4, "wood": 20, "essence": 4, "crystal": 1},
			"garrison": {"front": 1, "ranged": 0, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 0, "flank": 2, "legendary": 0},
		},
		{
			"id": "marismas_lamento",
			"name": "Marismas del Lamento",
			"macro_zone": "cienagas_bruma",
			"biome": "marsh",
			"terrain": "Pantano del Estuario Sur",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.40, 0.77),
			"neighbors": ["ensenada_gris", "bosque_tinta", "caleta_bruma"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 14, "stone": 4, "wood": 8, "essence": 12, "crystal": 2},
			"garrison": {"front": 1, "ranged": 1, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 1, "flank": 2, "legendary": 0},
		},

		# --- FRANJA DE TRANSICIÓN: TUNDRA NORTE, PANTANOS Y DESIERTO OESTE ---
		{
			"id": "molinos_bruma",
			"name": "Molinos de Bruma",
			"macro_zone": "estepa_tundra",
			"biome": "tundra",
			"terrain": "Tundra Occidental Aliada",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.41, 0.26),
			"neighbors": ["cabo_ceniza", "valles_trigo", "valle_brumas", "vado_norte", "paso_huesos"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "pacto_trigo",
			"original_partner_clan_id": "pacto_trigo",
			"fortification": 1,
			"yields": {"food": 16, "stone": 12, "wood": 6, "essence": 4, "crystal": 2},
			"garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "valle_brumas",
			"name": "Valle de las Brumas",
			"macro_zone": "cienagas_bruma",
			"biome": "marsh",
			"terrain": "Pantano de las Brumas",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.44, 0.49),
			"neighbors": ["aldea_brezo", "campos_pavesa", "molinos_bruma", "cuenca_olvido", "vado_norte", "paso_espectral"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 14, "stone": 4, "wood": 10, "essence": 12, "crystal": 1},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "cuenca_olvido",
			"name": "Cuenca del Olvido",
			"macro_zone": "cienagas_bruma",
			"biome": "marsh",
			"terrain": "Ciénaga del Cauce",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.45, 0.61),
			"neighbors": ["campos_pavesa", "bosque_tinta", "valle_brumas", "paso_espectral", "puente_caravana"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 12, "stone": 4, "wood": 10, "essence": 14, "crystal": 2},
			"garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
		},
		{
			"id": "caleta_bruma",
			"name": "Caleta de Bruma",
			"macro_zone": "paramos_caravana",
			"biome": "desert",
			"terrain": "Dunas de Cristal Oeste",
			"terrain_def_bonus": 0.08,
			"pos": Vector2(0.48, 0.89),
			"neighbors": ["marismas_lamento", "puente_caravana", "paramos_ceniza", "oasis_cristal"],
			"owner": OWNER_NEUTRAL,
			"is_port": false,
			"yields": {"food": 6, "stone": 10, "wood": 4, "gold": 4, "essence": 6, "crystal": 7},
			"garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
		},

		# --- TUNDRA NORTE, ANILLO DE CENIZA Y ENCRUCIJADA ---
		{
			"id": "vado_norte",
			"name": "Vado del Norte",
			"macro_zone": "estepa_tundra",
			"biome": "tundra",
			"terrain": "Paso de Tundra Norte",
			"terrain_def_bonus": 0.12,
			"pos": Vector2(0.55, 0.27),
			"neighbors": ["molinos_bruma", "valle_brumas", "cantera_basalto", "bastion_hierro", "paso_huesos", "pico_ceniza"],
			"owner": OWNER_NEUTRAL,
			"is_trade_chokepoint": true,
			"yields": {"food": 10, "stone": 16, "wood": 4, "essence": 6, "crystal": 2},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "cantera_basalto",
			"name": "Cantera de Basalto",
			"macro_zone": "falla_vacio",
			"biome": "ash",
			"terrain": "Anillo de Ceniza Noroeste",
			"terrain_def_bonus": 0.16,
			"pos": Vector2(0.55, 0.38),
			"neighbors": ["vado_norte", "paso_espectral", "bastion_hierro"],
			"owner": OWNER_RIVAL,
			"fortification": 1,
			"yields": {"food": 4, "stone": 20, "wood": 4, "gold": 6, "essence": 12, "crystal": 3},
			"garrison": {"front": 3, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 3, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "paso_espectral",
			"name": "Paso Espectral",
			"macro_zone": "falla_vacio",
			"biome": "ash",
			"terrain": "Ladera de Ceniza Oeste",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.54, 0.51),
			"neighbors": ["valle_brumas", "cuenca_olvido", "cantera_basalto", "bastion_hierro", "puente_osario", "puente_caravana"],
			"owner": OWNER_RIVAL,
			"fortification": 1,
			"yields": {"food": 4, "stone": 14, "wood": 4, "gold": 6, "essence": 14, "crystal": 3},
			"garrison": {"front": 1, "ranged": 3, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 3, "flank": 1, "legendary": 0},
		},
		{
			"id": "puente_caravana",
			"name": "Puente de Caravana",
			"macro_zone": "cuenca_ceniza",
			"biome": "plains",
			"terrain": "Encrucijada de Caravanas",
			"terrain_def_bonus": 0.06,
			"pos": Vector2(0.50, 0.72),
			"neighbors": ["bosque_tinta", "cuenca_olvido", "caleta_bruma", "paso_espectral", "puente_osario", "paramos_ceniza"],
			"owner": OWNER_NEUTRAL,
			"clan_id": "neutral",
			"is_port": false,
			"is_trade_chokepoint": true,
			"contested": true,
			"yields": {"food": 14, "stone": 8, "wood": 8, "gold": 6, "essence": 5, "crystal": 2},
			"garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
		},

		# --- PICOS DE NIEVE FIJOS, NÚCLEO DEL VOLCÁN Y DESIERTO DE CRISTAL ---
		{
			"id": "paso_huesos",
			"name": "Paso de los Huesos",
			"macro_zone": "cumbres_heladas",
			"biome": "snow",
			"altitude": 3,
			"fixed_snow": true,
			"terrain": "Cumbre Nevada Oeste",
			"terrain_def_bonus": 0.18,
			"pos": Vector2(0.45, 0.14),
			"neighbors": ["molinos_bruma", "vado_norte", "pico_ceniza"],
			"owner": OWNER_RIVAL,
			"fortification": 1,
			"yields": {"food": 4, "stone": 14, "wood": 4, "essence": 14, "crystal": 5},
			"garrison": {"front": 2, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 2, "flank": 1, "legendary": 0},
		},
		{
			"id": "bastion_hierro",
			"name": "Bastión de Hierro",
			"macro_zone": "caldera_volcan",
			"biome": "volcano",
			"terrain": "Caldera del Volcán",
			"terrain_def_bonus": 0.22,
			"thermal_hazard": true,
			"is_rival_base": true,
			"clan_base_id": "legion_hollin",
			"pos": Vector2(0.64, 0.42),
			"neighbors": ["cantera_basalto", "vado_norte", "pico_ceniza", "paso_espectral", "ciudadela_hollin", "puente_osario"],
			"owner": OWNER_RIVAL,
			"fortification": 2,
			"yields": {"food": 4, "stone": 20, "wood": 4, "essence": 20, "crystal": 4},
			"garrison": {"front": 3, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 3, "ranged": 2, "flank": 1, "legendary": 0},
		},
		{
			"id": "puente_osario",
			"name": "Puente del Osario",
			"macro_zone": "caldera_volcan",
			"biome": "volcano",
			"terrain": "Río de Magma",
			"terrain_def_bonus": 0.14,
			"thermal_hazard": true,
			"pos": Vector2(0.61, 0.56),
			"neighbors": ["paso_espectral", "puente_caravana", "bastion_hierro", "vado_ocre", "paramos_ceniza"],
			"owner": OWNER_NEUTRAL,
			"is_trade_chokepoint": true,
			"contested": true,
			"yields": {"food": 4, "stone": 16, "wood": 4, "essence": 18, "crystal": 3},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "paramos_ceniza",
			"name": "Páramos de Ceniza",
			"macro_zone": "paramos_caravana",
			"biome": "desert",
			"terrain": "Desierto de Cristal",
			"terrain_def_bonus": 0.06,
			"pos": Vector2(0.60, 0.76),
			"neighbors": ["puente_caravana", "puente_osario", "vado_ocre", "caleta_bruma", "oasis_cristal", "bahia_salina"],
			"owner": OWNER_NEUTRAL,
			"is_port": false,
			"yields": {"food": 6, "stone": 14, "wood": 4, "gold": 4, "essence": 8, "crystal": 8},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},

		# --- CORDILLERA ROCOSA ESTE, CRÁTER VOLCÁNICO, ANILLO DE CENIZA Y DESIERTO SUR ---
		{
			"id": "santuario_falla",
			"name": "Santuario de la Falla",
			"macro_zone": "sierra_agonia",
			"biome": "mountain",
			"terrain": "Sierra Alta del Santuario",
			"terrain_def_bonus": 0.18,
			"pos": Vector2(0.78, 0.34),
			"neighbors": ["pico_ceniza", "ciudadela_hollin", "grieta_amatista", "montes_dolor"],
			"owner": OWNER_RIVAL,
			"fortification": 1,
			"yields": {"food": 4, "stone": 18, "wood": 4, "essence": 12, "crystal": 3},
			"garrison": {"front": 1, "ranged": 3, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 3, "flank": 2, "legendary": 0},
		},
		{
			"id": "ciudadela_hollin",
			"name": "Ciudadela de Hollín",
			"macro_zone": "caldera_volcan",
			"biome": "volcano",
			"terrain": "Fisura de Magma y Hollín",
			"terrain_def_bonus": 0.22,
			"thermal_hazard": true,
			"pos": Vector2(0.72, 0.40),
			"neighbors": ["bastion_hierro", "pico_ceniza", "santuario_falla", "vado_ocre", "minas_ocre"],
			"owner": OWNER_RIVAL,
			"fortification": 2,
			"yields": {"food": 6, "stone": 18, "wood": 4, "essence": 22, "crystal": 4},
			"garrison": {"front": 2, "ranged": 2, "flank": 2, "legendary": 1},
			"max_garrison": {"front": 2, "ranged": 2, "flank": 2, "legendary": 1},
		},
		{
			"id": "vado_ocre",
			"name": "Vado del Ocre",
			"macro_zone": "falla_vacio",
			"biome": "ash",
			"terrain": "Anillo de Escoria y Ceniza",
			"terrain_def_bonus": 0.12,
			"pos": Vector2(0.71, 0.54),
			"neighbors": ["puente_osario", "paramos_ceniza", "bahia_salina", "ciudadela_hollin", "minas_ocre", "forja_oscura"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 4, "stone": 16, "wood": 4, "gold": 6, "essence": 10, "crystal": 3},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
		{
			"id": "bahia_salina",
			"name": "Bahía Salina",
			"macro_zone": "paramos_caravana",
			"biome": "desert",
			"terrain": "Mesetas de Cristal Este",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.79, 0.76),
			"neighbors": ["vado_ocre", "forja_oscura", "puerto_salobre", "paramos_ceniza", "oasis_cristal"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "liga_bruma",
			"original_partner_clan_id": "liga_bruma",
			"is_port": false,
			"produces_trade_resource": "food",
			"fortification": 1,
			"yields": {"food": 14, "stone": 10, "wood": 4, "gold": 4, "essence": 6, "crystal": 7},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},

		# --- BORDE ORIENTAL: TUNDRA NORESTE, PICOS NEVADOS, MONTAÑA, BOSQUE Y PUERTO ESTE ---
		{
			"id": "grieta_amatista",
			"name": "Grieta Amatista",
			"macro_zone": "estepa_tundra",
			"biome": "tundra",
			"terrain": "Tundra Rocosa Noreste",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.86, 0.31),
			"neighbors": ["santuario_falla", "montes_dolor"],
			"owner": OWNER_NEUTRAL,
			"is_port": false,
			"yields": {"food": 8, "stone": 14, "wood": 4, "essence": 12, "crystal": 3},
			"garrison": {"front": 1, "ranged": 2, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 2, "flank": 2, "legendary": 0},
		},
		{
			"id": "pico_ceniza",
			"name": "Pico de Ceniza",
			"macro_zone": "cumbres_heladas",
			"biome": "snow",
			"altitude": 3,
			"fixed_snow": true,
			"terrain": "Cumbre Helada Central",
			"terrain_def_bonus": 0.18,
			"pos": Vector2(0.65, 0.16),
			"neighbors": ["paso_huesos", "vado_norte", "bastion_hierro", "ciudadela_hollin", "santuario_falla", "montes_dolor"],
			"owner": OWNER_RIVAL,
			"fortification": 1,
			"yields": {"food": 4, "stone": 14, "wood": 4, "essence": 18, "crystal": 5},
			"garrison": {"front": 2, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 2, "flank": 1, "legendary": 0},
		},
		{
			"id": "selva_zarzas",
			"name": "Selva de Zarzas",
			"macro_zone": "bosques_tinta",
			"biome": "forest",
			"terrain": "Bosque Costero Oriental",
			"terrain_def_bonus": 0.14,
			"pos": Vector2(0.89, 0.54),
			"neighbors": ["pico_ceniza", "minas_ocre", "montes_dolor"],
			"owner": OWNER_NEUTRAL,
			"yields": {"food": 10, "stone": 4, "wood": 20, "essence": 8, "crystal": 1},
			"garrison": {"front": 1, "ranged": 1, "flank": 3, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 1, "flank": 3, "legendary": 0},
		},
		{
			"id": "minas_ocre",
			"name": "Minas de Ocre",
			"macro_zone": "sierra_agonia",
			"biome": "mountain",
			"terrain": "Cantera Rocosa Aliada",
			"terrain_def_bonus": 0.16,
			"pos": Vector2(0.81, 0.47),
			"neighbors": ["ciudadela_hollin", "vado_ocre", "selva_zarzas", "montes_dolor", "puerto_salobre"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "liga_bruma",
			"original_partner_clan_id": "liga_bruma",
			"produces_trade_resource": "stone",
			"fortification": 1,
			"yields": {"food": 4, "stone": 22, "wood": 4, "essence": 6, "crystal": 3},
			"garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 0, "legendary": 0},
		},
		{
			"id": "montes_dolor",
			"name": "Montes del Dolor",
			"macro_zone": "cumbres_heladas",
			"biome": "snow",
			"altitude": 3,
			"fixed_snow": true,
			"terrain": "Picos Helados del Este",
			"terrain_def_bonus": 0.20,
			"pos": Vector2(0.82, 0.20),
			"neighbors": ["pico_ceniza", "santuario_falla", "grieta_amatista"],
			"owner": OWNER_RIVAL,
			"clan_id": "hermandad_sangre",
			"fortification": 2,
			"yields": {"food": 4, "stone": 16, "wood": 4, "essence": 14, "crystal": 5},
			"garrison": {"front": 3, "ranged": 1, "flank": 2, "legendary": 0},
			"max_garrison": {"front": 3, "ranged": 1, "flank": 2, "legendary": 0},
		},
		{
			"id": "puerto_salobre",
			"name": "Puerto Salobre",
			"macro_zone": "marismas_golfo",
			"biome": "coast",
			"terrain": "Puerto Costero Oriental",
			"terrain_def_bonus": 0.10,
			"pos": Vector2(0.87, 0.64),
			"neighbors": ["bahia_salina", "minas_ocre", "forja_oscura"],
			"owner": OWNER_ALLY,
			"partner_clan_id": "liga_bruma",
			"original_partner_clan_id": "liga_bruma",
			"is_port": true,
			"produces_trade_resource": "wood",
			"fortification": 1,
			"yields": {"food": 12, "stone": 6, "wood": 20, "gold": 4, "essence": 5, "crystal": 1},
			"garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 1, "ranged": 2, "flank": 1, "legendary": 0},
		},
		{
			"id": "forja_oscura",
			"name": "Forja Oscura",
			"macro_zone": "sierra_agonia",
			"biome": "mountain",
			"terrain": "Escarpas Rocosas de Forja",
			"terrain_def_bonus": 0.18,
			"pos": Vector2(0.79, 0.56),
			"neighbors": ["minas_ocre", "vado_ocre", "bahia_salina", "puerto_salobre"],
			"owner": OWNER_RIVAL,
			"clan_id": "hermandad_sangre",
			"is_port": false,
			"fortification": 2,
			"yields": {"food": 6, "stone": 20, "wood": 4, "essence": 10, "crystal": 4},
			"garrison": {"front": 2, "ranged": 2, "flank": 2, "legendary": 1},
			"max_garrison": {"front": 2, "ranged": 2, "flank": 2, "legendary": 1},
		},

		# --- CUENCA SUR DEL DESIERTO DE CRISTAL (3 piezas conquistables) ---
		{
			"id": "oasis_cristal",
			"name": "Oasis de Cristal",
			"macro_zone": "paramos_caravana",
			"biome": "desert",
			"terrain": "Cuenca Sur de Cristal",
			"terrain_def_bonus": 0.08,
			"pos": Vector2(0.69, 0.91),
			"neighbors": ["caleta_bruma", "paramos_ceniza", "bahia_salina"],
			"owner": OWNER_NEUTRAL,
			"is_port": false,
			"yields": {"food": 10, "stone": 12, "wood": 4, "gold": 4, "essence": 8, "crystal": 8},
			"garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
			"max_garrison": {"front": 2, "ranged": 1, "flank": 1, "legendary": 0},
		},
	]


static func get_counter_multiplier(attacker_role: String, defender_role: String) -> float:
	if ROLE_COUNTERS.has(attacker_role):
		var table: Dictionary = ROLE_COUNTERS[attacker_role]
		if table.has(defender_role):
			return float(table[defender_role])
	return 1.0


static func get_building_cost(building_id: String, next_level: int) -> Dictionary:
	var cfg: Dictionary = CLAN_BUILDINGS.get(building_id, {})
	var base: Dictionary = cfg.get("base_cost", {})
	var scale: float = 1.0 + float(maxi(0, next_level - 1)) * 0.55
	return {
		"food": int(round(float(base.get("food", 0)) * scale)),
		"stone": int(round(float(base.get("stone", 0)) * scale)),
		"wood": int(round(float(base.get("wood", 0)) * scale)),
	}


static func get_distance_multiplier(hops: int, mode: String) -> float:
	if mode == "sea":
		return SEA_ROUTE_MULTIPLIER
	if hops <= 1:
		return float(TRADE_DISTANCE_MULTIPLIERS[1])
	if hops == 2:
		return float(TRADE_DISTANCE_MULTIPLIERS[2])
	return float(TRADE_DISTANCE_MULTIPLIERS[3])


static func resolve_clan_visual(clan_id: String, owner_type: String, custom_clans: Dictionary = {}) -> Dictionary:
	## Resuelve nombre, sigla y color sobrio Estilo 2 para cualquier clan (conocido o añadido dinámicamente).
	var cid := clan_id.strip_edges()
	if cid == "":
		match owner_type:
			OWNER_PLAYER:
				cid = "clan_circulo_ceniza"
			OWNER_RIVAL:
				cid = "legion_hollin"
			_:
				cid = "neutral"

	if custom_clans.has(cid):
		return custom_clans[cid]
	if DEFAULT_CLAN_VISUALS.has(cid):
		return DEFAULT_CLAN_VISUALS[cid]

	# Generación determinista para nuevos clanes sin requerir cambios en la UI
	var hash_val := absi(cid.hash())
	var col := Color("#63574C")
	if owner_type == OWNER_PLAYER:
		col = COLOR_SPECTRAL
	elif owner_type == OWNER_ALLY:
		col = DYNAMIC_ALLY_PALETTE[hash_val % DYNAMIC_ALLY_PALETTE.size()]
	elif owner_type == OWNER_RIVAL:
		col = DYNAMIC_RIVAL_PALETTE[hash_val % DYNAMIC_RIVAL_PALETTE.size()]

	var words := cid.replace("_", " ").replace("-", " ").split(" ", false)
	var pretty := PackedStringArray()
	var tag := ""
	for w in words:
		var cap := w.substr(0, 1).to_upper() + w.substr(1)
		pretty.append(cap)
		if tag.length() < 2:
			tag += w.substr(0, 1).to_upper()
	if tag == "":
		tag = "CL"

	return {
		"id": cid,
		"name": " ".join(pretty),
		"short_tag": tag,
		"relation": owner_type,
		"color": col,
	}
