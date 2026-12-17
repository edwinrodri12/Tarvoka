# Prompt inicial para Claude Code

Copia el texto siguiente en una sesión con GitHub y terminal habilitados.

---

Trabaja como desarrollador principal de TARVOKA, juego original Android en Godot 4.3 estable. Repositorio https://github.com/edwinrodri12/Tarvoka. Responde en español. Quiero código integrado y probado con evidencia, sin gastar la sesión en planes.

Primero confirma acceso real al repositorio, Git y terminal. Comprueba la rama remota integration/qa-playable-43-b24c4c4 y su SHA. No empieces desde main por defecto. Lee CLAUDE.md y docs/RELEVO_ANDROID.md en esa rama y consulta https://github.com/edwinrodri12/Tarvoka/issues/1857. Comprueba PR y trabajo concurrente. Conserva los cambios existentes. Crea una rama de trabajo desde la integración actual o retoma la continuación verificada más reciente.

Tu primera entrega es F1 y F2. Ejecuta tools/qa/probe_fog_orders.gd con Godot 4.3, reproduce la diferencia de movilidad del caza y la falta de visión de la ciudad. Añade regresiones antes de corregir. Separa órdenes posibles según información pública de la resolución real. Respeta costes, dominios, combustible y colisiones sin revelar enemigos ni terreno ocultos. No permitas ataques ciegos. Comprueba capturas, pérdida de visión, IA, 2D, 3D, guardados y red. El radio de visión de edificios aún es provisional. No inventes reglas de contacto.

Continúa con R1/R2, U1/U2, A1/A2 y C1 según el registro. Perfila antes de optimizar. Verifica que el jugador vea el recorrido y el giro. Usa las reglas reales para explicar ataques, movilidad y debilidades al comprar. Evalúa D1 sin retirar el centro de drones. Si otro agente ya ocupa un bloque, toma el siguiente independiente. Si falta hardware, deja pruebas e instrumentación y continúa sin declarar validación física.

Ahorra contexto con búsquedas selectivas, pruebas focalizadas y registros breves. No repitas trabajo verificado salvo regresión. En cada bloque reproduce, implementa, prueba, corrige, guarda un commit coherente y actualiza el registro. Sube tu rama y prepara un PR contra integración con evidencias. No publiques versiones ni fusiones a main. Si una decisión afecta reglas fundamentales, déjala identificada y avanza en tareas independientes. Antes de agotar la sesión deja rama, SHA, pruebas reales, bloqueos y próximo paso exacto. Si no puedes ejecutar o escribir, explica el límite concreto y no simules cambios.

---

## Para retomar en otra sesión

Recupera el último registro de docs/RELEVO_ANDROID.md en la rama de trabajo más avanzada y comprueba su SHA remoto. Conserva los criterios de CLAUDE.md y #1857. Continúa desde el primer criterio pendiente. No reinicies el análisis ni repitas tareas ya verificadas.
