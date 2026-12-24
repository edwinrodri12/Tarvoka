# Duelo por Wi-Fi entre dos teléfonos

Menú principal → **Online**. Un teléfono crea la partida y muestra un código de diez letras y números; el otro lo escribe y entra. La batalla es la misma que en escaramuza: tablero 3D a pantalla completa, 33 unidades, evolución, poderes, campamentos, niebla y clima.

No necesita cuenta, servidor ni gasto. Los dos teléfonos deben estar en la misma red Wi-Fi, o uno conectado al punto de acceso del otro, con la misma versión del juego.

## Cómo funciona

| Pieza | Tarea |
|---|---|
| `scripts/lan/LanCode.gd` | Código con dirección, puerto (47810–47813) y un secreto de 16 bits |
| `scripts/lan/LanLink.gd` | Mensajes comprimidos con tamaño limitado sobre TCP |
| `scripts/lan/LanView.gd` | Lo que el segundo teléfono puede ver, con los bandos girados |
| `scripts/lan/LanOrders.gd` | Órdenes admitidas y su comprobación |
| `scripts/lan/LanMatch.gd` | Partida, conexión, reintentos y avisos |
| `scripts/ui/LanScreen.gd` | Pantalla de crear, unirse y salir |

- **Autoridad.** El teléfono que crea la partida guarda la batalla real y aplica las reglas con `BattleSession`. El otro solo pide órdenes. Cada orden lleva el número del tablero sobre el que se dio, así que ninguna se juega dos veces.
- **Información privada.** El segundo teléfono nunca recibe unidades ocultas por la niebla, créditos ni memoria del rival. Quien crea la partida tiene la batalla completa en su memoria: es un duelo entre personas que se conocen, no una competición con protección contra trampas.
- **Cortes.** Si se pierde la conexión aparece un aviso, no se pueden dar órdenes y el segundo teléfono vuelve a entrar solo. También puede volver con el mismo código.
- **Si se cierra el teléfono que creó la partida.** El duelo se guarda aparte después de cada orden, junto con su código. Al volver a Online aparece **Continuar el duelo pendiente**: la partida se abre donde estaba, con el mismo código, y el otro teléfono vuelve a entrar solo. Se olvida al terminar la batalla o al salir a propósito. El teléfono invitado encuentra ya escrito el último código que usó. Si la dirección Wi-Fi cambió, el código también cambia y hay que escribir el nuevo.
- **Mapas propios.** Al crear la partida, **Jugar en un mapa propio** abre el editor; **Jugar** crea el duelo en ese mapa y muestra el código. Vale cualquier mapa de dos mandos, con sus antenas, capitales, niebla y clima. El segundo teléfono lo recibe entero: no necesita tenerlo guardado.
- **Partida guardada.** El duelo no toca el autoguardado ni la partida manual. Al salir vuelve la batalla anterior. Guardar, cargar y empezar otra partida quedan bloqueados mientras dura.
- **Versiones.** Si las unidades, los precios o los requisitos no coinciden, lo dice y no empieza.
- **Códigos equivocados.** Tras 20 intentos fallidos la partida deja de escuchar 30 segundos.

## Permiso de Android

El APK pasa a pedir `android.permission.INTERNET`: Android lo exige para cualquier conexión, también dentro de la misma Wi-Fi. Se concede sin preguntar. `tools/verify_android_trial.py` admite ese permiso y ninguno más.

## Comprobado

- `tests/test_lan_match.gd`: códigos, bandos girados, niebla, tres batallas completas entre dos tableros por sockets reales, reconexión, órdenes inválidas, desconocidos y cierre del juego que creó la partida.
- `tests/test_lan_restore_menu.gd`: el duelo pendiente desde el menú, continuarlo y olvidarlo.
- `tests/test_lan_own_map.gd`: duelo en un mapa dibujado, con y sin niebla, y rechazo de los mapas de más de dos mandos.
- `tests/test_lan_two_games.gd`: dos juegos completos en dos procesos del mismo ordenador, desde el menú hasta salir, con el mismo tablero final y el autoguardado intacto.
- Recorrido visual con el renderizador real a 2316×1080, incluida una pérdida de conexión.

## Sin comprobar

- **Dos teléfonos reales.** Todo lo anterior se hizo en un ordenador.
- Redes que aíslan a sus dispositivos (hoteles, algunas redes de invitados): allí no conectará. La alternativa es el punto de acceso.

## Falta para terminar el modo Online

1. Prueba entre dos teléfonos.
2. Partidas por equipos (2 contra 2 o más) en red.
3. Juego por internet. El servidor y sus pantallas existen (`backend/`, `scripts/online/`, [ONLINE_INTEGRACION_43.md](ONLINE_INTEGRACION_43.md)), pero necesitan alojamiento y cuentas: requiere que Edwin decida el gasto y el proveedor.