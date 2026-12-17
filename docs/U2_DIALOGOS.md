# U2 · Inventario y unificación de confirmaciones (#1857)

Estado: **primera fase integrada** en `claude/f1-f2-fog-mobility`. Solo se comprobó en escritorio con Godot 4.8. Faltan las capturas antes/después en Android y en 960×540, 1280×720, 20:9 y 640×300.

## Regla común

`GameUiTheme.style_confirmation(dialog, acción, cancelar = "Cancelar", tono)` aplica a todas las confirmaciones el mismo acabado que el diálogo de salida del menú principal, que ya estaba aprobado:

- **Panel y marco:** marco azul, título dorado y texto centrado de 17 px con ajuste de línea. Tamaño mínimo de 424×160.
- **Botones:**
  - Acción principal destacada; cancelación siempre explícita y secundaria.
  - Zona táctil de al menos 44 px de alto.
  - Tono `danger` (rojo) cuando se pierde algo de forma irreversible: un guardado, un checkpoint o trabajo sin guardar.
- **Texto de la acción:** nombra la consecuencia concreta. Nunca usa el «OK»/«Cancel» genérico del motor, que aparecía en inglés en los reinicios de campaña.
- **Comportamiento:** no cambia. Las señales `confirmed`/`canceled`, `dialog_hide_on_ok`, los textos de cada pantalla y el estado del juego quedan igual.

## Inventario

| Pantalla | Diálogo | Antes | Ahora |
|---|---|---|---|
| `Main.gd` | Nueva partida | «Confirmar» / «Cancelar», sin estilo | **Reemplazar autoguardado** / Cancelar (danger) |
| `HomeMenu.gd` | Salir del juego | Estilo propio | Mismo estilo vía ayudante: **Salir del juego** / Cancelar |
| `CommandMenu.gd` | Volver al menú | «SALIR AL MENÚ» / «CANCELAR», sin estilo | **Salir al menú** / Cancelar (danger) |
| `CommandMenu.gd` | Producción | «PRODUCIR UNIDAD» / «CANCELAR», sin estilo | **Producir unidad** / Cancelar |
| `CampaignChapter01–06.gd` | Reiniciar capítulo | «OK» / «Cancel» del motor | **Reiniciar capítulo** / Cancelar (danger) |
| `CampaignChapter07.gd`, `CampaignFieldScreen.gd` | Reiniciar misión | «OK» / «Cancel» del motor | **Reiniciar misión** / Cancelar (danger) |
| `CommunityMapEditorScreenV1.gd` | Cambiar de mapa con cambios | «Descartar» / «Seguir editando», sin estilo | **Descartar cambios** / Seguir editando (danger) |
| `OnlineBattleScreenV1.gd` | Orden, victoria por inactividad, rendición, recibo | «OK» / «Cancel» con texto variable | **Pendiente:** etiqueta por acción |
| `OnlineLobbyScreenV1.gd` | Cola, temporada, salas, reintentos | «OK» / «Cancel» con texto variable | **Pendiente:** etiqueta por acción |
| `WorkshopScreenV1.gd` | Moderación, retirada, valoración, reporte, descarga | Estilo propio, «OK» genérico | **Pendiente:** etiqueta por acción |
| `FactionGallery.gd`, `UnitArtGallery.gd` | Galerías (`AcceptDialog`) | Visor, no confirman nada | Fuera de alcance: no son confirmaciones |

Las tres pantallas online ya fallaban en la base `d70727d` (`test_online_battle_screen` y `test_online_lobby_screen`). Antes de cambiar sus diálogos hay que arreglar esas pruebas, para poder verificar el cambio.

## Pruebas

- **`tests/test_u2_confirmation_dialogs.gd`** (55 comprobaciones):
  - **Ayudante:** acción concreta, cancelación explícita, texto del llamador intacto, tamaño mínimo, botones ≥ 44 px y fuente de 17 px, tonos distintos, y que cancelar o confirmar emita una sola vez.
  - **Auditoría de fuentes:** todo `ConfirmationDialog.new()` del juego, salvo las tres pantallas online, pasa por el ayudante con una acción no genérica que no se sobrescribe después.
- **Regresión:** suites de menú, campaña, producción y nueva partida. Los resultados se registran en el PR #1858.

## Siguiente fase

1. Etiquetas por acción en las pantallas online, tras arreglar sus pruebas, que ya fallaban en la base.
2. Atrás cierra una sola capa y devuelve el foco al control que abrió el diálogo. Auditar `Main.gd` y `MenuSafeLayout.gd`.
3. Bloquear la doble aceptación y las confirmaciones obsoletas en todas las pantallas. Producción y salida ya lo hacen con cotizaciones de un solo uso.
4. Capturas antes/después en las cuatro resoluciones.

## Atrás y foco (fase 2)

- `Main._route_system_back` ya cerraba una sola capa por pulsación, en orden de prioridad: modales, confirmaciones, pantallas, menús, órdenes pendientes y selección.
- Nuevo: al ocultarse una capa, Godot retira el foco del control oculto y no lo devolvía a nadie. `Main` guarda los últimos 16 controles enfocados (referencias débiles) y, tras cada Atrás, devuelve el foco al más reciente que siga visible y sea enfocable, normalmente el botón que abrió la capa. No quita un foco visible ni usa controles liberados.
- Prueba: `tests/test_u2_back_focus.gd` (15 comprobaciones, Godot 4.3). Cubre inicio → Ajustes → Atrás y batalla → centro de mando → Atrás, y comprueba que el estado no cambia. En la base, el foco queda en `null` en ambos casos.
- Sin validar todavía en Android con el botón físico o el gesto de Atrás.

## Etiquetas por acción en pantallas online y taller (fase 2)

- `OnlineBattleScreenV1`, `OnlineLobbyScreenV1` y `WorkshopScreenV1` reutilizan un único diálogo para varias acciones y mostraban los botones genéricos del motor. Ahora cada acción lo etiqueta justo antes de abrirlo con `style_confirmation`:
  - Batalla online: «Enviar orden», «Reclamar victoria», «Rendirse» / «Seguir jugando» (tono peligro), «Recuperar recibo».
  - Sala: «Buscar partida», «Cancelar búsqueda», «Descartar reintento», «Participar» o «Salir de la temporada», «Crear solicitud», «Entrar a la sala», «Cancelar solicitud», «Enviar invitación», «Aceptar invitación», «Cancelar invitación», «Recuperar recibo». Si la acción ya empieza por «Cancelar», la salida se llama «Volver».
  - Taller: «Enviar a moderación», «Retirar publicación» (peligro), «Guardar valoración», «Enviar reporte», «Eliminar descarga» (peligro).
- Las preguntas que no tenían «¿» de apertura ahora lo llevan. No cambian ni las señales ni los datos enviados.
- `test_u2_confirmation_dialogs` (125 comprobaciones, Godot 4.3) comprueba que cada apertura se etiqueta dentro de su propia función y que ninguna etiqueta es genérica.
- `test_online_battle_screen` y `test_online_lobby_screen` necesitan dos argumentos de línea de comandos, no están en ningún workflow y fallan igual en la base. Las pruebas del taller pasan.
