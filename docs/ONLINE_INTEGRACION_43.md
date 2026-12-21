# Integración local de partidas y Workshop · Godot 4.3

Estado de revisión del piloto. Pruebas de cliente sobre la integración de Conquista (`1925cf4` y los cambios de este bloque). El laboratorio SQL usó una copia aislada de `db14e1c` con los cambios de autoridad y sincronización. El servicio público continúa desactivado.

| Componente | Estado | Evidencia |
|---|---|---|
| `MatchAuthorityV1.gd` | Probado correctamente | Una máscara de visión para terreno y tropas. `test_online_loopback.gd` usa TCP local con dos asientos. Dos vistas idénticas antes de mover un caza bajo niebla terminan en x=7 con vía libre y x=6 al encontrar un rival. Se conserva el recibo tras reiniciar, se rechaza un segundo movimiento y cada propietario ve su instalación. |
| `OnlineMatchStateV1.gd` | Probado correctamente | `test_online_android_client.gd` rechaza seis contradicciones de la misma revisión sin reemplazar el estado confirmado. También pasaron en escritorio `test_online_surrender.gd`, `test_online_timeout_pilot.gd` y `test_online_workshop_foundation.gd`. |
| `OnlineBattleScreenV1.gd` | Probado correctamente | `test_online_battle_screen.gd` usa un servidor de prueba HTTP local. Aviso al mover bajo niebla, objetivo por toque, cancelación al tocar una casilla sin enemigo y confirmación por acción. Al confirmar el servidor, el cliente consulta el estado sin reenviar la orden. 11 intercambios, tres órdenes únicas, un reintento idéntico y cero solicitudes rechazadas por el servidor de prueba. |
| PostgreSQL 17 y autoridad Godot | Probado correctamente | 17 migraciones, 201 pruebas Python, 15 guiones SQL y siete pruebas de concurrencia. `test_joint_online_acceptance.py` pasó con procesos individuales y persistentes, HTTP firmado local, aislamiento entre jugadores, recibos y dos órdenes simultáneas. |
| Workshop local | Probado correctamente | `test_workshop_joint.py` pasó admisión Godot, aprobación, paginación, descarga y retirada simultánea en PostgreSQL con HTTP firmado. `test_workshop_navigation.gd` pasó en la integración con perfil aislado, copia al editor, cancelación, inicio del mapa y conservación de la partida manual. |
| Control de entrega | Probado correctamente | Seis pruebas de `test_online_release_gate.py`, los cinco grupos del alcance Python y la nueva etapa nativa `tactical-orders` pasaron. |
| Android físico e Internet | Pendiente de validación | Medir latencia y reconexión desde dos dispositivos, expiración de sesión real, conectividad móvil y fluidez táctil antes de habilitar un entorno compartido. Sin despliegue, cuentas públicas ni credenciales de producción. |

## Repetición

Ejecutar desde la raíz, como usuario sin privilegios. Las pruebas usan perfiles temporales. El laboratorio requiere PostgreSQL 17 en PATH y psycopg 3.

```sh
godot="$(command -v godot)"
python3 tools/qa/test_online_release_gate.py
python3 tools/qa/online_release_gate.py --scope python --log-dir "$(mktemp -d)"
for stage in loopback android-client tactical-orders; do
    python3 tools/qa/online_release_gate.py --scope native --stage "$stage" --godot "$godot" --log-dir "$(mktemp -d)" || exit 1
done
python3 tools/qa/run_online_native_lab.py --godot "$godot"
```
