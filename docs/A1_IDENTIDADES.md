# A1 · Identidades repetidas: causa y carencias de arte (#1857)

Estado: **diagnóstico**. No se ha cambiado arte ni atlas: no existe arte propio aprobado para los roles afectados, y un cambio de color o de unos píxeles no resuelve el defecto (RELEVO_ANDROID.md).

## Causa verificada en el código

`BattleTerrain3D.tactical_art_role()` hace que varios roles lógicos compartan el modelo de otro rol. Ese mismo modelo se hornea en el catálogo (`ModelCatalog3D` → `tools/bake_model_catalog.gd` → `UnitArtIcon`), así que la batalla y la compra muestran la misma silueta:

| Rol lógico (código) | Modelo usado | Modelo propio en `UnitModels3D.ROLES` |
|---|---|---|
| `bulwark` (Baluarte) | `tank` | No |
| `ifv` (G08) | `apc` | No |
| `artillery` (Lanzador) | `mlrs` | No |
| `spg` (G10) | `mlrs` | No |
| `sam` (G14) | `mobile_aa` | No |

Esto coincide con los seis pares casi idénticos que la sonda de píxeles encontró en los PNG de fa9af2d: baluarte y tanque, la familia mlrs (tres pares), la familia apc y la familia mobile_aa. Las reglas, el guardado, el coste y la producción de cada rol siguen siendo distintos; solo comparten arte.

## Búsqueda de arte aprobado

Se revisaron las 2909 ramas remotas por nombre:

- **`feat/g14-v1-native-sam-studio-20261119`:**
  - Contenido: SAM G14 nativo de 8×8 con lanzador y radar (V1–V4, daños y revisión de 360 grados). Archivos `scripts/ui/G14MobileSAM*.gd` con sus pruebas.
  - Estado según su propio documento: «unidad no final», con pendientes antes de la aprobación. No está en `d70727d`.
  - **Decisión:** no se integra sin la aprobación de Edwin. CLAUDE.md prohíbe fusionar ramas ajenas sin autorización. Si Edwin lo aprueba, es el candidato para separar `sam` de `mobile_aa`.
- **`feat/cargo-vfx-ifv-single-seat-20261114`:** efectos y reglas de carga del VCI. No contiene un modelo propio del VCI.
- **`fix/artillery-workshop-visual-alias-20261202`** e **`integration/camp-v18-artillery-main-20261202`:** alias visuales de talleres y campamentos. No contienen modelos de artillería propios.

**Carencias registradas, sin arte propio localizado:** baluarte, VCI G08, lanzador y autopropulsada G10.

## Herramienta

`tools/qa/probe_catalog_duplicates.py` necesita Pillow. Para no depender de esa instalación, `tools/qa/probe_catalog_duplicates.gd` replica la sonda en Godot: mismo orden de roles, cuadrícula de 7×128, umbral de 8/255 y límite del 1 %. Uso: `godot --headless --path . --script res://tools/qa/probe_catalog_duplicates.gd`.

**Resultado del 17 de diciembre de 2026** (Godot 4.3, atlas `assets/catalog/faction_0..7.png` de esta rama; 32 roles, 496 pares, 8 facciones):

| Par | Píxeles distintos (mín.–máx. de 16 384) | Facciones idénticas |
|---|---|---|
| bulwark / tank | 0–0 | las 8 |
| artillery / spg | 0–0 | 2 |
| artillery / mlrs | 0–0 | 0, 1, 2 |
| spg / mlrs | 0–0 | 2 a 7 |
| apc / ifv | 0–1 | 0, 1, 2, 4, 5, 6 |
| mobile_aa / sam | 0–1 | ninguna exacta |

Son exactamente los cinco alias de `tactical_art_role`; `artillery` y `spg` coinciden entre sí porque ambos usan `mlrs`. Ningún otro par se acerca al umbral; scout, infantería y talleres son distinguibles. Este resultado confirma que el defecto depende del arte y no de la región del atlas ni de la caché por facción.

## Siguiente paso

1. Que Edwin decida sobre G14 (aprobar e integrar, o pedir cambios).
2. Encargar o localizar arte propio para baluarte, G08, lanzador y G10, con silueta y equipamiento reconocibles a tamaño de lista.
3. Con el arte aprobado:
   - Separar el rol en `tactical_art_role`.
   - Regenerar el atlas y reimportarlo.
   - Ejecutar `test_arsenal_model_catalog` y `tools/verify_catalog_apk.py` contra el APK final.
   - Conservar las claves de guardado y los LOD.
