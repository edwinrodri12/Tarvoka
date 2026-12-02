# A08 — Bombardero táctico V1.0, candidato nativo

Fecha: 2026-12-02. Unidad siguiente tras cierre explícito A07 V3.27. Familia aprobada del catálogo, role bomber de ModernArsenal; no modificar sus reglas.

Modelo 3D original: fuselaje ancho de perfil bajo, ala larga de hombro escalonado, dos nacelas, cabina opaca, derivas inclinadas, superficies móviles y bodega articulada visual. Ocho facciones y neutro, tres LOD (6,8,13), pose de vuelo, ataque visual, impacto, cinco estados D0-D4 con humo/fuego y restauración. No es un avión real ni una implementación de nuevas armas o mecánicas.

Archivos: scripts/ui/A08BomberV1.gd, tests/test_a08_bomber_v1.gd, .github/workflows/a08-native-qa.yml. La prueba programada exige 27 variantes, mallas cerradas y orientadas, materiales opacos, orden de presupuesto, poses reversibles, 16 renders reales de seis ángulos, daños y ocho facciones. CI pendiente al registrar; no declarar aprobado ni integrado.

Siguiente: revisar CI y las imágenes; corregir geometría/contactos, materiales y acabado comparado con Bastion/A07. Luego integrar en UnitModels3D y visor común con controles nativos; pruebas WebGL y Android, y enlace de publicación comprobado. Integración real de movimientos, daño y órdenes visuales sin tocar reglas ni campaña. Medir rendimiento físico después del cierre de arte.

## V1.1 — seguimiento 2026-12-02
Corrección de sentido de las compuertas (hacia abajo), D1 con marcas 3D persistentes, D4 con extremo alar ausente y resto cerrado; animación de caída progresiva, recursos geométricos compartidos con caché acotada y material independiente por aeronave. Se amplía QA a 20 capturas, aislamiento de pigmento, bisagras y restauración. Pruebas nativas pendientes; no afirmar acabado final. 

## Integración candidata V1.1
Se añade bomber al final de ROLES, sin desplazar índices. Fábrica compartida, rol seleccionable en Studio, 8 facciones, cinco estados, tres LOD, acciones y cancelación de tween; entrada a08. En mapa 3D se emplea la misma geometría para unidades visibles, tamaño táctico, daño derivado de HP sin mutar reglas y límite de LOD8. Las órdenes confirmadas de combate aún no están enlazadas a animación A08; no afirmar integración final. Validación nativa pendiente. Se conserva la actualización concurrente de médico V93 tomando main 0d2889eb como base.
