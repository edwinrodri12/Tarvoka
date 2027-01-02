# TARVOKA · Renovación de la banda sonora

Rama `audio/pulso-tactico-43` sobre `1fdc46d`. Los cambios musicales de `868e3af` y `14fef52` cubren los 43 recursos. Se conservaron rutas, categorías, contextos, identificadores y reglas de repetición. Los 43 hashes cambiaron. El catálogo pasó de 78 513 394 a 53 941 756 bytes. La duración sumada de una pasada es de 49 min 20 s. Las pistas en bucle tienen arreglos más breves que en la versión anterior. Queda por valorar la repetición percibida en sesiones largas.

| Alcance | Estado | Evidencia |
|---|---|---|
| 29 bucles y 14 piezas de una sola reproducción | Probado correctamente en Godot 4.3 | `test_ost43_masters` y `test_ost43_playback_catalog` comprobaron las 43 importaciones, muestras PCM, finales naturales, reanudación de poderes y créditos. |
| Navegación y campaña | Probado correctamente en Godot 4.3 | `test_ost43`, `test_ost43_prologue_route_races` y `test_ost43_all_campaign_routes`. Se abrieron 50 escenas, incluidas 21 con plazos. Pasaron 728 comprobaciones de las rutas de campaña. La prueba no completa las misiones. |
| Carga en batalla | Probado correctamente en Godot 4.3 | `test_ost43_battle_session_routing` superó 53 comprobaciones con las ocho facciones, reemplazo de sesión, carga rechazada y repetición del resultado. |
| Mezcla y suspensión | Probado correctamente con salida Dummy | `test_ost43_native_mix`, `test_ost43_lifecycle` y `test_ost43_mix_stress`. Volumen independiente, tres suspensiones y siete ráfagas de doce voces. En `78a36e9` se corrigió la comparación de ventanas PCM de longitud desigual y se reemplazó el supuesto de más de 100 segundos por la identidad, duración y bucle del manifiesto. Las pruebas con efectos requieren un servidor gráfico. |
| Medición musical | Probado correctamente | Las 43 pistas quedaron a −26 LUFS con desviación máxima de 0,1 LU y pico real máximo de −10,6 dBTP después de aplicar la ganancia de catálogo, antes de efectos y preferencias. Ver [recibo](OST43_PULSO_NIVELES.json). |
| Estado artístico y comercial | Pendiente de validación | Las 43 grabaciones nuevas esperan revisión. El registro de aprobación anterior solo reconoce los bytes de los dos originales. Las observaciones de escucha no autorizan la publicación. Revisar derechos comerciales y licencias antes de distribuir. |
| Android | Pendiente de validación | No se exportó otro APK. Repetir la verificación de recursos en el próximo APK integrado y comprobar la mezcla en altavoz, auriculares, suspensión y reanudación. |

## Revisión musical

Desde la raíz, con FFmpeg instalado y nombres de salida nuevos, ejecutar los siguientes comandos.

```sh
python tools/music/verify_ost43.py
python tools/music/audit_ost43_loudness.py --receipt niveles.json
python -m unittest discover -s tools/music -p 'test_*.py'
python tools/music/listening_room.py escucha.zip
```

Extraer el ZIP completo y abrir `Escuchar.html` junto a sus audios. Permite buscar por título o facción y anotar cambios por pista. Al reproducir un tema se pausa el anterior. En Chromium se verificaron los reproductores, el filtrado, los enlaces y la exportación de notas en una ventana de 360 píxeles mediante un servidor local. Si el navegador restringe los archivos locales, los audios también se pueden abrir individualmente.

Para comprobar la vigencia de una exportación de notas, ejecutar `python tools/music/audit_ost43_artistic_review.py . --reviews TARVOKA-escucha.json --output revision.json`. Una nota con un hash anterior se rechaza. El archivo JSON es local y no se envía a un servidor.

[Fuentes y edición](../tools/music/ost43_sources/pulso_tactico/README.md) · [Inventario por pista](OST43_ARTISTIC_REVIEW_STATUS.tsv)
