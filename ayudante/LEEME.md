# Ayudante de WhatsApp (tablet Windows)

Un solo archivo: `instalar-ayudante-whatsapp.cmd`. Usa lo que ya trae Windows; no hace falta AutoHotkey.

1. En la tablet, abre el comunicador › Más opciones › Ajustes › Más ajustes › «Descargar el ayudante» y ábrelo con doble clic. Si Windows avisa de que no lo conoce: Más información › Ejecutar de todas formas.
2. Si pide el permiso, en Configuración › Privacidad › Notificaciones activa el acceso (también para aplicaciones de escritorio).
3. En WhatsApp: notificaciones activadas, con vista previa del texto, y que se abra al iniciar Windows.
4. En el comunicador, «Ayudante de WhatsApp» = Sí. Si el navegador pregunta por la red local o las aplicaciones del dispositivo: Permitir.

Los mensajes se leen de los avisos de Windows, así que no se ven los que lleguen con el ayudante o WhatsApp cerrados, ni las fotos o audios.
Registro de fallos, sin el texto de los mensajes: `%LOCALAPPDATA%\AyudanteComunicador\registro.txt`.

## Botón «Volver»

El ayudante pone un botón azul grande encima de cualquier programa cuando el comunicador no está delante. Al pulsarlo vuelve al comunicador: su ventana, su pestaña o, si está cerrado, lo abre. Pone en pausa los vídeos que se quedan detrás. Empieza a salir después de haber abierto el comunicador una vez.

**Con la cámara, sin tocar nada.** Si se elige con la cámara (Ajustes › Elegir con la cámara), desde cualquier programa se vuelve cerrando los ojos 3 segundos, o mirando arriba 3 segundos si se usa ese gesto. Suena un aviso al empezar a contar. Un parpadeo corto no hace nada fuera del comunicador. El lector de ojos solo hace falta para pulsar el botón.

Si la cámara deja de funcionar estando fuera, vuelve solo tras 1 minuto sin usar la tablet; si funciona pero no ve la cara (por ejemplo, a oscuras), tras 5 minutos. Con la tablet recién encendida, también abre así el comunicador.

La esquina se elige en Ajustes › Más ajustes › Ayudante de WhatsApp › Sitio del botón «Volver».

Son dos procesos que se vigilan: si uno se cierra o se cuelga, el otro lo arranca. Si se cierran los dos, los arranca la reserva, una tarea de Windows («Ayudante WhatsApp comunicador» en el Programador de tareas) que Windows abre otra vez en un minuto si también se cierra. Si Antonio pide volver mientras el ayudante está caído, la petición espera hasta 3 minutos y se cumple en cuanto arranca. No puede salir encima de la pantalla de bloqueo ni de los permisos de administrador de Windows.

## Llamadas

En el comunicador: Personas › la persona › «Llamar» › «Videollamada» o «Solo voz». El ayudante abre su chat, comprueba con una marca que es el de ese número (nunca llama a ciegas), pulsa llamar y vuelve al comunicador, donde queda arriba una franja con «Espera, escribo», «Ver» y «Colgar». Las que entran salen en grande con «Contestar» y «No contestar».

- **Si elige con la cámara** (ojos cerrados y barrido), las llamadas salen solo con voz y no aparece «Ver»: no es seguro que Windows deje usar la cámara a WhatsApp y al comunicador a la vez, y sin cámara no podría elegir.
- Si la cámara se corta en plena llamada, el comunicador la vuelve a abrir solo. Si en 30 segundos no puede, cuelga, para que Antonio no se quede sin control. Tocar la pantalla lo evita.
- «Volver» mientras se abre WhatsApp cancela la llamada. Con la llamada ya empezada, vuelve sin colgar.
- Si WhatsApp no obedece a «Colgar», el ayudante cierra WhatsApp para cortar la llamada y lo vuelve a abrir.
- En WhatsApp, el micrófono y la cámara tienen que tener permiso: haz una llamada de prueba a mano la primera vez.
- Los botones se buscan por su nombre, en español o inglés. Si WhatsApp los cambia, en `registro.txt` se apuntan los que hay.

Para quitarlo: borra la tarea «Ayudante WhatsApp comunicador» del Programador de tareas, borra «Ayudante WhatsApp comunicador» de la carpeta Inicio (`shell:startup`), la carpeta `%LOCALAPPDATA%\AyudanteComunicador` y reinicia.
