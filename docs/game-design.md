# Ashbind — Documento Vivo de Diseño (Prototipo Núcleo)

> Este documento resume las reglas activas del prototipo jugable inicial para iterar rápido sin perder consistencia entre mecánica y UI.

## 1. Bucle Jugable Asíncrono (1–2 sesiones/día)
Cada **Ciclo** representa un pulso de la temporada en *Mundus Cinerum*:
1. **Revisar estado y reportes:** Leer resultados de asaltos anteriores, crónicas del clan y rutas activas.
2. **Gestionar al Invocador:** Gastar **Maná** y **Esencia** para invocar criaturas (respetando el límite de **Alimento** del clan y la capacidad de **Vínculo**) y distribuirlas en tres líneas tácticas.
3. **Coordinar la Reserva del Clan:** Invertir **Alimento**, **Piedra** y **Madera** en infraestructuras del clan, fortificar regiones propias o sostener rutas comerciales.
4. **Actuar en el Mapa:** Explorar guarniciones rivales/neutrales y lanzar un **Combate Asíncrono** (una incursión resuelta de inmediato con reporte completo y alerta copiable para el clan).
5. **Avanzar Ciclo:** Se cobran ingresos territoriales y de comercio por rutas, se regenera Maná/Esencia, se repone automáticamente la guarnición defensiva y avanzan los contadores de **Tregua de Asedio**.

---

## 2. El Invocador y sus Líneas Tácticas
- **Maná:** Recurso cíclico para invocaciones básicas y tácticas. Se regenera al avanzar ciclo.
- **Esencia:** Recurso escaso obtenido de regiones arcanas y victorias; necesario para unidades avanzadas y **Legendarias**.
- **Vínculo:** Capacidad de mando y sintonía del Invocador. Aumenta al conquistar regiones o mejorar la base y amplía el poder de mando (bono de afinidad secundaria).
- **Afinidad Secundaria:** Especialización ligera del Invocador (`Ceniza` +Frente, `Espectral` +Distancia, `Vacío` +Flanco) que añade un bono táctico sin bloquear roles.

### Roles y Contras Tácticas (Piedra–Papel–Tijera + Legendaria)
| Rol | Línea óptima | Fuerte contra | Débil contra | Coste base |
| :--- | :--- | :--- | :--- | :--- |
| **Base / Vanguardia** (*Centinela de Ceniza*) | Frente | **Flanco** (+35%) | Distancia (-20%) | Maná, 1 Alimento |
| **Distancia** (*Arcanista de Tinta*) | Distancia | **Base / Vanguardia** (+35%) | Flanco (-25%) | Maná + Esencia, 1 Alimento |
| **Flanco** (*Acechador del Velo*) | Flanco | **Distancia** (+40%) | Base / Vanguardia (-20%) | Maná + Esencia, 1 Alimento |
| **Legendaria** (*Coloso del Nexo*) | Cualquier línea (rompelíneas) | Aplica aura de ruptura (+20% a su línea y daño a moral) | Alto coste de Esencia y 2 de Alimento | Maná + Esencia alta, 2 Alimento |

> Colocar una criatura fuera de su línea óptima aplica una penalización táctica moderada (-20%), salvo las **Legendarias**, que operan al 100% en cualquier línea.

---

## 3. Mapa Regional (*Mundus Cinerum*) y Combate Asíncrono
- El mapa se compone de **7 regiones interconectadas** con terreno propio, producción por ciclo y guarnición estructurada por las mismas 3 líneas (`Frente`, `Distancia`, `Flanco`).
- **Combate asíncrono por líneas:**
  1. Se comparan las líneas atacantes contra las defensoras aplicando bonos de terreno, fortificación (Piedra), afinidad y **contras tácticas**.
  2. El atacante puede ganar la batalla si supera el poder efectivo total (o quiebra al menos 2 de 3 líneas con ventaja global).
  3. Se calculan bajas proporcionales (las criaturas caídas liberan Alimento) y se genera un **Reporte de Combate** persistente.
  4. **Tregua de Asedio:** Tras conquistar o rechazar un asalto mayor, la región entra en tregua (`2 ciclos`), evitando ataques encadenados abusivos y dando margen al clan para reaccionar.
  5. **Reposición Automática:** Al avanzar ciclo, las guarniciones de regiones controladas y rivales recuperan parte de su fuerza defensiva según sus defensas.
- **Alerta de Patrón al Clan:** Cada combate genera un bloque de texto estructurado y copiable al portapapeles con la formación detectada del rival, la contra recomendada y los ciclos restantes de tregua.

---

## 4. Reserva del Clan, Comercio Espejo y Flota Automática (Paso 1)
La sociedad del clan comparte cuatro recursos estratégicos:
- **Alimento:** Define el **límite máximo de invocaciones activas** (capacidad poblacional del clan + sustento por ciclo).
- **Piedra:** Construye y refuerza **defensas** de la base del clan y fortificaciones regionales (+bono defensivo en asedios).
- **Madera:** Construye, mantiene, repara y repone **Muelles, Barcos y Carretas**.
- **Oro:** Tesorería común del clan obtenida principalmente de rutas comerciales largas y marítimas.

### Comercio a Nivel de Clan, Prioridad por Distancia y Comercio "Espejo"
- Todas las rutas comerciales operan desde la **Reserva Común del Clan** (nunca por invocador individual).
- **Bonificación y prioridad a rutas largas/no adyacentes:** Las rutas conectadas por varios tramos (`×1.30` / `×1.60`) y las rutas marítimas de muelle a puerto (`×1.75`) tienen prioridad automática sobre el comercio trivial entre clanes adyacentes (`×0.85`), asumiendo el riesgo de cruzar tramos expuestos.
- **Comercio "espejo" vinculado a región productora:** Cuando un clan socio envía un recurso (Alimento, Piedra, Madera) hacia tu clan, **no se resta** de la reserva del socio y sí se suma a tu reserva común. Si el clan socio pierde el control de la región productora concreta, ese envío se **corta automáticamente** en el siguiente ciclo y se registra en Reportes y Crónicas.

### Barcos, Carretas y Muelles (Automáticos, Limitados y Destruibles)
- Las **Carretas** (límite según `Caravana de Brezo`) cubren rutas terrestres y los **Barcos** (límite según `Muelle de Ceniza`) cubren rutas marítimas de forma automática, priorizando rutas largas.
- Si un tramo de la ruta está **expuesto, en disputa o bajo ataque**, las Carretas y Barcos pueden ser **interceptados, dañados** (65% carga hasta repararlos con Madera) o **destruidos** (requiriendo gastar Madera para reponerlos y generando un reporte de incidente comercial).

---

## 5. Base del Clan Conquistable, Reagrupación y Rol de Recursos (Paso 2)
- **Base del Clan en el mapa:** Una región controlada se designa como **Base del Clan** (inicialmente *Bastión de Ceniza*, con `100` de Integridad).
- **Asedio por etapas (nunca de un golpe trivial):** Los asedios rivales primero castigan fortificaciones regionales e integridad de la base (mitigados por la **Piedra** invertida en `Bastión de Basalto` y fortificaciones). La base solo cae cuando su integridad llega a `0` tras un asedio sostenido; entre ciclos el clan puede reforzarla gastando **Piedra**.
- **Exilio / Reagrupación y Refundación:** Si el clan pierde su base, **no queda eliminado** de la temporada. Conserva su identidad, crónicas y reportes, entra en estado de **Exilio / Reagrupación**, y puede **refundar** la Base del Clan en otra región propia (o un refugio neutral si perdió todo su territorio) pagando Piedra y Madera y completando una **ventana de asentamiento** de `2 ciclos`.
- **Alimento y desgaste gradual:** El límite máximo de invocaciones sostenidas depende del Granero, las **regiones de Alimento controladas** y la reserva común. Si el clan pierde regiones de Alimento y queda por encima del límite, **bloquea nuevas invocaciones** y aplica **desgaste gradual de HP por ciclo** en lugar de destruir todas las criaturas de golpe.

---

## 6. Incursiones del Invocador, Rituales Globales y Foro de Temporada (Paso 4)
- **Incursiones / Expediciones de riesgo-recompensa (`IncursionSystem`):**
  - Tres niveles (*Grieta de Ceniza*, *Ruinas del Velo*, *Abismo del Nexo*) con coste en Maná/Esencia/Vínculo y duración de `1–2 ciclos`.
  - Al resolverse en `Avanzar Ciclo`, la formación sufre desgaste proporcional a su fuerza frente al poder recomendado, y obtiene **Esencia**, **recursos para la reserva común del clan** y **reliquias temporales** (`+10%` a `+24%` poder táctico durante `2–3 ciclos`).
- **Rituales Globales de Alta Magia (`RitualSystem`):**
  - *Manto de Basalto* (`18 Esencia + 12 Piedra`, `3 ciclos`): `+25%` defensa en tus regiones y `-30%` daño de asedio sobre la Base del Clan.
  - *Eclipse de Hollín* (`24 Esencia + 10 Oro`, `2 ciclos`): `-20%` defensa en guarniciones rivales/neutrales y frena los asedios rivales contra tu Base.
  - *Flujo de Cinerum* (`20 Esencia + 12 Madera`, `3 ciclos`): `+25%` producción territorial en tus nodos y `-50%` riesgo de interceptación comercial.
- **Foro Táctico y Capa de Sincronización por Temporadas (`ForumSeasonSystem`):**
  - Hilos categorizados (`Objetivo Temporada`, `Diplomacia`, `Alerta Combate`, `Comercio / Flota`), fijado de notas, respuestas y publicación directa de alertas de combate al foro.
  - Serialización ordenada en `export_season_snapshot()` / `import_season_snapshot()` (esquema JSON v4) con `season_id`, `clan_id`, `player_id`, `revision` monotónica y cola de acciones `pending_actions` lista para conectar un backend multijugador por temporadas.

---

## 7. Base de Backend Multijugador, Concurrencia y Sincronización (Paso 5)
- **Adaptador de red desacoplado (`SeasonSyncAdapter`):**
  - Soporta modo `local_sim` (servidor autoritativo simulado en memoria para pruebas sin servidor externo), `offline` (cola local) y contrato `remote_http` listo para conectar un backend REST por temporadas.
  - Cada envío (`build_action_envelope`) incluye `season_id`, `world_id`, `clan_id`, `player_id`, `base_revision`, `client_revision` monotónica y `pending_actions`.
- **Confirmación optimista y reconciliación ante conflicto:**
  - Las acciones del jugador se reflejan inmediatamente en la UI (optimistas) y quedan pendientes hasta `sync_with_server()`.
  - Si otro jugador o un avance de ciclo adelantó la revisión del servidor (`REVISION_CONFLICT`), el adaptador rechaza el lote obsoleto y devuelve el snapshot autoritativo v4; el cliente reconcilia automáticamente el estado, registra el evento en Reportes/Crónicas y preserva el guardado JSON v4.
- **Separación de fases y bloqueos de concurrencia:**
  - Separación explícita entre ventana de acciones de jugadores (`action_window`) y resolución de ciclo/asedios (`cycle_resolution`).
  - Bloqueos por ciclo (`region_assault:<region_id>`, `clan_refound:<clan_id>`) tanto en cliente como en servidor simulado (`CONCURRENCY_LOCK`), impidiendo que dos asaltos simultáneos sobre la misma región o dos refundaciones simultáneas de la Base del Clan se pisen entre sí.

---

## 8. Gobernanza, Consenso de Clan, Foro Compartido e Incorporación Dinámica (Paso 6)
- **Roles y permisos (`ClanGovernanceSystem`):**
  - `leader` (*Líder*): gestión de roles, ejecución directa (salvo modo de consenso estricto), aprobación/veto decisivo y moderación del foro.
  - `officer` (*Oficial*): fijado de hilos en el foro, creación de propuestas y voto de consenso.
  - `member` (*Miembro*): participa en votaciones y publica borradores en el foro; las acciones de alto impacto (**construcciones clave**, **refundación de base** y **apertura de rutas comerciales**) generan automáticamente una **Propuesta de Consenso** (`quorum = 2`) registrada en `pending_actions` con revisión monotónica.
- **Foro preparado para red (`ForumSeasonSystem`):**
  - Distingue hilos en **`[BORRADOR LOCAL]`** (`draft_local`) frente a hilos **`[SERVIDOR]`** (`synced`) promovidos al confirmar `sync_with_server()`, mostrando rol del autor y etiquetas tácticas/diplomáticas.
- **Incorporación dinámica de clanes en temporada (`MapSystem.onboard_clan_enclave` y `SeasonSyncAdapter.sim_onboard_remote_clan`):**
  - Permite que nuevos clanes/invocadores entren en mitad de la temporada asignándoles automáticamente un **enclave fronterizo conectado** sin solapar regiones, con tregua inicial de protección (`2 ciclos`), registro automático (`register_clan` + `add_region`) y sincronización por snapshot v4.

---

## 9. Arquetipos Jugables del Invocador y Eventos de Era (Paso 7)
- **3 Arquetipos diferenciados (`GameData.INVOCATOR_PROFILES`):**
  - **Nigromante / Ceniza (`ash_necromancer`):** `+4` Esencia/ciclo, `+10%` poder en `Frente`, `-15%` coste de Maná en Base/Legendaria, afinidad con *Eclipse de Hollín* (`-25%` Esencia y `+1` ciclo) y rasgo *Cosecha de Ceniza* (`+4` Esencia por baja propia y `-15%` desgaste).
  - **Druida / Brezo (`briar_druid`):** `+20` Maná máx, `+12` Maná/ciclo, `+1` límite de invocaciones de Alimento, `+18%` poder y `-20%` Maná en `Flanco`, afinidad con *Flujo de Cinerum* (`-25%` Esencia y `+1` ciclo) y rasgo *Senda Viva* (`-25%` desgaste y `+25%` Alimento/Madera en incursiones).
  - **Alquimista / Basalto (`basalt_alchemist`):** `+18%` poder y `-25%` Esencia en `Distancia`/Legendarias, `+10%` defensa territorial y `-12%` daño de asedio a la Base, afinidad con *Manto de Basalto* (`-25%` Esencia y `+1` ciclo) y rasgo *Crisol de Basalto* (`+25%` potencia de reliquias y `+20%` Esencia/Piedra en incursiones).
- **Eventos de Era periódicos (`EraEventSystem`):**
  - Se disparan y resuelven estrictamente dentro de `cycle_resolution` (cada `3 ciclos`): *Sequía de Ceniza* (`-25%` Alimento territorial), *Mareas Altas del Sur* (`+30%` carga marítima, `+20%` riesgo naval), *Incursión de Ceniza* (aviva disputa fronteriza, `+15%` guarniciones hostiles, `+25%` Esencia en incursiones) y *Vientos de Ámbar* (`+25%` Oro comercial, `-15%` riesgo terrestre). Reflejados en píldora de HUD, Reportes y Crónicas, y persistidos en JSON v4.
