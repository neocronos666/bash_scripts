# EEM — diseño inicial

Estado: especificación, sin motor multimedia ni instalador operativo.

## Dispositivos y sesiones

Separar hardware detectado, catálogo habilitado por el operador y selección de sesión.
Tipos: eyes (cámara), ears (micrófono), mouth (salida de audio).
La instalación permite habilitar varios dispositivos de cada tipo, asignarles nombres
y excluir otros sin modificar el sistema operativo. Usar identificadores persistentes
cuando existan; no confundir nodos V4L2 de metadatos ni fuentes monitor de audio
con cámaras o micrófonos reales. No activar dispositivos durante el inventario.

Fastspy muestra únicamente dispositivos habilitados y disponibles, numerados
consecutivamente desde 1. 0 cancela, * vuelve y ? muestra ayuda. Aceptar números
separados por espacios; rechazar entradas vacías, números inexistentes, repetidos,
mezclas con 0 y más de un dispositivo de cada tipo. Todos aparece como última
opción únicamente si hay al menos un dispositivo y no hay tipos repetidos.
Todos se selecciona solo, nunca combinado con otros números. El servidor vuelve
a validar la selección antes de cualquier activación. No sustituir automáticamente
un dispositivo desconectado por otro.

Toda captura o reproducción remota exige autorización local explícita para los
dispositivos seleccionados, indicador visible durante la sesión y parada local.
Sin autorización o indicador disponible, no iniciar. No grabar en Fastspy.
Restaurar silencio y volumen originales de cada micrófono modificado al terminar;
no modificar dispositivos no seleccionados. Limitar duración y limpiar procesos.
Las pruebas iniciales utilizan señales sintéticas.

## Instalaciones

Roles independientes cliente y servidor en ~/.eem, ambos opcionales.
Inventario privado fuera del repositorio: alias, plataforma, roles, versión,
cantidades por tipo y última comprobación. No guardar secretos.
Mostrar iconos y cantidades para cámara, micrófono y salida, diferenciando
capacidad configurada de disponibilidad comprobada. Instalación idempotente;
desinstalación por rol sin borrar grabaciones ni dependencias compartidas.

## Transporte y evolución

Primera etapa: Linux Debian/Mint, cliente Linux y Termux. Evaluar FFmpeg,
VLC y SSH con transporte local al túnel, sin puertos públicos.
Separar transporte, captura, reproducción y catálogo. Mouth es un canal
de retorno independiente; no asumir que VLC reproduce y captura a la vez.
Grabación autorizada, catálogo, retención y perfiles IA/NVR son etapas posteriores.

MAIN.sh será el punto de entrada de ayuda, sin modificar el frontend.
Reutilizar colores compartidos, respetar AGENTS.md y validar con make check.
