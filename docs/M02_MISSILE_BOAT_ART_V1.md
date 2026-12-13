# M02 — Lancha misilera V1.0.0 (candidato inicial)
13 diciembre 2026. Selección posterior a A08 integrado por #1756: ModernArsenal.ORDER termina la familia aérea en A08; M01 ya tiene arte nativo. M02 corresponde a missile_boat, no hay A09 definido en el catálogo actual. No se localizaron ramas M02 ni PR de arte M02 activo. Se conserva el balance y rol naval existente.

Primer modelo original: casco de secciones cerradas, puente y cristales opacos, sensor, equipos abstractos de identidad visual, tres LOD, pigmento de facción independiente, mallas reutilizadas, estados D0–D4 y poses de navegación, ataque, impacto y hundimiento. Dimensiones puramente artísticas. Los equipos no representan especificaciones de sistemas reales. Candidato separado, sin cambios a UnitModels3D, Battle3DMapView, reglas ni publicador compartido.

QA preparada: 27 combinaciones (LOD6/8/13 × neutral/ocho facciones), inventarios, materiales, restauración, poses y 20 PNG nativos previstos. No afirmar pruebas ejecutadas hasta obtener CI. Revisar capturas reales respecto a M01/Bastion, corregir arte y animaciones verificables y luego integrar selector/fábrica, tablero y visor único en cambios localizados. Evitar repetir la certificación excesiva de A08; priorizar calidad visual, funcionalidad, estabilidad y presupuesto móvil.

Base: 44745272b900d11a8b938542c2e4030b83b301d4. Sin Godot local; primera ejecución nativa requerida.

## V1.1.0 — encastre y superficies de cabina
Se corrige el extremo de casco LOD6/8 para que la cubierta no sobresalga de popa. El cristal frontal, los laterales y bandas de casco/frames se proyectan sobre las caras reales, con paneles cerrados y caché por variante, sin transparencia. Muestreo matemático independiente de siete superficies (11 200 muestras): cero rayos sin soporte; error máximo de interpolación 0.003333 unidades en bandas (malla 16×4), cristales laterales <0.000013 con esa cuadrícula, frente planar. Separación exterior 0.012 e interior 0.016; la prueba nativa de malla cerrada y presencia de paneles queda programada. No equivale a render Godot ni validación comercial. Se añaden relieves antideslizantes de popa y se conservan reglas.
