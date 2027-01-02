# Campaña de Meridian · Integración en Godot 4.3

La prueba usa un perfil Linux aislado para toda la campaña. No accede a las partidas del jugador. Se ejecutó sobre la integración de Evolución y Conquista con las correcciones de este bloque.

| Elemento | Resultado comprobado |
|---|---|
| Capítulos 01–29 | Órdenes de misión y comprobaciones de acceso consecutivas. La derrota prevista en C24 queda registrada y permite seguir. En una copia aislada de un perfil completado también se abrieron las 29 escenas a 960 × 540, se pulsó iniciar de C02 a C29 y se comprobó que la misión quedaba activa. Este segundo control comprueba el acceso, sin jugar de nuevo las 29 rutas por interfaz. |
| Capítulos 30–50 | Las 21 escenas a 960 × 540 admitieron las rutas de misión. Se cerró y reabrió cada escena tras la segunda orden, se verificó el mismo estado y se comparó el desenlace con el archivo guardado. Los informes y los mensajes finales quedaron dentro del panel. |
| Reinicio | Un segundo proceso comprobó 50 capítulos completados, 23 familias, 9 perfiles y el armisticio de C50. El selector abrió C50, permitió las 50 solicitudes de juego y respetó el regreso explícito a C24. Los 50 archivos de finalización y el resto de guardados de campaña conservaron sus bytes. |
| Rutas alternativas | `test_campaign_operations.gd` comprobó derrotas, recuperación de copias y los finales Armisticio, Paz de Hierro y Ocho Fronteras con las reglas de misión. El recorrido continuo termina en Armisticio. |
| Progresión e historial | `test_campaign_progression.gd` y `test_campaign_narrative_ledger.gd` comprobaron recompensas, decisiones archivadas y sustitución de archivos inválidos. |

[Registro de la ejecución](qa/integracion/campana.txt) · [Captura de C50 en OpenGL, 960 × 540](qa/integracion/c50.png)

## Cambios

- `CampaignFieldScreen.gd` y `CampaignOperationScreen.gd` ajustan la cabecera y el informe final al ancho disponible. Los avisos vacíos y la fila de confirmación inactiva dejan de reservar espacio. C50 pasó de recortar 17 px de texto a dejar 29 px libres en la prueba sin pantalla de 960 × 540.
- `StoryChapterMenu.gd` recupera el último capítulo disponible al abrir el mapa. Los nombres de archivo solo acotan la búsqueda. El acceso se decide con el estado validado del acto.
- `CampaignNarrativeLedger.gd` reutiliza los registros de primera finalización solo si coinciden los bytes. Entrega copias independientes y excluye partidas activas, archivos con copia de recuperación y archivos mayores de 16 KiB. El límite de datos de archivo retenidos es 800 KiB. Una lectura de los 50 registros tardó 8,79 s en frío y 73 ms al repetirla en la máquina virtual compartida. Son medidas de esa ejecución, sin equivalencia directa en Android.

## Reproducción

Con el proyecto importado en Godot 4.3 desde la raíz del repositorio, ejecutar

```sh
python3 tools/qa_campaign_continuous.py --godot "$(command -v godot)" --timeout 650
python3 tools/run_isolated_godot_qa.py --godot "$(command -v godot)" --timeout 650 \
  tests/test_campaign_progression.gd tests/test_campaign_narrative_ledger.gd tests/test_campaign_operations.gd
```

Pendiente de validación en Android físico. Quedan por comprobar el coste de lectura en frío en móviles, la suspensión del sistema, los recortes de pantalla y las rutas alternativas completas desde C01.


## Recuperación y radio

La Academia y los cambios de campaña se integraron por separado a partir del [PR #1848](https://github.com/edwinrodri12/Tarvoka/pull/1848). C01–C07 y la pantalla compartida de C08–C50 enseñan la acción disponible antes de sobrescribir un checkpoint ilegible. Se comprobó la cancelación, la reparación externa antes de confirmar y la sustitución por otro archivo ilegible del mismo tamaño. C01 conserva la escena previa si falla la escritura del reinicio.

El historial se reconstruye con los eventos entregados, guarda el orden y muestra el epílogo cuando corresponde. Las pruebas de C01 y C21 comprobaron el contenido y la reanudación. La ruta completa volvió a generar 50 archivos y los conservó al arrancar de nuevo. [Resultados de Godot](qa/integracion/campana-recuperacion.txt).

## Atrás y confirmaciones

Las 50 escenas capturan Atrás mientras la misión está abierta. El primer toque cancela la confirmación o la orden preparada. Sin una confirmación ni una orden pendiente, vuelve al selector de capítulos. La prueba de Godot 4.3 comprobó las 50 escenas, los diálogos de C01, C07, C08 y C50, una orden real cancelada en C01 y el retorno a C50. Verificó también que cancelar el reinicio conserva los bytes del guardado.

Los diálogos incrustados atenúan el contenido de fondo. En campaña abren con Cancelar enfocado y se ajustan al rectángulo seguro si el adaptador Android está disponible. La medida asimétrica se reprodujo en Mesa a 1520 × 720. [Captura de C01](qa/integracion/confirmacion-campana.png).

Las regresiones de campaña volvieron a comprobar los permisos de C02 y el recorrido de C30–C50, incluidos apoyo, reanudación y archivos. [Resultados de navegación y radar](qa/integracion/campana-atras.txt).

## Mapas propios y pantalla completa (24 de diciembre)

Cada misión se juega sobre todo el mapa, como una escaramuza en pantalla completa. La ficha de la misión, las comunicaciones y el reinicio se abren con MISIÓN; pantalla, gráficos, rendimiento y sonido están en AJUSTES.

Los 47 capítulos que usaban un tablero de 10 × 8 tienen un mapa dibujado de 16 × 12. C20, C27 y C49 ya eran de 24 × 18 y conservan el suyo.

| Archivo | Contenido |
|---|---|
| `scripts/core/CampaignAtlas.gd` | Los 47 mapas, una letra por casilla |
| `scripts/core/CampaignMaps.gd` | Ediciones, traslado de lugares y edificios de ambiente |

- El terreno de la misión ocupa las columnas 3–12 y las filas 2–9. Los scripts siguen nombrando los lugares del primer mapa y `Maps.at(estado, lugar)` los traslada.
- El tamaño del terreno indica la edición de una partida. Las guardadas antes de este cambio siguen en su mapa de 10 × 8, con las mismas reglas.
- Las ciudades, fábricas y bases que rodean la misión son ambiente. Se añaden al dibujo 3D, no al estado: no se capturan, no dan cobertura ni ingresos.
- Para cambiar un mapa hay que editar sus 12 filas y ejecutar las dos pruebas siguientes. Un cambio de terreno invalida las partidas guardadas en esa edición que dependan de él; si ya está publicado, hace falta una edición nueva.

`tests/test_campaign_new_maps.gd` juega una ruta ganadora en cada capítulo de C01 a C50 salvo C20 y C27, en el mapa antiguo y en el nuevo, y comprueba que los guardados se reproducen, que ninguna misión se gana esperando y que ningún edificio pisa una unidad. `tests/test_campaign_new_map_screens.gd` abre las 47 pantallas y contrasta objetivos, edificios y acciones por casilla. Las pruebas anteriores fijan la primera edición.

La dificultad se comparó por número de rondas de una sola ruta por capítulo. Falta probarla jugando, y todo lo anterior está pendiente en Android físico.
