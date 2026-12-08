# Datasets

- `raw/<id_sesion>/landmarks.jsonl`: puntos clave y métricas por fotograma,
  grabados por el servidor cuando `RECORD_LANDMARKS=true` y la app solicita
  grabación. Opcionalmente `frames/*.jpg` con `RECORD_FRAMES=true`.
  Desde la etapa 6 cada línea incluye `image` (ancho y alto), necesario
  para volver a analizarla; las grabaciones anteriores no lo tienen.
- `processed/<nombre>/`: salida de `scripts/analyze_video.py` (`frames.csv`,
  `summary.json` y, con `--annotate`, `annotated.mp4`).

Análisis fuera de línea, con el mismo pipeline del sistema:

```
python scripts/analyze_video.py video.mp4 --exercise squat --annotate
python scripts/analyze_video.py datasets/raw/<sesion>/landmarks.jsonl --exercise squat
python scripts/analyze_video.py video.mp4 --exercise squat --counter-high 160 --counter-low 100
```

`--counter-high/--counter-low` son valores experimentales para estudiar la
señal durante la calibración; no modifican `config.yaml`.

**Ética y privacidad:** grabe solo con consentimiento informado firmado de
cada participante. Los videos identifican a las personas: no los suba a
repositorios públicos ni a servicios externos sin autorización. Los
landmarks (sin imagen) son preferibles cuando bastan para el análisis.

Las etiquetas del criterio de referencia (juicio del entrenador) se guardan
por repetición mediante `PUT /api/v1/repetitions/{id}/reference`.
