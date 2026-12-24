# Ashbind

Juego de estrategia territorial asíncrona por temporadas ambientado en **Zora**, desarrollado en **Godot 4.7** (renderizador **OpenGL 3.3 / GL Compatibility**) para escritorio (`1280×780`) y móvil (`390×780`).

## Características principales

- **6 arquetipos de Invocador** (48 tropas totales: 6 bases + 1 Especial + 1 Legendaria por clase) con resolución táctica de 4 rondas (`R1–R4`), dado suave determinista por `rng_seed`, mitigación (`MIT`) y evasión (`EVA`).
- **Mapa de Zora con 10 biomas independientes** (`forest`, `plains`, `mountain`, `desert`, `coast`, `marsh`, `snow`, `tundra`, `volcano`, `ash`), `Isla Santuario` inconquistable, niebla de guerra orgánica y 33 regiones continentales agrupadas en 20 Macro-Regiones / 61 subzonas conquistables.
- **Ciclo multi-luna y eclipses erráticos** (`lunar_clock` persistente en JSON v4).
- **Marchas y colas de producción en tiempo real** con temporizadores UNIX persistentes, rutas comerciales espejo y asaltos a caravanas.
- **Sesión multijugador de 3 humanos + IA** con autoguardado JSON v4 y panel de ajustes en caliente `F9` restringido al Host (`HOST_ONLY`).

## Controles útiles

- `º` — Alternar niebla de guerra (vista de inspección).
- `F9` — Consola/overlay de ajustes en caliente (solo Host).
- `F11` — Pantalla completa.

## Snapshot de referencia (Ciclo 1 · 3 humanos + IA)

Incluye un estado inicial verificado en [`docs/snapshots/reference_cycle1_3humans_ia_v4.json`](docs/snapshots/reference_cycle1_3humans_ia_v4.json) listo para importar en partidas de prueba.
