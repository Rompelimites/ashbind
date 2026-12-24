# Ashbind — Guía de Estilo Visual (Estilo 2: Cómic Oscuro / Grabado)

## 1. Principio Rector
**Claridad táctica y legibilidad por encima de animaciones complejas.**
*Ashbind* está pensado para 1–2 sesiones cortas al día en PC o móvil. Cada pantalla debe leerse como una **lámina de grimoire grabado a tinta y pergamino envejecido**: contornos nítidos, jerarquía tipográfica marcada, contraste sólido y símbolos inmediatos sin ruido visual.

---

## 2. Estética (Cómic Oscuro / Grabado — Tinta y Pergamino)
- **Tinta pesada y placas estampadas:** Bordes nítidos en tinta carbón (`#0B0807`) con peso asimétrico en base/derecha (`2–3 px`), esquinas angulares (`2 px`) y **sombras sólidas sin difuminado** (`shadow_size = 0`, desplazamiento de `3–4 px`) para evocación de viñeta / placa grabada estilo *Darkest Dungeon*.
- **Claroscuro unificado en SVG:** Todos los iconos (`32×32`) y retratos (`64×64`) comparten trazo exterior carbón (`2.4–3.5 px`), bloque de sombra sólido al `32–42%` en el lado derecho/inferior y filo iluminado en pergamino claro (`#E6DAC3`).
- **Superficies limpias de lectura:** Los informes de combate, alertas copiables, incidentes comerciales y el foro usan hojas hundidas de pergamino oscuro (`#161310`) con filete lateral de acento y texto pergamino claro (`#ECE2CE`) para máximo contraste sin fondos recargados.
- **Cartografía continental grabada en *Mundus Cinerum* (`engraved_parchment.gdshader` + `map_canvas.gd`):**
  - **Referencias de dirección artística:** Moodboard guardado en `docs/art-refs/` (solo guía visual de densidad continental, ríos como barreras, biomas y marcos; nunca como fondo estático ni texto incrustado).
  - **Fondo oceánico/pergamino procedural:** `ShaderMaterial` GL Compatibility con aguas pizarra-petróleo, pátina de pergamino, grano de tinta, *cross-hatching* diagonal y viñeta oscura ligada dinámicamente a `get_map_bounds()` y a la cámara (`cam_pan`, `cam_zoom`).
  - **Territorios poligonales, biomas y costas:** 32 regiones iniciales agrupadas en 6 macro-zonas/biomas (*Bosques de Tinta*, *Cuenca de Ceniza*, *Golfo de Bruma*, *Sierra de Basalto*, *Falla del Vacío*, *Páramos de Ocre*), generadas como celdas poligonales Voronoi recortadas con bordes compartidos, silueta costera escalonada con 3 bandas batimétricas, relieve xilográfico por bioma y tintado legible por clan (100 % dinámico al usar `add_region()` y `register_clan()`).
  - **Fronteras, ríos y rutas expresivas:** Fronteras activas entre clanes sobre el borde poligonal compartido con doble trazo de tinta y tramado; cauces fluviales tácticos (*Río de las Almas* y *Cauce del Ocre*) con marcas de puentes; rutas terrestres, arcos marítimos y cortes con chevrones direccionales (`Productor -> Clan`) y sello `✕`.
  - **Sellos, cámara pan/zoom y LOD de etiquetas:** Sellos octogonales grabados con aro de integridad en Base y marco angular de asedio en disputas; cámara con arrastre, rueda, gestos táctiles y barra compacta (`− / + / Encuadre / Enfocar`); LOD en vista general (rótulos de macro-zona + etiquetas prioritarias) y vista detallada al acercar (nombres completos visibles sin solapes ni recortes).
- **Sin efectos costosos ni brillos difusos:** Cero partículas innecesarias o *glows* que resten nitidez; los SVG y el shader escalan limpiamente en PC y móvil.

---

## 3. Paleta Oficial

| Rol | Nombre | Hex | Uso principal |
| :--- | :--- | :--- | :--- |
| Fondo base | Ceniza Profunda | `#161311` | Lienzo principal, vacío del mapa |
| Panel / Card | Pizarra Tinta | `#231E1B` | Contenedores de sección, barras HUD |
| Superficie elevada | Humo Grabado | `#2F2823` | Tarjetas interactivas, botones base |
| Pergamino claro | Pergamino Viejo | `#E6DAC3` | Texto principal de alto contraste, encabezados |
| Pergamino medio | Vitela Ceniza | `#B7A992` | Texto secundario, etiquetas de apoyo |
| Tinta / Borde | Tinta Carbón | `#110E0C` | Contornos gruesos, sombras duras |
| Acento Espectral | Turquesa Espectral | `#5BA6A0` | **Maná**, **Vínculo**, control del Clan propio |
| Acento Vacío | Amatista Vacío | `#8E63C4` | **Esencia**, criaturas **Legendarias**, afinidad secundaria |
| Acento Sangre | Carmesí Seco | `#B23F3F` | Combate, **Flanco**, amenazas / rivales, bajas |
| Acento Ámbar | Ámbar Forja | `#CFA046` | **Reserva del Clan**, **Comercio/Rutas**, **Alerta de Patrón**, botón de ciclo |
| Terreno / Piedra | Pizarra Basalto | `#7A8288` | **Piedra**, defensas, tregua de asedio |
| Alimento / Vida | Musgo Seco | `#6F995B` | **Alimento**, límite de invocaciones, victoria |

---

## 4. Tipografía y Legibilidad
- **Jerarquía clara:**
  - Títulos de sección / Región: `18–22 px`, color Pergamino Viejo (`#E6DAC3`), en mayúsculas espaciadas o negrita visual.
  - Subtítulos y etiquetas tácticas: `14–16 px`.
  - Cuerpo y reportes: `13–14 px`, interlineado holgado, contraste mínimo WCAG AA sobre pizarra oscura.
  - Números clave (Maná, Esencia, Alimento, Fuerza de línea): siempre acompañados de icono o etiqueta corta clara.
- **Idioma de interfaz:** Español claro y evocador, evitando párrafos largos en botones.

---

## 5. Reglas Responsivas (PC y Móvil)
- **Punto de ruptura (Breakpoint):** `960 px` de ancho de viewport.
  - **Modo PC (`>= 960 px`):** Disposición panorámica de 2 zonas principales: Mapa regional de *Mundus Cinerum* visible en el panel izquierdo (~56%) y mesa táctica con pestañas (`Invocador`, `Clan`, `Reportes`) en el panel derecho (~44%). Barra superior compacta con todos los recursos y el botón **Avanzar Ciclo**.
  - **Modo Móvil (`< 960 px`):** Disposición vertical apilada de una sola columna. Barra superior condensada en 2 filas legibles, contenido central con desplazamiento vertical (`ScrollContainer`) y barra de navegación inferior fija (`Mapa`, `Invocador`, `Clan`, `Reportes`) con áreas táctiles mínimas de `44 px`.
- **Escala sin distorsión:** `window/stretch/mode="disabled"` para que los contenedores de Godot reflowen limpiamente en cualquier relación de aspecto (16:9, ultrawide, 9:16 vertical, tablet).
- **Previsualización rápida:** El HUD incluye un conmutador `Vista: Auto / PC / Móvil` para validar ambos layouts en escritorio durante el desarrollo.
