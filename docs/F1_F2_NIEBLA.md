# F1/F2 · Movilidad bajo niebla y visión de edificios

Orden [#1857](https://github.com/edwinrodri12/Tarvoka/issues/1857) · [Relevo](RELEVO_ANDROID.md)

## F1 · Proyección pública y resolución real

`scripts/core/FogMovement.gd` separa dos cálculos:

1. **Proyección pública** (`public_moves`): destinos que el jugador puede ordenar. Usa solo unidades propias, enemigos visibles, terreno real de casillas exploradas y, en casillas sin explorar, el tipo de terreno de entrada más barata para ese móvil (depende solo del dominio, tracción y clima públicos). No lee unidades ocultas ni terreno inexplorado. Dos tableros que solo difieren en información oculta producen la misma previsualización.
2. **Resolución** (`resolve`): una única llamada a `MoveActions.move` con el tablero real. Mismo coste, combustible, dominios y colisiones que sin niebla.

Consumidores conectados: `BattleSession.move` (humano, IA y `MatchAuthorityV1` en red), `TacticalHints._unit_hints` (resaltado, cobertura de armas), `Battle3DOrders.legal_intent` (órdenes 3D) y `TouchBoard` (aviso de destino sin visión y mensaje de avance detenido). Los ataques siguen exigiendo visibilidad del objetivo. La IA conserva su restricción a destinos visibles, que es un subconjunto válido de la proyección.

### Regla de contacto provisional

Si el tablero real no permite la orden pública (ocupante oculto en ruta o destino, terreno inexplorado más caro), decide `FogMovement.CONTACT_POLICY`. Es el único punto donde vive esta regla y **requiere aprobación de Edwin**.

| Política | Efecto en posición | Coste y turno | Información revelada |
|---|---|---|---|
| `halt_on_route` (activa) | Avanza por la ruta pública prevista y se detiene en la última casilla real alcanzable antes del obstáculo | Paga el coste real hasta esa casilla. Gasta el movimiento. Puede atacar después si ve un objetivo | Que la ruta está obstruida, y lo que vea desde la casilla final |
| `hold_position` | Se queda en su casilla | Gasta el movimiento sin consumir combustible | Que la orden fue imposible |
| Rechazo sin coste (anterior para rutas, descartado) | Ninguno | Ninguno | Permite sondeos gratuitos repetidos, prohibido por #1857 |

Ninguna opción apila ni atraviesa ocupantes incompatibles. Un avión sobre un ocupante terrestre oculto no es contacto (capas distintas).

## F2 · Visión de edificios propios

`Visibility.visible_cells` suma los sitios de `economy.sites` del propietario actual con radio Manhattan `SITE_VISION_RADIUS = 1` (provisional, incluye el centro), con la misma línea de visión que unidades y campamentos. Neutrales y entradas malformadas no dan visión. Relés y campamentos no cambian. Se eliminó el retorno temprano que impedía añadir fuentes tras los campamentos. Al capturar o perder el sitio la visión cambia de dueño. La memoria explorada se conserva y `observed_state` sigue ocultando la propiedad del sitio perdido.

## Evidencia

| Prueba | Motor | Resultado |
|---|---|---|
| `tools/qa/probe_fog_orders.gd -- --require-fixed` | Godot 4.8 Windows (provisional, no 4.3) | Código 0, `PASS fog sample only`. A07 con niebla: hint, orden 3D y movimiento válidos. Ciudad y vecino visibles |
| `tests/test_fog_mobility_f1_f2.gd` | Godot 4.8 Windows | `PASS fog mobility F1/F2: 1164 checks` |

Cobertura de la nueva suite: paridad en todos los destinos legales sin niebla para caza en llano y relieve, guardia y tanque con carretera, bosque y montaña, tanque con nieve y patrullera; ocupante oculto en destino y en ruta con previsualización idéntica, sin apilar, sin atravesar y sin segundo sondeo; avión sobre tierra oculta y contra avión oculto; terreno oculto (agua) que detiene a la infantería; sin ataques a ciegas en motor, ayudas y 3D; visión de ciudad, radio local, rival, captura, memoria explorada, máscara de propiedad, sitios malformados y niebla desactivada; guardado y carga.

Pendiente: repetir con Godot 4.3 estable, validación en Android físico, animación de la ruta interrumpida (R2), extender la IA a destinos no visibles y aprobar política y radio.
