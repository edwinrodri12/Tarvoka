# M04 — Fragata, inicio V1.0

2026-12-13. Base main 8c29590e41847a8343547256dad73e0f7d129ae4. Catálogo y ModernArsenal conservan M04/role frigate; M09 es provisional, M06 tiene ramas activas. No se localizaron ramas M04/frigate ni módulo dedicado en el mapa principal. Se reserva M04 como variante visual de escolta existente sin modificar estadísticas, reglas, familias o campaña.

- Fábrica nativa scripts/ui/M04FrigateV1.gd (c6a8a840), casco/cubierta/superestructura cerrados, perfil original, puente, mástil, módulo sensor animado, ocho pigmentos y neutral, tres LOD, efectos iniciales de daño y reparación.
- tests/test_m04_frigate_v1.gd (ade93ec2) verifica 27 variantes, paridad, geometría cerrada y orientación, material opaco, caché, daño y presupuesto. Workflow bdf5e0d3, run 49215262963 en cola. No se han certificado renders ni importación todavía.
- Próximo: comprobar logs nativos; corregir causas reales, generar capturas reales y contrastar con Bastion, mejorar materiales, acoplamientos, daño y animaciones; después integración táctica y visor único en coordinación. No afirmar acabado comercial ni integración antes de validar. No se altera M08 ni ramas ajenas.
