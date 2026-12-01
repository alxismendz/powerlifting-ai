# Demostración técnica: requisitos de conexión y estado de cada función

Documento de trabajo para una demostración **honesta** del sistema (laptop + Redmi 13 en la
misma Wi-Fi). Distingue lo **verificado** (con evidencia de una prueba real), lo
**experimental** (funciona en pruebas limitadas, sin validación) y lo **pendiente**.
Fecha de corte: 2026-12-01, rama `etapa-6/continuacion`.

## 1. Requisitos de conexión (laptop y Redmi 13 en la misma Wi-Fi)

| Requisito | Detalle | Estado |
|---|---|---|
| Misma red | Laptop y teléfono en la misma Wi-Fi, sin "aislamiento de clientes" (redes de invitados o públicas suelen bloquear el tráfico entre equipos) | Verificado en la red de casa (laptop 192.168.100.178, teléfono 192.168.100.8) |
| Servidor | `python -m app.main` desde `backend` (escucha en `0.0.0.0:8000`) | Verificado |
| Firewall de Windows | Puerto 8000/TCP abierto en perfil **Privado** (`scripts\allow_firewall.ps1`, como administrador) y Wi-Fi marcada como **Privada** | Verificado de forma indirecta (el teléfono llega al puerto 8000) |
| Comprobación rápida | En el navegador del teléfono: `http://IP_LAPTOP:8000/api/v1/health` → `"status":"ok"` y modelo listo | Verificado |
| Dirección en la app | IP de la laptop (`ipconfig` → adaptador Wi-Fi → IPv4) y puerto 8000. La IP puede cambiar al cambiar de red o al reiniciar el router: comprobarla antes de presentar | Verificado |
| Descubrimiento automático | UDP 37020 | **Sin verificar** en el Redmi 13: escribir la IP a mano |
| Autenticación | `API_TOKEN` del `.env`. Si está vacío, el servidor acepta a cualquiera en la red | Hoy está **vacío** → usar solo una red privada de confianza |
| Cifrado | HTTP/WebSocket sin TLS | Limitación conocida: no usar en redes compartidas |
| Energía | La laptop no debe suspenderse durante la demostración | Recomendación |

**No usar** una red pública o compartida sin antes: definir `API_TOKEN`, limitar `CORS_ORIGINS`
y evitar que el token viaje en la URL del WebSocket (hoy lo hace, y podría quedar en logs).

## 2. Estado de cada función

### Verificado (evidencia de sesiones reales con el Redmi 13, 2026-12-01)
| Función | Evidencia |
|---|---|
| Conexión HTTP y WebSocket teléfono ↔ laptop | Sesiones `b002dcd4`, `f082de35`, `8f0a36b5`, `d8a91d77`, `65ec2011` con inicio y fin en los logs |
| Captura de cámara y envío de fotogramas | 190–382 fotogramas por sesión, 0 desordenados |
| Estimación de pose (MediaPipe Pose Landmarker full) en la laptop | Pose detectada en 82,5–94,0 % de los fotogramas; inferencia ≈ 12,5–13,5 ms |
| Esqueleto y variables en pantalla | Observado por el autor en el teléfono |
| Grabación de puntos clave (`landmarks.jsonl`) | Archivos completos, sin huecos de secuencia |
| Registro de sesiones e historial con diagnóstico | Base de prueba `pruebas_etapa6.db`; pantalla de historial |
| Diagnóstico de rendimiento por sesión | FPS, tiempos de JPEG, ida y vuelta y servidor guardados en `summary.diagnostics` |
| Mejora de FPS (conversión JPEG solapada) | 8,14 FPS en una sesión (debug) frente a 5,54–7,05 antes; **una sola sesión, no es una comparación controlada** |
| Pruebas automáticas | 65 del backend y 11 de Flutter pasan en la laptop (`03b9870`) |

### Experimental (resultados limitados, no validados)
| Función | Situación |
|---|---|
| Contador de sentadilla 160/140 (análisis sin conexión) | Desarrollo 10/10 (`f082de35`); prueba en diagonal **4/5, no superada** (`8f0a36b5`); protocolo v1 de perfil **5/5** (`d8a91d77`). Una persona, pocas sesiones. **Desactivado en vivo** (`high`/`low` = `null`) |
| Comprobación de vista lateral (r ≤ 0,35) y rodilla más cercana | Solo en análisis sin conexión; límite provisional elegido con datos de una persona |
| Contador de peso muerto 155/75 | Calibrado con MyDeadlift (1 repetición por video, poco informativo). No aplicado |
| App en modo release | Compilada e instalada; **pendiente de una sesión real** antes de usarla en la demostración |

### Pendiente
| Función | Qué falta |
|---|---|
| Veredictos técnicos (13 reglas: 5 sentadilla, 4 press de banca, 4 peso muerto) | Todos los umbrales en `null`. Falta confirmar la edición del Reglamento IPF que se usará como referencia; las citas actuales ("Reglamento Técnico 2026") están **sin verificar** y no se usan para emitir veredictos |
| Conteo de repeticiones en vivo | Validación con más sesiones y personas (con consentimiento), con protocolo fijado antes de grabar |
| Press de banca y peso muerto con el Redmi 13 | No hay sesiones reales revisadas |
| Precisión de ángulos | No hay referencia de medición (goniómetro o captura de movimiento) |
| Seguridad para redes compartidas | Token, CORS, token fuera de la URL, TLS |
| Permisos del APK release | Revisar `RECORD_AUDIO` y almacenamiento (añadidos por el plugin de cámara) |
| Número de versión de la app | Sigue en 0.2.0 (2) en todas las compilaciones; hoy solo el SHA-256 las distingue |

## 3. Guion sugerido para la demostración
1. Mostrar `/api/v1/health` en el navegador del teléfono (servidor y modelo listos).
2. Iniciar una sesión de sentadilla de perfil: esqueleto, variables y FPS en pantalla.
3. Finalizar y abrir el detalle en el historial (fotogramas, detección, tiempos).
4. Explicar que el conteo y los veredictos están **desactivados a propósito** hasta validarlos,
   y mostrar los resultados experimentales del contador (incluido el 4/5).
