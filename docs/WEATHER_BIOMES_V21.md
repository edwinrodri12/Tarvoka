# Clima 3D y seis biomas V21 — 2026-12-02

Alcance: preservar tres climas, cinco tipos de terreno y cuatro biomas previos. Añadir dos identidades visuales seleccionables (desierto y urbano) con los índices 4 y 5; no cambian movilidad, combate, balance, guardados históricos o catálogo de edificios.

Clima: BattleWeather3D usa dos MultiMesh de hasta 144 elementos cada uno, origen exclusivo de casillas públicas visibles, un overlay de superficie conforme a la geometría, luz y fondo interpolados durante 1.2 s. El ahorro de batería suprime precipitación y sombras. La capa es visual; no modifica ni lee unidades ocultas. Las superficies cambian de humedad/cobertura de nieve visual, no simulan acumulación física.

Biomas: colores, arena y pequeñas ondulaciones, vegetación árida, asfalto y pavimento urbano, fondo, selección en Main/SkirmishSetup, paleta de minimapa y guardados mediante el validador existente. No añade edificios decorativos que pudieran confundirse con productores. No cambia el terreno táctico ni crea obstáculos falsos.

Validación prevista: ampliar test V20 conservando su marcador de CI, test V19, nueva prueba V21 en OpenGL real y capturas de ambos ambientes. Pendiente observar resultados exactos de CI y revisar capturas; el teléfono físico y la incorporación al visor publicado deben verificarse antes de certificar cierre comercial. No se requiere APK al usuario.
