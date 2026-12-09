# EEM — ayuda 0.0.3

Prototipo de configuración local. Detecta dispositivos reales y guarda
los roles y el catálogo habilitado en ~/.eem/config/catalog-v1.tsv.
No instala paquetes ni servicios, no conecta equipos, no captura ni graba
audio o video. El perfil de monitoreo es solamente un valor de configuración.

1) Instalar/Modificar servidor: elegir perfil y dispositivos.
2) Instalar/Modificar cliente: registrar rol local.
3 y 4) Activar/Inactivar: conservar el catálogo y el perfil.
5) Fastspy: simular la selección local (ambos roles activos).
6) Desinstalar rol: quitar su configuración del catálogo; no borrar directorios.
0) Salir; *) Volver; ?) Ayuda.

En configuración se pueden habilitar varios dispositivos del mismo tipo.
En Fastspy se admite como máximo uno de cada tipo. Todos aparece en
Fastspy únicamente cuando no hay tipos repetidos entre los disponibles.
Los números se separan con espacios. Los dispositivos desconectados no
se sustituyen por otros. Al modificar el catálogo, la nueva selección
reemplaza la anterior: conectar antes los dispositivos que se quieran conservar.

Detección: pactl para entradas y salidas de audio; v4l2-ctl para cámaras.
Se omiten fuentes .monitor y nodos de video sin formatos de captura.
Si falta una herramienta o no hay sesión de audio, el catálogo detectado
puede ser incompleto. No se instalan dependencias automáticamente.

Los estados activo/inactivo representan configuración, no servicios en ejecución.
La instalación real, desinstalación completa, inventario remoto y motor
multimedia quedan pendientes.
