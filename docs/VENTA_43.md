# Vender TARVOKA: anuncios, versión sin anuncios y segunda parte

Lo que pidió Edwin el 24 de diciembre de 2026:

- vídeos publicitarios al terminar cada escaramuza y cada 2 o 3 misiones de la historia;
- una versión sin anuncios, vendida en su página;
- la segunda parte de la historia, vendida aparte.

No se ha creado ninguna cuenta, ni se ha añadido una red de anuncios, ni se ha comprado nada.

## Qué permite Google

Consultado en sus páginas oficiales el 25 de diciembre de 2026. Las reglas cambian: hay que repasarlas justo antes de publicar. Esto no es asesoría legal.

| Idea | ¿Se puede? |
| --- | --- |
| Vídeo a pantalla completa después de los resultados | Sí. Es el ejemplo que pone Google de una buena pausa ([anuncios][1], [preguntas][2]) |
| Vídeo al empezar una misión, durante la batalla o antes de la pantalla de carga | No ([anuncios][1]) |
| Vídeo entre pulsar un botón y que ese botón haga su efecto, o varios seguidos | No ([anuncios][1]) |
| Vender la versión sin anuncios en tu página, con otro precio y otro contenido | Sí ([pagos][3]) |
| Anunciar esa versión fuera del juego: página, correo o redes | Sí ([pagos][3]) |
| Un botón en la versión de Google Play que lleve a pagar en tu página | No, en general. En algunos países hay programas que lo permiten con inscripción y comisión: Estados Unidos, Unión Europea, Reino Unido, Australia y Japón, entre otros ([EE. UU.][4], [resto][5]) |
| Vender dentro de la versión de Google Play la opción sin anuncios o los capítulos nuevos | Sí, con el cobro de Google Play ([pagos][3]) |
| Instalar desde tu página un APK comprado | Sí. Google está empezando a exigir que el desarrollador esté verificado, también fuera de su tienda |

**Verificación del desarrollador.** Empezó el 30 de septiembre de 2026 en Brasil, Indonesia, Singapur y Tailandia, y Google anuncia el resto del mundo para 2027. Pide documento de identidad, comprobante de domicilio, 25 USD una sola vez y registrar el nombre del paquete y la firma del APK. Sus páginas no dejan claro si la primera fase alcanza a los APK descargados de una web ([verificación][6]).

## Recomendación

1. **Google Play:** versión gratis con anuncios.
2. **Tu página:** versión sin anuncios, compilada sin la biblioteca de anuncios.
3. **Nombre de paquete distinto para cada una.** Con el mismo nombre y la misma firma, Google Play podría actualizar la comprada y cambiarla por la gratuita. Con distinto nombre no comparten partidas: para eso está «Llevar a otro teléfono», dentro de Partidas guardadas.
4. **Segunda parte:** como juego aparte o como ampliación. Conviene decidirlo antes de publicar la primera, porque de eso depende cómo se conservan las decisiones del jugador.
5. **Edad:** declarar que el juego no es para niños. Si lo fuera, los anuncios tienen reglas más estrictas.

## Qué está preparado en el código

Las pausas ya están puestas en el juego, pero **no hacen nada**: falta la pieza que trae los vídeos, y esa pieza necesita la cuenta de una red de anuncios. Sin ella no hay tarjeta, ni espera, ni conexión a internet, ni archivo guardado. Así se comporta hoy cualquier APK, y así se quedará la versión sin anuncios.

Cuando la pieza exista, el vídeo aparecerá en estos momentos y en ningún otro:

| Después de | Momento exacto |
| --- | --- |
| Una escaramuza, ganada o perdida | Leídos los resultados, al llegar al menú principal o a la preparación de otra batalla |
| Tres misiones de la historia, ganadas o perdidas | Leído el cierre de la misión, al llegar al mapa de la historia o antes de la introducción del capítulo siguiente |

No hay vídeo:

- al abrir el juego, al empezar una batalla, mientras se juega ni encima de los resultados;
- al dejar una batalla a medias o al volver a mirar una que ya había terminado;
- después del final del capítulo 50, para que nada estropee el momento que invita a la segunda parte;
- en las partidas por Wi-Fi: Edwin pidió escaramuza e historia.

Si el teléfono no tiene conexión o no hay un vídeo listo, el juego sigue sin esperar. Si la red de anuncios no contesta, a los 4 segundos aparece el botón «CONTINUAR».

Para quien programe la pieza: es un complemento de Android llamado `TarvokaAds` con `video_ready()`, `show_video()` y la señal `video_closed`. Todo pasa por [`scripts/ui/AdBreak.gd`](../scripts/ui/AdBreak.gd). El número de misiones es `MISSIONS`, en ese mismo archivo. `tests/test_ad_breaks.gd` comprueba cada caso con un complemento de mentira; **no se ha probado ningún anuncio real**.

## Qué falta, y solo puede hacer Edwin

- Elegir la red de anuncios y abrir su cuenta, con sus datos fiscales.
- Verificarse como desarrollador y crear y guardar la clave de firma definitiva.
- Una página con cobro, factura y devoluciones.
- Una política de privacidad. Con anuncios, el juego pasa a compartir datos del teléfono con la red: hay que declararlo en la ficha de Google Play y pedir permiso al jugador en Europa y el Reino Unido.
- Decidir si el vídeo va cada 2 o cada 3 misiones (ahora está en 3).

[1]: https://support.google.com/googleplay/android-developer/answer/9857753?hl=en
[2]: https://support.google.com/googleplay/android-developer/answer/12271244?hl=en
[3]: https://support.google.com/googleplay/android-developer/answer/10281818?hl=en
[4]: https://support.google.com/googleplay/android-developer/answer/15582165?hl=en
[5]: https://support.google.com/googleplay/android-developer/answer/17161464
[6]: https://developer.android.com/developer-verification