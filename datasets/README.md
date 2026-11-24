# Datasets

- `raw/<id_sesion>/landmarks.jsonl`: puntos clave y métricas por fotograma,
  grabados por el servidor cuando `RECORD_LANDMARKS=true` y la app solicita
  grabación. Opcionalmente `frames/*.jpg` con `RECORD_FRAMES=true`.
- `processed/`: tablas derivadas para entrenamiento (por repetición).

**Ética y privacidad:** grabe solo con consentimiento informado firmado de
cada participante. Los videos identifican a las personas: no los suba a
repositorios públicos ni a servicios externos sin autorización. Los
landmarks (sin imagen) son preferibles cuando bastan para el análisis.

Las etiquetas del criterio de referencia (juicio del entrenador) se guardan
por repetición mediante `PUT /api/v1/repetitions/{id}/reference`.
