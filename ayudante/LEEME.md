# Ayudante de WhatsApp (tablet Windows)

Un solo archivo: `instalar-ayudante-whatsapp.cmd`. Usa lo que ya trae Windows; no hace falta AutoHotkey.

1. En la tablet, abre el comunicador › Más opciones › Ajustes › Más ajustes › «Descargar el ayudante» y ábrelo con doble clic. Si Windows avisa de que no lo conoce: Más información › Ejecutar de todas formas.
2. Si pide el permiso, en Configuración › Privacidad › Notificaciones activa el acceso (también para aplicaciones de escritorio).
3. En WhatsApp: notificaciones activadas, con vista previa del texto, y que se abra al iniciar Windows.
4. En el comunicador, «Ayudante de WhatsApp» = Sí. Si el navegador pregunta por la red local o las aplicaciones del dispositivo: Permitir.

Los mensajes se leen de los avisos de Windows, así que no se ven los que lleguen con el ayudante o WhatsApp cerrados, ni las fotos o audios.
Registro de fallos, sin el texto de los mensajes: `%LOCALAPPDATA%\AyudanteComunicador\registro.txt`.

Para quitarlo: borra «Ayudante WhatsApp comunicador» de la carpeta Inicio (`shell:startup`), la carpeta `%LOCALAPPDATA%\AyudanteComunicador` y reinicia.
