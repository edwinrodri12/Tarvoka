# D1 · Centro de drones: análisis para decidir (#1857)

**Solo decisión.** No se ha retirado ni modificado ningún edificio, regla de producción, guardado ni IA. Este documento recoge lo que el código actual implica, para que Edwin decida.

## Situación actual en el código

- **Producción:**
  - A01–A03 (`uav_recon`, `fpv`, `loitering`, de 200 a 350 cr.) salen del `drone_center`.
  - A04–A08 (`ucav`, `attack_heli`, `transport_heli`, `fighter`, `bomber`, de 500 a 1400 cr.) salen del `airbase` (`ModernArsenal.PROFILES[*].site`).
  - `UrbanEconomy.producer_for` asigna **un único** productor por rol.
- **Capacidad:** cada instalación produce como máximo una unidad por turno (`UrbanEconomy`: `produced_turn == turn`). En escaramuza moderna, `UrbanEconomy.create` da a cada bando exactamente un `drone_center` y un `airbase`, en posiciones simétricas. Hoy, por tanto, cada bando dispone de **2 producciones aéreas por turno**.
- **Logística:** el `drone_center` también es un **punto de servicio aéreo**. Reabastece munición y combustible de unidades aéreas igual que el aeródromo (`Logistics.gd`, líneas 164, 181 y 268; `SupplyNavigation.gd`, línea 268).
- **IA:** `BasicAI` tiene prioridades de compra propias del `drone_center` (líneas 502 y 515).
- **Campaña:** `CampaignSignalMission` usa un `drone_center` como única instalación de la misión.
- **Arte e interfaz:** el centro de drones tiene modelo, LOD, icono de catálogo, inspección, radar de objetivos y ficha propios (`DroneCenterBattle3D`, `DroneCenterBattleLOD`, `DroneCenterModel3D`, `ModelCatalog3D`, `SiteInteractionData`, `ObjectivesRadarData`, `BuildingInfoPanel`, etc.).
- **Guardados:** el tipo de instalación `"drone_center"` está persistido en partidas, mapas TV1 y editor.

## Opciones

| Opción | Producción aérea por bando y turno | Puntos de servicio aéreo | Coste de migración |
|---|---|---|---|
| **A. Mantener los dos productores** | 2 | 2 | Ninguno |
| **B. Unificar las 8 unidades en el aeródromo** | **1**: los drones baratos compiten con los aviones por el mismo turno | 1: rutas de regreso más largas, más riesgo de quedarse sin combustible | Alto: reglas, IA, campaña, mapas, guardados, arte e interfaz |
| **C. Aeródromo que también produce A01–A03, con el centro de drones conservado** | 2 donde existe centro de drones; 1 en mapas que solo tienen aeródromo | Sin cambios | Medio: `producer_for` pasaría a admitir varios productores, más ajustes de IA e interfaz |

### Efectos que hay que medir antes de cambiar una regla

1. **Capacidad e ingresos:** B reduce a la mitad la producción aérea por turno con los mismos ingresos. Cambia el ritmo de partida y el valor de capturar o defender instalaciones.
2. **Equilibrio:** los dos bandos son simétricos en escaramuza. Hay que comprobarlo también en mapas TV1 y de campaña con una sola instalación aérea, o con ninguna. Usar el banco de IA sin conexión (`P0-10 offline AI benchmark`).
3. **Logística:** contar en partidas simuladas cuántas aeronaves quedan sin combustible al eliminar un punto de servicio.
4. **Compatibilidad:** con B o C hay que mantener `"drone_center"` como identificador histórico, cargable y migrable de forma reversible, en partidas, mapas TV1, editor, red y versiones anteriores.

## Recomendación técnica

**Mantener A** mientras no haya datos del banco de IA que justifiquen otra cosa. Si se busca simplificar la oferta, **C** es la variante que no pierde capacidad ni puntos de servicio y no obliga a reescribir guardados. **B** cambia el equilibrio económico y logístico y requiere migración completa.

Cualquier cambio de regla necesita la confirmación expresa de Edwin, y se haría en una rama aparte con pruebas de migración.

## Navegación integrada

Desde el catálogo de una base aérea, **Ver drones ligeros** abre el centro de drones propio más cercano. El centro ofrece **Ver aeronaves** para regresar al catálogo de la base aérea. Ambos cuentan con un turno de producción propio y reabastecen aeronaves. Los mapas con una sola instalación mantienen su catálogo. El cuadro de compra muestra el coste, la instalación y el saldo resultante.

La prueba `test_air_catalog_navigation.gd` cubre los dos bandos, botones retirados, órdenes pendientes, cancelación, débito y producción separada en Godot 4.3. [Captura de la base aérea en Mesa a 960 × 540](qa/integracion/catalogo-aereo.png).
