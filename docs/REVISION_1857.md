# TARVOKA · Integración Android 1857

[Orden consolidada](https://github.com/edwinrodri12/Tarvoka/issues/1857) · [Registro anterior](REVISION_CONTINUA_43.md) · [Matriz de revisión](REVISION_TARVOKA_43.tsv)

Rama `integration/qa-playable-43-b24c4c4` sobre `5de8049`. Base remota comprobada `main@b24c4c4`. Las pruebas originales de Edwin correspondían a `2c25371`. Esta entrega se compila de `fa9af2d8f0b4ddf5bb6fff7fec4e1f93de1da3c8`. Los cambios posteriores corresponden a verificadores, empaquetado del visor y documentación. Sin publicación ni fusión a main.

| Alcance | Estado | Evidencia y límite |
|---|---|---|
| Escaramuza y editor | Probado correctamente | `c56854e`, `3b3b32c`, `dd5dda3`. SkirmishSetup y SkirmishMapCatalog. Generar y regenerar seis veces, cancelar, elegir 24 escenarios de seis biomas, 96 despliegues, 12 rutas navales y restaurar TV1 de 40×30. CommunityMapVictory muestra el aviso opcional en Main y lo retira al reparar el mapa. |
| Cámara | Probado correctamente | `dd5dda3`. Battle3DMapView y Main. Proyección ortográfica 2:1, bordes, zoom anclado, radar, giro, retorno en ambos sentidos, reinicio. 960×720, 1600×720 y 1280×720. |
| Dominios | Probado correctamente | `12c4cf0`. Rules, MoveActions y TouchBoard. Tracción de nieve para tierra, selección por capa. Matriz de 480 combinaciones, 329 destinos libres transitables y 480 ocupados. Comprobaciones de coste, autoridad y recuperación. |
| Recorrido y combate | Implementado | `12c4cf0`, `fa9af2d`. BattleRouteMotion, IsoRenderer, BattlePublicMotion3D. Ruta ponderada, filtro de visibilidad, 17 roles con control común en 3D. Se conservan los controladores específicos. Prueba de desvío de cuatro tramos, transición al ataque y limpieza. Pendiente revisar cada pose, terreno, IA y red con dispositivo. |
| Modelos y visor | Implementado | `7b789d4`, `6d2216c`, `5c19ddf`. Integración selectiva de G09 V32, cambios de destructor, acristalamiento de corbeta y relé con tres superficies compartidas. Pruebas G09 y relé en ocho facciones, dos niveles del relé, niebla y ocupación. Navegación y reproducción nativas en Godot, sin desplegar Pages. |
| Arsenal, producción y fichas | Probado correctamente | `cecb4b1`. ModelCatalog3D, ArsenalPreview3D, ArsenalHomeScreen, UnitArtIcon y UnitDossier. 39 entradas × 8 paletas y siete edificios neutrales. Un visor bajo demanda, liberado al salir. Giro, poses, fichas, comparador y compra. Los alias todavía comparten familias y ambos talleres comparten modelo. Falta aprobación artística individual. |
| Empaquetado Android | Probado correctamente | `f7d7b97`, `e68a8ee`. Se corrigió la expectativa de resolución de dossier de la ejecución 49637693881. La evidencia 49633359993 muestra recursos en assetPackInstallTime. Se incorporó el soporte de ese módulo desde #1855. 103 pruebas locales de validadores, incluido firmante y ELF. Pendiente repetir la canalización API 36 con el AAB completo. |

Las capturas proceden de Godot 4.3 con OpenGL Mesa llvmpipe en Linux. No acreditan FPS, latencia, consumo, entrada táctil física ni calidad sonora en Android. El APK de QA conserva la identidad separada y la firma desechable de laboratorio. La clave cambia entre compilaciones. No hay garantía de actualización sobre otra QA. El APK de producción, los datos del usuario y las credenciales comerciales quedan fuera de este proceso.

## Evidencia de esta entrega

- `TARVOKA-fa9af2d-ARM64-QA.apk`, 168 780 069 bytes. SHA-256 `e1ef9c96c3cb3e8cfa85076c18646beebe27d606706896c90010652264fbd706`.
- `com.edwinrodri12.tarvoka.playableqa`, 0.1.0 (1), SDK mínimo 21 y objetivo 34. Firma v1, v2 y v3. apksigner señala entradas META-INF fuera de v1. Dos bibliotecas ARM64 con alineación ELF y ZIP de 16 KiB, sin permisos solicitados ni modo depuración. La exportación usó herramientas Debian y el paquete nativo de laboratorio. No cambia el preset de producción.
- `TARVOKA-fa9af2d-evidencias.zip` contiene los [41 registros de Godot](REVISION_PRUEBAS_1857.tsv) de las distintas etapas, 12 capturas y recibos. Se conservan los últimos resultados de cada suite, tras repetir los fallos. Se corrigió el redondeo en la prueba de borde, la liberación de escenas antes del primer fotograma en el test de relés y el recorte de MultiMesh de los talleres. El visor requiere OpenGL para capturar y validar materiales. Se descartó la ejecución con renderizador ficticio.
- 86 partidas completas de IA en seis suites. Básica 12, relés 24, niebla 12, armas combinadas 12, economía 24 y costa 2. En costa se observaron tierra y aire. No acredita equilibrio naval. Siguen abiertas las diferencias de iniciativa.
- Estudio local con navegación, reproducción e inventario de animaciones de G09, P06, G11, G13 y A01. Batalla en cuatro biomas con 10×8, 24×18 y 40×30, niebla y tamaño real del búfer. Se verificaron 43 pistas y 67 efectos empaquetados, las rutas de Main y los 50 capítulos, 646 scripts compilados y sus enlaces. El verificador `8c36904` comprueba 12 scripts y nueve texturas importadas. Pasaron sus cuatro pruebas además de las 103 de empaquetado.
- Para reproducir pruebas por grupo, importar primero con Godot 4.3 y utilizar `tools/run_isolated_godot_qa.py --renderer gl_compatibility` en las filas OpenGL. Los registros con perfil externo necesitan los identificadores de revisión y perfil temporal. Para reproducir la comprobación del catálogo, ejecutar `python3 tools/verify_catalog_apk.py TARVOKA-fa9af2d-ARM64-QA.apk`.

## Visor independiente

`TARVOKA-Estudio3D-fa9af2d.pck` es el paquete nativo de escritorio para Godot 4.3. Abre UnitArtStudioWeb con BastionStudioAdapter. No incluye el motor ni se instala en Android. La vista del APK se abre desde Arsenal. El empaquetador prepara el visor en un directorio temporal, sigue las dependencias de scripts que el filtro de escenas omite y comprueba los recursos de audio. La referencia del PCM es la de `docs/sfx_pcm_v32_reference.json`.

```sh
godot --main-pack TARVOKA-Estudio3D-fa9af2d.pck
```

SHA-256 del visor entregado `119183a6c12ab3a5e5921b841b1fd06a1bf6415478dc2ea4e93c326a9cac019c`. Validado con 408 scripts compilados, 67 efectos, arranque independiente y test_studio_full_animation_inventory desde un perfil vacío en Linux. Tres pruebas del exportador cubren herencia, dependencias cíclicas y entradas fuera del visor. Se puede reconstruir con `python3 tools/export_native_studio.py nuevo.pck --rev fa9af2d --godot /ruta/a/godot` después de generar el banco de sonido. Una nueva importación puede producir identificadores distintos.

## Reanudación

1. Validar el APK por hash con `tools/verify_android_trial.py` y dispositivo ARM64 real de 4 y 16 KiB. Comprobar arranque, continuidad al suspender, cámara, capas, selección rápida, producción y tiempos de cuadro en 40×30. No hay dispositivo ni KVM aquí.
2. Completar la matriz individual de roles y edificios en batalla y visor. Revisar especialmente los alias de `BattleTerrain3D.tactical_art_role`. Regenerar las láminas con Godot 4.3 y `--script tools/bake_model_catalog.gd` al cambiar los modelos. Importar de nuevo y ejecutar `test_arsenal_model_catalog`. Revalidar materiales, poses, escalas y detalle en hardware.
3. Reconciliar las diferencias restantes de las ramas artísticas, IA y sonido. Conservar el registro de campaña C01–C50 y el laboratorio privado de red del informe anterior. Siguen pendientes revisión narrativa, equilibrio, accesibilidad, licencias, servicio público real, cuentas, moderación, paquetes de distribución y firma comercial.
