# Escalabilidad y migración a la nube

El objetivo es que la arquitectura local **no se deseche** al crecer. Qué ya está preparado y qué falta:

| Aspecto | Hoy (local) | Preparado en el código | Paso para producción |
|---|---|---|---|
| Frontend / backend | App Flutter + API independiente | Comunicación solo por HTTP/WebSocket versionado (`/api/v1`, `/ws/v1`) | Ninguno: la app apunta a un dominio en vez de una IP |
| Configuración | `.env` | Todo en `core/config.py` (variables de entorno) | Variables del proveedor (secretos en un gestor) |
| Seguridad de transporte | `ws://` y `http://` en la LAN | URLs construidas en un único lugar (`ajustes_conexion.dart`) | TLS (`wss://`, `https://`) con proxy inverso (Caddy/Nginx) o balanceador; retirar `usesCleartextTraffic` |
| Autenticación | Token opcional (`API_TOKEN`) | Punto único `core/security.py`; tablas `users` y `devices` ya existen | JWT/OAuth2 (p. ej., Auth0, Keycloak, Firebase Auth); autorización por usuario |
| Base de datos | SQLite | SQLAlchemy + repositorios | `DATABASE_URL` a PostgreSQL gestionado; Alembic para migraciones |
| Archivos | `datasets/` en disco | Interfaz `FileStorage` | Implementar `S3FileStorage` / GCS / Azure Blob |
| Modelos | `models/` + `registry.yaml` | `ModelInfo` (nombre, versión, licencia) guardado en cada sesión | Repositorio de modelos (MLflow, bucket versionado) |
| Cómputo | CPU de la laptop | Motor de pose intercambiable (`POSE_BACKEND`) | Servidor GPU (YOLO/RTMPose con TensorRT o ONNX Runtime GPU) |
| Contenedores | Opcional | `infrastructure/docker` | Registro de imágenes + Kubernetes, Cloud Run (CPU) o instancias GPU |
| Varios usuarios | `MAX_CONCURRENT_STREAMS` | Cada sesión crea su propio motor; sin estado global salvo el contador | Varias réplicas tras un balanceador con *sticky sessions* para WebSocket; colas para análisis diferido |
| Observabilidad | Logs en archivo | Tiempos por etapa en cada respuesta (`timing_ms`) | Métricas (Prometheus/Grafana), trazas, alertas |

## Consideraciones de costo y diseño

- **Ancho de banda vs. cómputo:** en la nube, enviar video cuesta tráfico y latencia de internet. Una arquitectura híbrida suele ser más barata: pose en el teléfono (como el modo ML Kit ya existente) y envío solo de landmarks al servidor para el análisis, guardando video únicamente cuando el usuario lo autoriza. El protocolo puede extenderse con un mensaje `landmarks` sin romper el actual.
- **Licencias:** MediaPipe (Apache-2.0) es apto para uso comercial. Ultralytics YOLO es AGPL-3.0: requiere licencia empresarial para un producto cerrado.
- **Datos personales:** el video de una persona es dato personal. En Ecuador aplica la Ley Orgánica de Protección de Datos Personales (2021): consentimiento, finalidad, minimización y derechos de acceso y eliminación. Cifrar en tránsito y en reposo.
- **Responsabilidad:** la app no sustituye a un entrenador ni hace diagnóstico médico (igual que el alcance de la tesis).
